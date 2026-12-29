#!/bin/sh
# Makes this VM a node of k3s: control is the server, and any other an agent. The program and its images are
# there already, by `downloads` in spot.yaml.
set -eu
. ./common/lib.sh
role=agent service=k3s-agent config=k3s/agent.yaml
if [ "$WHEELS_VM" = control ]; then role=server service=k3s config=k3s/config.yaml; fi

mkdir -p -m 0755 /etc/rancher/k3s/config.yaml.d
(umask 077 && printf '%s\n' "$WHEELS_SECRET_K3S_TOKEN" >/etc/rancher/k3s/token)
install -m 0600 $config /etc/rancher/k3s/config.yaml
install -m 0600 k3s/session.yaml /etc/rancher/k3s/config.yaml.d/session.yaml
install -m 0755 k3s/kubectl /usr/local/bin/kubectl
sed "s/ROLE/$role/" k3s/k3s.service >/etc/systemd/system/$service.service

echo "starting k3s $role"
if [ $role = server ]; then touch /var/lib/spot-kubernetes/made; fi # from now on the ranges are fixed
systemctl daemon-reload
systemctl enable --quiet $service
systemctl reset-failed $service 2>/dev/null || true # its count of restarts
systemctl restart $service # also takes a changed config

why="k3s didn't get ready; to see why: sudo journalctl -u $service"
up() { # the node itself answers, or k3s has ended again and again, as with a config that it refuses
  curl -fsS -m 5 http://127.0.0.1:10248/healthz || [ "$(systemctl show -p NRestarts --value $service)" -ge 5 ]
}
try 150 "$why" up
if ! curl -fsS -m 5 http://127.0.0.1:10248/healthz >/dev/null 2>&1; then
  journalctl -u $service --no-pager -o cat | grep -E 'level=(error|fatal)' | tail -n 8
  echo "$why"
  exit 1
fi
if [ $role = server ]; then
  try 150 "$why" /usr/local/bin/k3s kubectl wait --for=condition=Ready node/control --timeout=5s
  give_kubeconfig /etc/rancher/k3s/k3s.yaml
fi
