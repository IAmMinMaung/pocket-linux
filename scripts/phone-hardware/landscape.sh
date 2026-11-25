#!/bin/bash
# OPTIONAL: landscape screen at the login screen and in the desktop, with an on-screen keyboard tall enough
# for all its rows.
#
#   landscape.sh USER
. "$(dirname "$0")/common.sh"
U=${1:?usage: landscape.sh USER}; id "$U" >/dev/null
[ -f /etc/oneplus13-desktop ] || { echo "no desktop on this image: nothing to do"; exit 0; }
E=/usr/share/gnome-shell/extensions/osk-landscape@pocket-linux; mkdir -p $E
cat > $E/metadata.json <<'J'
{
  "uuid": "osk-landscape@pocket-linux",
  "name": "Taller on-screen keyboard in landscape",
  "description": "On a phone-sized screen in landscape, GNOME gives the on-screen keyboard a third of the height, which is less than its rows need, so the bottom row (with the ?123 key) falls off the screen. This gives it half the height when a third is too little.",
  "shell-version": ["46", "47", "48", "49"],
  "session-modes": ["user", "unlock-dialog", "gdm"],
  "version": 1
}
J
cat > $E/extension.js <<'J'
import St from 'gi://St';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as Keyboard from 'resource:///org/gnome/shell/ui/keyboard.js';
import {Extension, InjectionManager} from 'resource:///org/gnome/shell/extensions/extension.js';

// Height the keyboard needs for five key rows plus the suggestion bar, in unscaled pixels.
const NEEDED = 215;

export default class OskLandscape extends Extension {
    enable() {
        this._injections = new InjectionManager();
        this._injections.overrideMethod(Keyboard.Keyboard.prototype, '_relayout', () => function () {
            const monitor = Main.layoutManager.keyboardMonitor;
            if (!monitor)
                return;
            this.width = monitor.width;
            if (monitor.width > monitor.height) {
                const scale = St.ThemeContext.get_for_stage(global.stage).scale_factor;
                const third = monitor.height / 3;
                this.height = third >= NEEDED * scale
                    ? third : Math.min(monitor.height / 2, NEEDED * scale);
            } else {
                this.height = monitor.height / 4;
            }
        });
        Main.keyboard._keyboard?._relayout();
    }

    disable() {
        this._injections.clear();
        this._injections = null;
        Main.keyboard._keyboard?._relayout();
    }
}
J
M=$(mktemp); cat > $M <<'X'
<monitors version="2">
  <configuration>
    <logicalmonitor>
      <x>0</x>
      <y>0</y>
      <scale>3</scale>
      <primary>yes</primary>
      <transform>
        <rotation>left</rotation>
        <flipped>no</flipped>
      </transform>
      <monitor>
        <monitorspec>
          <connector>DSI-1</connector>
          <vendor>unknown</vendor>
          <product>unknown</product>
          <serial>unknown</serial>
        </monitorspec>
        <mode>
          <width>1440</width>
          <height>3168</height>
          <rate>120.000</rate>
        </mode>
      </monitor>
    </logicalmonitor>
  </configuration>
</monitors>
X
H=$(getent passwd "$U" | cut -d: -f6)
install -D -m644 -o "$U" -g "$(id -gn "$U")" $M "$H/.config/monitors.xml"
install -D -m644 -o gdm -g gdm $M /var/lib/gdm3/.config/monitors.xml; rm -f $M
G=/etc/gdm3/greeter.dconf-defaults
if ! grep -q osk-landscape $G 2>/dev/null; then
    [ -f $G.orig ] || cp $G $G.orig
    printf "\n# Taller on-screen keyboard when the login screen is in landscape\n[org/gnome/shell]\nenabled-extensions=['osk-landscape@pocket-linux']\n" >> $G
fi
BUS=/run/user/$(id -u "$U")/bus
if [ -S $BUS ]; then sudo -u "$U" DBUS_SESSION_BUS_ADDRESS=unix:path=$BUS gnome-extensions enable osk-landscape@pocket-linux 2>/dev/null || true; fi
echo "LANDSCAPE-DONE (restart the phone; if the keyboard is still short after logging in: gnome-extensions enable osk-landscape@pocket-linux)"
echo "The boot text before the login screen stays portrait."
