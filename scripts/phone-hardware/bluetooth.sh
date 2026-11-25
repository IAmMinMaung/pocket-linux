#!/bin/bash
# Bluetooth. The controller loads its firmware but has no address, so BlueZ lists it as unconfigured. This gives
# it one made from /etc/machine-id (stable for the life of the installation) every time the controller appears.
. "$(dirname "$0")/common.sh"
apt_get install --no-install-recommends bluez
cat > /usr/local/sbin/oneplus13-bt-address <<'S'
#!/bin/sh
i=0
while [ ! -e /sys/class/bluetooth/hci0 ] && [ $i -lt 30 ]; do sleep 1; i=$((i+1)); done
[ -e /sys/class/bluetooth/hci0 ] || { echo "no hci0"; exit 0; }
sleep 2
if bluetoothctl list 2>/dev/null | grep -q Controller; then echo "hci0 already has an address"; exit 0; fi
H=$(sha256sum /etc/machine-id | cut -c1-10 | tr a-f A-F)
A="02:$(echo $H | cut -c1-2):$(echo $H | cut -c3-4):$(echo $H | cut -c5-6):$(echo $H | cut -c7-8):$(echo $H | cut -c9-10)"
# btmgmt hangs without a terminal, hence script(1)
timeout 20 script -qec "btmgmt --index 0 public-addr $A" /dev/null
sleep 2
bluetoothctl list
S
chmod 755 /usr/local/sbin/oneplus13-bt-address
cat > /etc/systemd/system/oneplus13-bt-address.service <<'U'
[Unit]
Description=OnePlus 13: give the Bluetooth controller its address
After=bluetooth.service
Wants=bluetooth.service
[Service]
Type=oneshot
RemainAfterExit=yes
TimeoutStartSec=90
ExecStart=/usr/local/sbin/oneplus13-bt-address
[Install]
WantedBy=multi-user.target
U
systemctl daemon-reload; systemctl enable -q oneplus13-bt-address.service; systemctl restart oneplus13-bt-address.service || true
bluetoothctl list || true
echo BLUETOOTH-DONE
