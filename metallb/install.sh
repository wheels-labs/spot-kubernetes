#!/bin/sh
# Installs MetalLB with the session's addresses, or takes it out when the value metallb is false.
set -eu
. ./common/lib.sh
export KUBECONFIG=/etc/kubeconfig
mark=/var/lib/spot-kubernetes/metallb # is there when this script has installed it
if [ "$WHEELS_VALUE_METALLB" != true ]; then
  if [ -e $mark ]; then
    echo "taking MetalLB out"
    kubectl delete --ignore-not-found -f metallb/metallb.yaml >/dev/null
    rm $mark
  fi
  exit 0
fi

# The private addresses are those between the last public one and the end; the public ones are the first.
first=$WHEELS_POOL_FIRST
if [ -n "$WHEELS_POOL_PUBLIC" ]; then
  last=${WHEELS_POOL_PUBLIC##*,}
  last=${last%%=*}
  first=${last%.*}.$((${last##*.} + 1))
fi
sed -i "s/PRIVATE/$first-$WHEELS_POOL_LAST/" metallb/pool.yaml

echo "installing MetalLB"
touch $mark
kubectl apply --server-side --force-conflicts -f metallb/metallb.yaml >/dev/null
kubectl -n metallb-system rollout status deployment/controller --timeout=300s >/dev/null
kubectl -n metallb-system rollout status daemonset/speaker --timeout=300s >/dev/null
# Its webhook answers a moment after it's ready.
if ! try 30 "MetalLB doesn't take its addresses:" kubectl apply -f metallb/pool.yaml; then
  kubectl apply -f metallb/pool.yaml
fi
