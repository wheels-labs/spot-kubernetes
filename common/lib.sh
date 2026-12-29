# For the other scripts, which read it with `.`.

# give_kubeconfig makes the admin's kubeconfig $1 the one of `wheels spot kubeconfig`, at
# /etc/kubeconfig, and of this VM's user, who runs these steps with sudo.
give_kubeconfig() {
  if [ "$1" != /etc/kubeconfig ]; then ln -sfn "$1" /etc/kubeconfig; fi
  home=$(getent passwd "$SUDO_USER" | cut -d: -f6)
  install -d -m 0700 -o "$SUDO_USER" -g "$(id -g "$SUDO_USER")" "$home/.kube"
  install -m 0600 -o "$SUDO_USER" -g "$(id -g "$SUDO_USER")" "$1" "$home/.kube/config"
}

# try runs a command every 2 seconds until it succeeds, at most $1 times, and says $2 when it never does.
try() {
  times=$1 problem=$2
  shift 2
  until "$@" >/dev/null 2>&1; do
    times=$((times - 1))
    if [ $times -le 0 ]; then
      echo "$problem"
      return 1
    fi
    sleep 2
  done
}

# quietly runs a command, and shows what it printed only when it fails.
quietly() {
  if ! said=$("$@" 2>&1); then
    printf '%s\n' "$said"
    return 1
  fi
}

# same_config stops a second run whose config $1 isn't the one that the cluster was made with: its tool
# reads it only once.
same_config() {
  if [ -e /var/lib/spot-kubernetes/made ] && [ "$(sha256sum <"$1")" != "$(cat /var/lib/spot-kubernetes/made)" ]; then
    echo "the cluster keeps the config that it was made with, and $1 is another now; start a new session with it."
    echo "To go on with this one, run its steps again with the config that it had: wheels spot provision $WHEELS_SESSION --file $1=<that file>"
    exit 1
  fi
}

# made_with remembers the config $1 of a cluster that's complete.
made_with() { (umask 077 && sha256sum <"$1" >/var/lib/spot-kubernetes/made); }
