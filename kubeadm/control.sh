#!/bin/sh
# Makes the control plane with kubeadm, from cluster.yaml, and gives the pods their network, flannel.
set -eu
. ./common/lib.sh
. ./kubeadm/undo.sh
same_config kubeadm/cluster.yaml
export KUBECONFIG=/etc/kubernetes/admin.conf
if ! [ -e /var/lib/spot-kubernetes/made ]; then
  undo
  echo "kubeadm makes the control plane"
  quietly kubeadm init --config kubeadm/cluster.yaml --skip-token-print
  made_with kubeadm/cluster.yaml
fi
try 150 "the API doesn't answer" kubectl --request-timeout 5s get --raw /readyz
kubectl apply --server-side --force-conflicts -f kubeadm/flannel.yaml >/dev/null
try 150 "control isn't ready; to see why: sudo journalctl -u kubelet" kubectl wait --for=condition=Ready node/control --timeout=5s
give_kubeconfig $KUBECONFIG
