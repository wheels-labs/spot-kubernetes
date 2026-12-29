#!/bin/sh
# Makes the cluster with kind, from cluster.yaml, and leads the session's addresses to it.
set -eu
. ./common/lib.sh
same_config kind/cluster.yaml
name=$WHEELS_SESSION
node=$name-control-plane
making=/var/lib/spot-kubernetes/making # is there while the cluster is made: what a cut-off run left isn't one

kube() { kubectl --kubeconfig /etc/kubeconfig --request-timeout 10s "$@"; }
if [ -e $making ] || ! docker container inspect "$node" >/dev/null 2>&1; then
  touch $making
  kind delete cluster --quiet --name "$name"
  echo "kind makes the cluster, which takes a minute or two"
  rm -f /etc/kubeconfig
  (umask 077 && kind create cluster --quiet --name "$name" --config kind/cluster.yaml --kubeconfig /etc/kubeconfig)
  docker cp -q "$node:/usr/bin/kubectl" /usr/local/bin/kubectl # the cluster's own version
  # No node joins later, so nobody needs a token for that.
  kube -n kube-system delete secret --field-selector type=bootstrap.kubernetes.io/token >/dev/null
fi

# At each start of Docker: the node, and the way to it.
mkdir -p /usr/local/lib/spot-kubernetes
install -m 0755 kind/start.sh /usr/local/lib/spot-kubernetes/kind-start
cat >/etc/spot-kubernetes.env <<END
NODE=$node
VM_ADDRESS=$WHEELS_ADDRESS
POOL_FIRST=$WHEELS_POOL_FIRST
POOL_LAST=$WHEELS_POOL_LAST
END
install -m 0644 kind/spot-kind.service /etc/systemd/system/spot-kind.service
systemctl daemon-reload
systemctl enable --quiet spot-kind
systemctl restart spot-kind

try 100 "the cluster doesn't answer, or its node isn't ready" kube wait --for=condition=Ready "node/$node" --timeout=5s
give_kubeconfig /etc/kubeconfig
made_with kind/cluster.yaml
rm -f $making
