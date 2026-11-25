# Sourced by the scripts in this folder. They run ON THE PHONE (native Ubuntu 24.04 from slot b), as root.
set -eu
[ "$(id -u)" = 0 ] || { echo "!!  run as root" >&2; exit 1; }
grep -q '^ID=ubuntu' /etc/os-release || { echo "!!  only tested on the Ubuntu images" >&2; exit 1; }
export DEBIAN_FRONTEND=noninteractive
say() { printf '\n==> %s\n' "$*"; }
apt_get() { apt-get -y -q "$@" >/dev/null; }
FW=/lib/firmware/qcom/sm8750/OnePlus
