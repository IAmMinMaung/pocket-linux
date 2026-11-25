#!/bin/bash
# Battery level. The charge data comes from the audio DSP (qcom-battmgr); the DSP only starts when its firmware
# is where the kernel looks for it. The firmware is the phone's own, read from Android's modem_a partition
# (mounted read-only). Nothing is written outside the Linux root filesystem.
. "$(dirname "$0")/common.sh"
P=/dev/disk/by-partlabel/modem_a; M=$(mktemp -d)
[ -e $P ] || { echo "!!  no modem_a partition"; exit 1; }
say "DSP firmware from modem_a (read-only) to $FW"
mount -o ro -t vfat $P $M; trap 'umount $M 2>/dev/null; rmdir $M 2>/dev/null' EXIT
[ -f $M/image/adsp.mdt ] || { echo "!!  image/adsp.mdt not found on modem_a"; exit 1; }
mkdir -p $FW
cp $M/image/adsp.mdt $FW/adsp.mbn; cp $M/image/adsp_dtb.mdt $FW/adsp_dtb.mbn
cp $M/image/adsp.b[0-9][0-9] $M/image/adsp_dtb.b[0-9][0-9] $FW/
du -sh $FW | cut -f1
echo qcom_pd_mapper > /etc/modules-load.d/oneplus13-adsp.conf
say "service that drops the built-in fuel gauge (it never answers and halves the level GNOME shows)"
cat > /etc/systemd/system/oneplus13-battery.service <<'U'
[Unit]
Description=OnePlus 13: drop the fuel gauge that does not answer (battery comes from qcom-battmgr)
[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/bin/sh -c 'P=/sys/bus/i2c/drivers/bq27xxx-battery; i=0; while [ ! -e $P/0-0055 ] && [ $i -lt 90 ]; do sleep 1; i=$((i+1)); done; [ -e $P/0-0055 ] && echo 0-0055 > $P/unbind; exit 0'
TimeoutStartSec=120
[Install]
WantedBy=multi-user.target
U
systemctl daemon-reload; systemctl enable -q oneplus13-battery.service
echo "BATTERY-DONE (restart the phone; then: upower -d | grep -E 'percentage|state')"
