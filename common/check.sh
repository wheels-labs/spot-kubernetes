#!/bin/sh
# Refuses a session whose own network is in the range of the pods or of the Services: neither would
# be reached. And a cluster keeps the ranges that it was made with.
set -eu
python3 - <<'END'
import ipaddress, json, os, sys
v = json.load(open(os.environ["WHEELS_VARS_FILE"]))
session, values = v["session"], v["values"]
mine = [("the subnet " + name, cidr) for name, cidr in session["subnets"].items()]
pool = session.get("pool") or {}
mine += [("the public address " + a, a) for a in [*pool.get("public", {}).values(), pool.get("api_public")] if a]
ranges = {}
for name in ("pod_cidr", "service_cidr"):
    try:
        ranges[name] = ipaddress.IPv4Network(values[name])
    except ValueError as e:
        sys.exit(f"{name}={values[name]} isn't a range of IPv4 addresses, such as 10.60.0.0/16: {e}")
    for what, cidr in mine:
        if ranges[name].overlaps(ipaddress.IPv4Network(cidr)):
            sys.exit(f"{what} ({cidr}) and {name}={values[name]} overlap; destroy this session, and start it with "
                     f"another range (--set {name}=...) or in another VPC")
if ranges["pod_cidr"].overlaps(ranges["service_cidr"]):
    sys.exit("pod_cidr and service_cidr overlap")
END
mkdir -p -m 0755 /var/lib/spot-kubernetes
ranges="$WHEELS_VALUE_POD_CIDR $WHEELS_VALUE_SERVICE_CIDR"
kept=/var/lib/spot-kubernetes/ranges
if [ -e /var/lib/spot-kubernetes/made ] && [ "$(cat $kept)" != "$ranges" ]; then
  read -r pods services <$kept
  echo "the cluster keeps the ranges that it was made with; for others, start a new session. To go on with this one:"
  echo "wheels spot provision $WHEELS_SESSION --set pod_cidr=$pods --set service_cidr=$services"
  exit 1
fi
echo "$ranges" >$kept
