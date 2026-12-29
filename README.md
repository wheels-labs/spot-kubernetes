# spot-kubernetes

A small Kubernetes cluster of your own, to try things on and throw away: a spot for
[wheels](https://github.com/wheels-labs/wheels). It needs wheels v0.9.0.

You choose how the cluster is made:

| `--variant` | VMs | Nodes |
|---|---|---|
| `k3s` (the default) | `control`, `node1` | a k3s server and an agent; both run your pods |
| `kind` | `control` | one, a container in the VM's Docker |
| `kubeadm` | `control`, `node1` | a control plane and a worker, with flannel; only the worker runs your pods |

| VM | CPUs | Memory | Disk |
|---|---|---|---|
| `control` | 4 | 8 GiB | 20 GiB |
| `node1` | 2 | 2 GiB | 20 GiB |

All three run Kubernetes 1.37. The cluster has MetalLB, so your Services get addresses, and nothing
else: no ingress controller and no other add-ons. Install what you want to try.

## Start it

```bash
wheels spot start kubernetes --name demo                      # with k3s
wheels spot start kubernetes --name demo --variant kind       # or with kind
wheels spot start kubernetes --name demo --variant kubeadm    # or with kubeadm
```

A session is one cluster, and keeps its variant. For another, start another session.

On a small server, give `control` less memory, down to 4 GiB: `--memory control=4Gi`.

## Use kubectl

In `control` it's ready:

```bash
wheels spot shell demo
kubectl get nodes
```

On your own machine, ask wheels for a kubeconfig. First see [which case is
yours](#private-or-public): in a private subnet, expose the API once, before you ask.

```bash
wheels spot expose demo control 6443           # only in a private subnet
(umask 077; wheels spot kubeconfig demo > demo.yaml)
export KUBECONFIG=$PWD/demo.yaml
kubectl get nodes
```

The file holds the cluster's admin key, so keep it to yourself. wheels never changes your
`~/.kube/config`.

## Give a Service an address

```bash
kubectl create deployment web --image nginx
kubectl expose deployment web --type LoadBalancer --port 80
kubectl get service web                        # EXTERNAL-IP is its address
wheels spot status demo                        # the address, and the name
```

There's nothing to install for this: MetalLB gives the address. With names set up in wheels, the
Service is also `web.default.demo.<user>.<domain>`: its name, its namespace, the session, you, and
your domain. `spot status` writes the name of a new Service in the DNS, so run it once after you
make one.

## Private or public

Who reaches the API and the Services depends on where the session's subnet is. `spot start` says so
when it's private.

**Private**, unless you ask for more. Each Service gets an address of the session's own subnet, from
`.200` to `.249`, and only the session's network reaches it. From `control`, for example:

```bash
curl http://<EXTERNAL-IP>/
```

To reach the Service from your home network, expose its node port:

```bash
kubectl get service web -o 'jsonpath={.spec.ports[0].nodePort}'
wheels spot expose demo control <node port>    # prints the server's port that leads to it
```

An exposed port has no login of its own: anyone in your home network can open it. The API still asks
for the key in your kubeconfig.

**Public**, on a server with public subnets on, in the VPC `default` or one made with `--public`:

```bash
wheels spot start kubernetes --name demo --vpc default
```

The API and your Services get addresses of your home network, so there's nothing to expose.
`spot status` shows them; `kubectl` shows the private address that each one leads to. There's one
address for Services. For more, up to 10, start with `--public-addresses 3`. A Service without a
free address waits. If a private one is enough for it, ask for that:

```bash
kubectl annotate service web metallb.io/address-pool=private
```

## Pause and delete

```bash
wheels spot pause demo                         # frees the memory
wheels spot start --name demo                  # brings the cluster back
wheels spot destroy demo                       # deletes it, with all that's in it
```

## Change it

**A value**, with `--set`:

| Value | What it is | k3s | kind | kubeadm |
|---|---|---|---|---|
| `pod_cidr` | the pods' range | `10.42.0.0/16` | `10.244.0.0/16` | `10.244.0.0/16` |
| `service_cidr` | the Services' own range | `10.43.0.0/16` | `10.96.0.0/16` | `10.96.0.0/12` |
| `metallb` | whether MetalLB is installed | `true` | `true` | `true` |

```bash
wheels spot start kubernetes --name demo --set pod_cidr=10.60.0.0/16
```

The session's own network can't be in either range: the first step says so. A cluster keeps the
ranges that it was made with. MetalLB can go or come later:
`wheels spot provision demo --set metallb=false`. Without it, a Service of type LoadBalancer waits
until you install another load balancer.

**A file**, with `--file`. These are the tools' own config files, so their documentation says what
can be in them:

| File | What it is |
|---|---|
| [`k3s/config.yaml`](k3s/config.yaml) | the [config of the k3s server](https://docs.k3s.io/cli/server), `control` |
| [`k3s/agent.yaml`](k3s/agent.yaml) | the [config of the k3s agents](https://docs.k3s.io/cli/agent), `node1`; empty |
| [`kind/cluster.yaml`](kind/cluster.yaml) | [kind's cluster file](https://kind.sigs.k8s.io/docs/user/configuration) |
| [`kubeadm/cluster.yaml`](kubeadm/cluster.yaml) | [kubeadm's config](https://kubernetes.io/docs/reference/config-api/kubeadm-config.v1beta4) of the control plane |
| [`kubeadm/join.yaml`](kubeadm/join.yaml) | kubeadm's config of the worker |
| [`kubeadm/flannel.yaml`](kubeadm/flannel.yaml) | flannel, the pods' network with kubeadm |
| [`metallb/pool.yaml`](metallb/pool.yaml) | the addresses that MetalLB gives |

```bash
wheels spot start kubernetes --name demo --file k3s/config.yaml=./mine.yaml
```

- **For k3s**, `mine.yaml` can be any config of a k3s server: what the session needs is in
  [`k3s/session.yaml`](k3s/session.yaml), which k3s reads after it. It replaces the whole file, so
  without `disable` k3s runs its own Traefik and ServiceLB, too. You can also change the config of a
  cluster that's there: `wheels spot provision demo --file k3s/config.yaml=./mine.yaml`.
- **For kind and kubeadm**, copy the spot's file and change the copy. Keep its lines with `{{ … }}`:
  they have the session's addresses, names and token. Both tools read their file once, so for
  another one start a new session.

**Anything else** is in [`spot.yaml`](spot.yaml), which lists the steps and what they download, and
in the scripts beside each file. Copy the spot into a folder called `spot-<name>`, change
`metadata.name` to that name, and try it:

```bash
wheels spot check ./spot-<name>
wheels spot start ./spot-<name> --name demo
wheels spot provision demo                     # after a change: the steps again, in the same VMs
```

## Another Kubernetes version

Each version of this spot has one version of Kubernetes, pinned by checksum. For another one, change
these in a copy. Checksums are of the files for amd64.

- **k3s:** the two `downloads` in `spot.yaml`. The checksums are in `sha256sum-amd64.txt` of the
  [release](https://github.com/k3s-io/k3s/releases).
- **kind:** the notes of a [release](https://github.com/kubernetes-sigs/kind/releases) name the node
  images that go with it. `docker buildx imagetools inspect --raw kindest/node:<version>` leads to
  the manifest for amd64, which has the checksums of the image's config and its two layers. Put them
  in `spot.yaml`, and the version in `kind/cluster.yaml` and `kind/image.json`.
- **kubeadm:** the packages in `spot.yaml`, with their checksums from
  `https://pkgs.k8s.io/core:/stable:/v1.<minor>/deb/Packages`; `kubernetesVersion` in
  `kubeadm/cluster.yaml`; and `kubeadm/images.txt`, whose images `kubeadm config images list` names.
  `docker buildx imagetools inspect <image> --format '{{.Manifest.Digest}}'` prints a digest. The
  image `pause` is in `kubeadm/containerd.toml` too.

MetalLB's and flannel's files say at their top which release they are, and what was changed in them.

## Try a change of this spot

[`test/live`](test/live) starts one variant on your server and checks the nodes, `kubectl` from your
machine, a Service, a pause, and a second run of the steps, and then deletes the session:

```bash
test/live k3s --memory control=4Gi
```
