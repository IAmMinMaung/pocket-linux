#!/bin/bash
# Graphics chip (Adreno 830) for the GNOME desktop. Without this everything is drawn on the CPU, which pins
# several cores and heats the phone to 100 C with a browser open.
#  1. The kernel asks for the GPU's "zap" firmware under a OnePlus path; the phone's own copy (put in
#     /lib/firmware/qcom by the vendor-fw build step) is linked there.
#  2. Ubuntu 24.04's Mesa (25.2) does not know the Adreno 830; support starts in Mesa 26.0. Mesa comes from the
#     kisak-mesa archive on Launchpad (a THIRD-PARTY package source): only the eight graphics packages are
#     taken from it.
#  3. The forced software rendering of the image is switched off (backups in /root/software-gl-backup).
# Undo: restore the two backups, `ppa-purge ppa:kisak/kisak-mesa`, remove the link.
. "$(dirname "$0")/common.sh"
[ -f /etc/oneplus13-desktop ] || { echo "no desktop on this image: nothing to do"; exit 0; }
[ -f /lib/firmware/qcom/gen80000_zap.mbn ] || { echo "!!  /lib/firmware/qcom/gen80000_zap.mbn missing (vendor-fw build step)"; exit 1; }
say "GPU firmware link"
mkdir -p $FW; ln -sfn ../../gen80000_zap.mbn $FW/gen80000_zap.mbn
say "Mesa 26 from ppa:kisak/kisak-mesa (third-party)"
apt_get install --no-install-recommends software-properties-common
add-apt-repository -y ppa:kisak/kisak-mesa >/dev/null
apt_get update
apt_get install --only-upgrade libdrm-common libdrm2 libdrm-amdgpu1 libgl1-mesa-dri libglx-mesa0 libegl-mesa0 libgbm1 mesa-libgallium
dpkg-query -W -f '    ${Package} ${Version}\n' libgl1-mesa-dri libdrm2
dpkg --compare-versions "$(dpkg-query -W -f '${Version}' libgl1-mesa-dri)" ge 26 || { echo "!!  Mesa is still older than 26; software rendering left on"; exit 1; }
say "software rendering off"
B=/root/software-gl-backup; mkdir -p $B
[ -f /etc/environment.d/50-oneplus13-software-gl.conf ] && mv /etc/environment.d/50-oneplus13-software-gl.conf $B/
[ -f $B/environment ] || cp /etc/environment $B/environment
sed -i '/^LIBGL_ALWAYS_SOFTWARE=/d; /^MESA_LOADER_DRIVER_OVERRIDE=/d' /etc/environment
echo "GPU-DONE (restart the phone, or 'systemctl restart gdm' which ends the desktop session)"
echo "Note: 'apt upgrade' will later pull the rest of that archive's newer packages too."
