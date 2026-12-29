#!/bin/sh
# Installs Docker from Ubuntu's own packages, as they were at one moment: the same as in the VM's image.
set -eu
snapshot=20261229T000000Z
case $(dpkg-query -W -f='${db:Status-Abbrev}' docker.io 2>/dev/null || true) in
ii*) ;;
*)
  echo "installing Docker"
  export DEBIAN_FRONTEND=noninteractive NEEDRESTART_SUSPEND=1
  dpkg --configure -a # an install that was cut off
  apt="apt-get -qq -o DPkg::Lock::Timeout=300 -o APT::Snapshot=$snapshot"
  n=0
  until $apt update; do # the VM's own updates can hold the lists
    n=$((n + 1))
    if [ $n -ge 10 ]; then exit 1; fi
    sleep 10
  done
  $apt install -y --no-install-recommends docker.io >/dev/null
  ;;
esac
systemctl enable --now --quiet docker

image=$(sed 's/.*"RepoTags":\["\([^"]*\)".*/\1/' kind/image.json)
if ! docker image inspect "$image" >/dev/null 2>&1; then
  echo "loading $image"
  cp kind/image.json /var/lib/spot-kubernetes/image/manifest.json
  tar -C /var/lib/spot-kubernetes/image -cf - manifest.json config.json base.tar.gz kubernetes.tar.gz | docker load --quiet >/dev/null
  docker image inspect "$image" >/dev/null
fi
