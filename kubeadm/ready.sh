#!/bin/sh
# Waits until all nodes are ready. Then nobody needs the token to join with any more.
set -eu
. ./common/lib.sh
export KUBECONFIG=/etc/kubernetes/admin.conf
try 150 "not all nodes are ready; to see which: kubectl get nodes" kubectl wait --for=condition=Ready nodes --all --timeout=5s
kubectl -n kube-system delete secret --field-selector type=bootstrap.kubernetes.io/token >/dev/null
