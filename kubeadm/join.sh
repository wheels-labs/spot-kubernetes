#!/bin/sh
# Joins a worker to the cluster, with join.yaml.
set -eu
. ./common/lib.sh
. ./kubeadm/undo.sh
joined=/var/lib/spot-kubernetes/joined
if [ -e $joined ]; then exit 0; fi
undo

# The session's VMs log in to each other as their user. What control is asked comes by the input, as the
# token must not be on a command line.
control() { sudo -u "$SUDO_USER" -H ssh -o BatchMode=yes control "$@"; }

ca=$(control sudo -n cat /etc/kubernetes/pki/ca.crt)
hash=$(echo "$ca" | openssl x509 -pubkey -noout | openssl pkey -pubin -outform DER | sha256sum | cut -d' ' -f1)
sed -i "s/CA_HASH/$hash/" kubeadm/join.yaml

# The token lives for an hour, and a start can go on much later: then control gets it again. One that's good for
# some minutes more stays, as another worker can be joining with it.
control sudo -n sh -s <<END
set -eu
export KUBECONFIG=/etc/kubernetes/admin.conf
secret=bootstrap-token-${WHEELS_SECRET_JOIN_TOKEN%.*}
ends=\$(kubectl -n kube-system get secret \$secret --ignore-not-found -o 'jsonpath={.data.expiration}' | base64 -d)
if [ -z "\$ends" ] || [ "\$(date -d "\$ends" +%s)" -lt "\$((\$(date +%s) + 600))" ]; then
  kubectl -n kube-system delete secret \$secret --ignore-not-found >/dev/null
  config=\$(umask 077 && mktemp /run/join.XXXXXX)
  trap 'rm -f "\$config"' EXIT
  cat >"\$config" <<CONFIG
apiVersion: kubeadm.k8s.io/v1beta4
kind: InitConfiguration
bootstrapTokens: [{token: $WHEELS_SECRET_JOIN_TOKEN, ttl: 1h0m0s}]
nodeRegistration: {name: control, criSocket: "unix:///run/containerd/containerd.sock"}
---
apiVersion: kubeadm.k8s.io/v1beta4
kind: ClusterConfiguration
kubernetesVersion: $(kubeadm version -o short)
CONFIG
  kubeadm token create --config "\$config" >/dev/null
fi
END
echo "joining the cluster"
quietly kubeadm join --config kubeadm/join.yaml
touch $joined
