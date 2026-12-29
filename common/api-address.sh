#!/bin/sh
# Gives this VM the session's address for the API, .250 of the subnet, at each boot. On lo it's enough:
# Linux answers ARP for every address that it has. A cluster with several control planes would give
# this address to one of them with kube-vip instead.
set -eu
cat >/etc/systemd/system/api-address.service <<END
[Unit]
Description=The address of the Kubernetes API
Before=k3s.service docker.service kubelet.service

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/sbin/ip address replace $WHEELS_API_ADDRESS/32 dev lo

[Install]
WantedBy=multi-user.target
END
systemctl daemon-reload
systemctl enable --now --quiet api-address
