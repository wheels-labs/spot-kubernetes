#!/bin/sh
# Starts the node, a container, and leads to it what comes to this VM for the Services' addresses and for the
# node ports. MetalLB in the container is heard on Docker's network only, so the VM answers ARP for it on
# the session's subnet. Repeated, it changes nothing.
set -eu
docker start "$NODE" >/dev/null
# The container can have another address after each start.
node=$(docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' "$NODE")
link=$(ip -o -4 address show | awk -v own="$VM_ADDRESS" '{split($4, a, "/"); if (a[1] == own) {print $2; exit}}')
base=${POOL_FIRST%.*}
addresses=$(seq -f "$base.%.0f" "${POOL_FIRST##*.}" "${POOL_LAST##*.}")

for address in $addresses; do
  ip route replace "$address/32" via "$node"
  ip neigh replace proxy "$address" dev "$link"
done

# Docker lets nothing in to a container but for its published ports, except what DOCKER-USER accepts.
chain() { # makes the chain SPOT-KIND of the table $1 empty, and the first that $2 goes to
  iptables -w -t "$1" -N SPOT-KIND 2>/dev/null || iptables -w -t "$1" -F SPOT-KIND
  iptables -w -t "$1" -C "$2" -j SPOT-KIND 2>/dev/null || iptables -w -t "$1" -I "$2" -j SPOT-KIND
}
chain filter DOCKER-USER
chain nat PREROUTING
chain nat OUTPUT # what the VM itself sends
iptables -w -A SPOT-KIND -m iprange --dst-range "$POOL_FIRST-$POOL_LAST" -j ACCEPT
for protocol in tcp udp; do
  iptables -w -t nat -A SPOT-KIND -d "$VM_ADDRESS/32" -p $protocol --dport 30000:32767 -j DNAT --to-destination "$node"
  iptables -w -A SPOT-KIND -d "$node/32" -p $protocol --dport 30000:32767 -j ACCEPT
done
