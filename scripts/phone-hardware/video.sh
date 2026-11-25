#!/bin/bash
# Video in the browser: the H.264/AAC decoders and the GPU video output that the desktop image lacks.
# Decoding stays on the CPU (no hardware video decoder under this kernel), so prefer 720p/1080p.
. "$(dirname "$0")/common.sh"
[ -f /etc/oneplus13-desktop ] || { echo "no desktop on this image: nothing to do"; exit 0; }
apt_get install --no-install-recommends gstreamer1.0-libav gstreamer1.0-plugins-bad gstreamer1.0-gl
echo "VIDEO-DONE (close and reopen the browser)"
