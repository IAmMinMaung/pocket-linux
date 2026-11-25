#!/bin/bash
# Speakers and built-in microphones.
#
#   audio.sh AUDIO_DIR [TABLES_DIR]
#
# AUDIO_DIR   Omarchy Mobile's device/dodge/audio (OnePlus-dodge.m4, ucm2/, wireplumber/), copied to the phone
# TABLES_DIR  the four aw882308-*.bin amplifier register tables made from this phone's own aw882xx_acf.bin
#             (scripts/aw882xx-acf-to-tables.py). WITHOUT THEM THE SPEAKERS STAY SILENT: the amplifiers power up
#             and take the audio clock but pass no sound from their power-on defaults.
#
# Needs the battery step first (it installs the DSP firmware the sound card depends on).
# The amplifier driver caps the volume about 30 dB below full scale because Linux has no speaker protection for
# this phone. Do not raise that cap.
. "$(dirname "$0")/common.sh"
A=${1:?usage: audio.sh AUDIO_DIR [TABLES_DIR]}; T=${2:-}
[ -f "$A/OnePlus-dodge.m4" ] && [ -d "$A/ucm2/OnePlus/dodge" ] || { echo "!!  $A is not Omarchy's device/dodge/audio"; exit 1; }
[ -f $FW/adsp.mbn ] || { echo "!!  run the battery step first (DSP firmware missing)"; exit 1; }
TOPO_REPO=https://github.com/linux-msm/audioreach-topology; TOPO_COMMIT=7c2c611

say "packages"
apt_get install --no-install-recommends alsa-utils alsa-ucm-conf m4 git ca-certificates

say "sound topology (built here from $TOPO_REPO at $TOPO_COMMIT)"
W=$(mktemp -d); trap 'rm -rf $W' EXIT
git clone -q $TOPO_REPO $W/topo; git -C $W/topo checkout -q $TOPO_COMMIT
(cd $W/topo && m4 -I . "$A/OnePlus-dodge.m4" > $W/OnePlus-dodge.conf)
alsatplg -c $W/OnePlus-dodge.conf -o $W/OnePlus-dodge-tplg.bin
install -Dm644 $W/OnePlus-dodge-tplg.bin /lib/firmware/qcom/sm8750/OnePlus-dodge-tplg.bin

say "sound card profile (UCM) and default volume"
U=/usr/share/alsa/ucm2
install -d $U/OnePlus/dodge $U/conf.d/sm8750
install -m644 "$A"/ucm2/OnePlus/dodge/*.conf $U/OnePlus/dodge/
# The capture stream only does 2 channels; with 1 declared, PipeWire 1.0 drops the whole profile.
sed -i 's/^\(\s*CaptureChannels\) 1$/\1 2/' $U/OnePlus/dodge/HiFi.conf
ln -sfn ../../OnePlus/dodge/OnePlus-dodge.conf $U/conf.d/sm8750/OnePlus-dodge.conf
install -Dm644 "$A/wireplumber/60-dodge-speaker-volume.conf" /etc/wireplumber/wireplumber.conf.d/60-dodge-speaker-volume.conf

if [ -n "$T" ]; then
    say "amplifier register tables"
    for f in aw882308-34.bin aw882308-34-receiver.bin aw882308-35.bin aw882308-35-receiver.bin; do
        [ "$(stat -c %s "$T/$f")" = 300 ] || { echo "!!  $T/$f missing or not 300 bytes"; exit 1; }
        install -m644 "$T/$f" /lib/firmware/$f
    done
elif [ -s /lib/firmware/aw882308-34.bin ] && [ -s /lib/firmware/aw882308-35.bin ]; then
    echo "amplifier tables already installed"
else
    echo "NOTE: no amplifier tables given; the speakers will be silent until they are installed"
fi

say "service that sets the speaker route once the card is up"
cat > /etc/systemd/system/oneplus13-audio.service <<'U'
[Unit]
Description=OnePlus 13: speaker route and amplifier level once the sound card is up
After=sound.target
[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/bin/sh -c "i=0; until grep -q OnePlusdodge /proc/asound/cards || [ $i -ge 90 ]; do sleep 1; i=$((i+1)); done; grep -q OnePlusdodge /proc/asound/cards || exit 0; amixer -q -c OnePlusdodge cset name=\"SECONDARY_MI2S_RX Audio Mixer MultiMedia1\" 1; amixer -q -c OnePlusdodge cset name=\"Left Amp Volume\" 703; amixer -q -c OnePlusdodge cset name=\"Right Amp Volume\" 703"
TimeoutStartSec=120
[Install]
WantedBy=multi-user.target
U
systemctl daemon-reload; systemctl enable -q oneplus13-audio.service
echo "AUDIO-DONE (restart the phone; then: speaker-test -D plughw:OnePlusdodge,0 -c 2 -t sine -l 1)"
echo "Never unload the sound card modules or unbind q6apm-dai once the topology is loaded: the kernel oopses."
