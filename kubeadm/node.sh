#!/bin/sh
# Puts on a VM what a node runs: containerd, runc, the kubelet and kubeadm, and the images of Kubernetes.
# Once installed, it stays as it is.
set -eu
export DEBIAN_FRONTEND=noninteractive
from=/var/lib/spot-kubernetes
if [ -e $from/installed ]; then exit 0; fi
if [ -e /usr/bin/containerd ]; then
  echo "this VM's image has a containerd of its own, as with Docker; kubeadm needs one without, such as ubuntu-26.04"
  exit 1
fi

echo "installing containerd and Kubernetes"
printf 'overlay\nbr_netfilter\n' >/etc/modules-load.d/kubernetes.conf
modprobe -a overlay br_netfilter
printf 'net.ipv4.ip_forward = 1\nnet.bridge.bridge-nf-call-iptables = 1\nnet.bridge.bridge-nf-call-ip6tables = 1\n' \
  >/etc/sysctl.d/90-kubernetes.conf
sysctl -q -p /etc/sysctl.d/90-kubernetes.conf
tar -C /usr/local --no-same-owner -xzf $from/containerd.tar.gz
install -m 0755 $from/runc /usr/local/sbin/runc
mkdir -p /etc/containerd
install -m 0644 kubeadm/containerd.toml /etc/containerd/config.toml
install -m 0644 kubeadm/containerd.service /etc/systemd/system/containerd.service
dpkg --install $from/packages/*.deb >/dev/null
apt-mark hold kubeadm kubectl kubelet >/dev/null
systemctl daemon-reload
systemctl enable --quiet containerd kubelet
systemctl restart containerd

grep -v '^#' kubeadm/images.txt | while read -r image who digest; do
  if [ "$who" = control ] && [ "$WHEELS_VM" != control ]; then continue; fi
  if [ -z "$(ctr -n k8s.io images ls -q "name==$image")" ]; then
    echo "getting $image"
    ctr -n k8s.io images pull "${image%:*}@$digest" >/dev/null
    ctr -n k8s.io images tag --force "${image%:*}@$digest" "$image" >/dev/null
  fi
done
touch $from/installed
