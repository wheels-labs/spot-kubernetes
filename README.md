# spot-kubernetes

A small Kubernetes cluster of your own, to try things on and throw away: a spot for
[wheels](https://github.com/wheels-labs/wheels). It needs wheels v0.8.0.

You choose how the cluster is made:

| `--k8s` | VMs | Nodes |
|---|---|---|
| `k3s` (the default) | `control`, `node1` | a k3s server and an agent; both run your pods |
| `kind` | `control` | one, a container in the VM's Docker |
| `kubeadm` | `control`, `node1` | a control plane and a worker, with flannel; only the worker runs your pods |

| VM | CPUs | Memory |
|---|---|---|
| `control` | 4 | 8 GiB |
| `node1` | 2 | 2 GiB |

The cluster is bare. It has no ingress controller and no add-ons: install what you want to try.

## Start it

```bash
wheels spot start kubernetes --name demo                  # with k3s
wheels spot start kubernetes --name demo --k8s kind       # or with kind
wheels spot start kubernetes --name demo --k8s kubeadm    # or with kubeadm
```

A session is one cluster, and keeps its strategy. For another, start another session.

On a small server, give `control` less memory, down to 4 GiB: `--memory control=4Gi`.

## Use kubectl

In `control` it's ready:

```bash
wheels spot shell demo
kubectl get nodes
```

On your own machine, ask wheels for a kubeconfig. First see [which case is yours](#private-or-public):
in a private subnet, expose the API once, before you ask.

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

There's nothing to install for this. With names set up in wheels, the Service is also
`web.default.demo.<user>.<domain>`: its name, its namespace, the session, you, and your domain.
`spot status` writes the name of a new Service in the DNS, so run it once after you make one.

## Private or public

Who reaches the API and the Services depends on where the session's subnet is.

**Private**, unless you ask for more. Each Service gets an address of the session's own subnet,
from `.200` to `.249`, and only the session's network reaches it. From `control`, for example:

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

The API and your Services get addresses of your home network, so there's nothing to expose. There's
one address for Services. For more, up to 10, start with `--public-addresses 3`. A Service without a
free address waits, and `spot status` says why.

`spot start` says so when the subnet is private.

## Pause and delete

```bash
wheels spot pause demo                         # frees the memory
wheels spot start --name demo                  # brings the cluster back
wheels spot destroy demo                       # deletes it, with all that's in it
```

[`spot.yaml`](spot.yaml) says what the spot is made of. To change it, copy it into a folder called
`spot-<name>`, change `metadata.name` to that name, and check it with
`wheels spot check ./spot-<name>`.
