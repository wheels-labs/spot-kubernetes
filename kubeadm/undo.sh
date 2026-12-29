# For control.sh and join.sh, which read it with `.`.

# undo takes back what a kubeadm that was cut off has done, so that it can begin again.
undo() {
  if [ -e /etc/kubernetes/kubelet.conf ] || [ -e /etc/kubernetes/pki ] || [ -e /etc/kubernetes/manifests ]; then
    kubeadm reset --force --cri-socket unix:///run/containerd/containerd.sock >/dev/null 2>&1 || true
  fi
}
