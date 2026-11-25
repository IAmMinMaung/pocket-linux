#!/usr/bin/env bash
# Hardware extras for the native Ubuntu install on the OnePlus 13, applied to the RUNNING phone over SSH
# (runbook Phase 3g). Run on the Mac. Each step copies scripts/phone-hardware/ to the phone and runs one script
# there as root; the steps can be repeated.
#
#   scripts/phone-hardware-setup.sh USER@HOST [step ...]
#
#   battery    battery level (DSP firmware from the phone's own modem_a partition, read-only)
#   bluetooth  gives the Bluetooth controller an address
#   usb        USB keyboards/hubs/docks through a POWERED hub (the phone's port supplies no power under Linux)
#   audio      speakers and microphones; needs `battery` first, kernel/src/omarchy-mobile
#              (kernel/stage1/fetch-sources.sh) and the stock OTA zip for the amplifier tables
#   gpu        graphics chip for GNOME: Mesa 26 from ppa:kisak/kisak-mesa, a THIRD-PARTY package source
#   video      video decoders for the browser
#   landscape  OPTIONAL, not part of `all`: landscape login screen and desktop
#   all        battery bluetooth usb audio gpu video   (the default)
#
# Environment: OTA_ZIP=path to the stock full OTA (default: the one zip in firmware/images/),
#              SSH_KEY=private key (default keys/omarchy-dodge_ed25519 if present; otherwise ssh asks for the password).
# Only the Ubuntu images are supported. Nothing here touches a partition outside the Linux root filesystem.
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
PHONE=${1:-}; [ -n "$PHONE" ] && [ "${PHONE#*@}" != "$PHONE" ] || { sed -n '2,20p' "$0"; exit 1; }
shift; STEPS=${*:-all}; [ "$STEPS" = all ] && STEPS="battery bluetooth usb audio gpu video"
KEY=${SSH_KEY:-$HERE/keys/omarchy-dodge_ed25519}
CTL=$(mktemp -d)/ctl
SSHO="-o ControlMaster=auto -o ControlPath=$CTL -o ControlPersist=300 -o ConnectTimeout=10"
[ -f "$KEY" ] && SSHO="$SSHO -i $KEY"
R=/tmp/oneplus13-hw
say() { printf '\n\033[1m==> %s\033[0m\n' "$*"; }
die() { echo "!!  $*" >&2; exit 1; }
# shellcheck disable=SC2086
rsh() { ssh $SSHO "$PHONE" "$@"; }
# shellcheck disable=SC2086
rcp() { scp -q -r $SSHO "$@"; }
cleanup() { ssh $SSHO -O exit "$PHONE" 2>/dev/null || true; }
trap cleanup EXIT

say "phone: $PHONE"
rsh 'grep -q "^ID=ubuntu" /etc/os-release && sudo -n true && uname -r' || die "need an Ubuntu image with passwordless sudo, reachable over SSH"
rsh "rm -rf $R && mkdir -p $R"
rcp "$HERE/scripts/phone-hardware" "$PHONE:$R/"

amp_tables() {   # make the amplifier tables from the OTA's odm image unless the phone already has them
    if rsh 'test -s /lib/firmware/aw882308-34.bin -a -s /lib/firmware/aw882308-35.bin'; then
        echo "amplifier tables already on the phone"; return 1
    fi
    local zip=${OTA_ZIP:-} n tmp
    if [ -z "$zip" ]; then
        n=$(ls "$HERE"/firmware/images/*.zip 2>/dev/null | wc -l | tr -d ' ')
        [ "$n" = 1 ] || die "set OTA_ZIP to the stock full OTA zip (found $n zips in firmware/images/)"
        zip=$(ls "$HERE"/firmware/images/*.zip)
    fi
    [ -f "$zip" ] || die "no OTA zip: $zip"
    command -v payload-dumper-go >/dev/null || die "payload-dumper-go is not on PATH (see scripts/android-tool.sh env)"
    tmp=$(mktemp -d)
    say "odm image out of $(basename "$zip") (about 2.6 GB, a few minutes)"
    payload-dumper-go -p odm -o "$tmp" "$zip" >/dev/null
    [ -s "$tmp/odm.img" ] || die "payload-dumper-go wrote no odm.img"
    say "copy it to the phone and take /odm/firmware/aw882xx_acf.bin out of it"
    rcp "$tmp/odm.img" "$PHONE:$R/odm.img"; rm -f "$tmp/odm.img"
    rsh "set -e; sudo -n env DEBIAN_FRONTEND=noninteractive apt-get install -y -q erofs-utils >/dev/null
         cd $R; fsck.erofs --extract=odm odm.img >/dev/null 2>&1 || true; rm -f odm.img
         test -s odm/firmware/aw882xx_acf.bin"
    rcp "$PHONE:$R/odm/firmware/aw882xx_acf.bin" "$tmp/aw882xx_acf.bin"
    rsh "sudo -n rm -rf $R/odm"
    python3 -I "$HERE/scripts/aw882xx-acf-to-tables.py" "$tmp/aw882xx_acf.bin" "$tmp/tables"
    rsh "mkdir -p $R/tables"; rcp "$tmp"/tables/*.bin "$PHONE:$R/tables/"
    rm -rf "$tmp"
    return 0
}

for s in $STEPS; do
    say "step: $s"
    case $s in
    battery|bluetooth|usb|gpu|video) rsh "sudo -n bash $R/phone-hardware/$s.sh" ;;
    audio)
        A=$HERE/kernel/src/omarchy-mobile/device/dodge/audio
        [ -f "$A/OnePlus-dodge.m4" ] || die "no $A: run kernel/stage1/fetch-sources.sh first"
        rsh "rm -rf $R/audio"; rcp "$A" "$PHONE:$R/audio"
        if amp_tables; then rsh "sudo -n bash $R/phone-hardware/audio.sh $R/audio $R/tables"
        else rsh "sudo -n bash $R/phone-hardware/audio.sh $R/audio"; fi ;;
    landscape) rsh "sudo -n bash $R/phone-hardware/landscape.sh ${PHONE%%@*}" ;;
    *) die "unknown step: $s" ;;
    esac
done
rsh "sudo -n rm -rf $R"
say "done. Restart the phone (sudo systemctl reboot) for the changes to take effect."
