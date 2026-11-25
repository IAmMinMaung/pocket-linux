#!/bin/bash
# USB keyboards, hubs and docks.
#  - The Type-C mode driver crashes the kernel when a hub is plugged in (NULL pointer in the audio codec's plug
#    detection). Host mode does not need it (roles come from ucsi_glink), so it is kept from loading.
#  - The phone's port supplies no power under Linux, so devices must sit behind a POWERED hub or dock. A dock that
#    also charges the phone leaves the port in device mode; the service switches it to host when power arrives
#    and no computer configures the port within 8 seconds, and back when the power goes away.
. "$(dirname "$0")/common.sh"
cat > /etc/modprobe.d/oneplus13-no-altmode.conf <<'C'
# OnePlus 13: the Type-C mode worker crashes the kernel in the audio codec when a hub or keyboard is plugged in.
# Role switching comes from ucsi_glink, so USB host mode does not need this module.
blacklist pmic_glink_altmode
install pmic_glink_altmode /bin/false
C
cat > /usr/local/sbin/oneplus13-usb-dock <<'S'
#!/bin/sh
ROLE=$(ls -d /sys/class/usb_role/*usb-role-switch | head -1)/role
VBUS=/sys/class/power_supply/qcom-battmgr-usb/voltage_now
forced=0; wait=0
while sleep 2; do
    v=$(cat $VBUS 2>/dev/null || echo 0); r=$(cat $ROLE 2>/dev/null)
    if [ "$forced" = 1 ]; then
        if [ "$v" -lt 2000000 ]; then echo device > $ROLE; forced=0; wait=0; fi
        continue
    fi
    s=$(cat /sys/class/udc/*/state 2>/dev/null)
    if [ "$r" = device ] && [ "$v" -gt 4000000 ] && [ "$s" != configured ]; then
        wait=$((wait+1))
        if [ $wait -ge 4 ]; then echo host > $ROLE && forced=1; wait=0; fi
    else
        wait=0
    fi
done
S
chmod 755 /usr/local/sbin/oneplus13-usb-dock
cat > /etc/systemd/system/oneplus13-usb-dock.service <<'U'
[Unit]
Description=OnePlus 13: use a powered USB dock (switch the port to host when a dock, not a computer, supplies power)
[Service]
ExecStart=/usr/local/sbin/oneplus13-usb-dock
Restart=on-failure
[Install]
WantedBy=multi-user.target
U
systemctl daemon-reload; systemctl enable -q --now oneplus13-usb-dock.service
echo "USB-DONE (the module block takes effect at the next restart; needs the battery step for the port voltage)"
