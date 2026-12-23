#!/bin/bash
# RetroArch on the tablet: touch and game controllers in its menus, and a folder for games.
# Run it as your normal user, no root needed. Safe to run again.
#
# Touch in the menus is off by default on Linux, and Arch has no package with RetroArch's
# button maps, so without this neither a finger nor a controller does anything there.
set -u
MAPS=054056810fc306ab307498511d0c2971cadd7420 # libretro/retroarch-joypad-autoconfig
C=${XDG_CONFIG_HOME:-$HOME/.config}/retroarch
CFG=$C/retroarch.cfg; AUTO=$C/autoconfig; ROMS=$HOME/ROMs
WAIT=${WAIT:-60}; EV=${EV:-/dev/input}; CLASS=${CLASS:-/sys/class/input} # changed only by tests
say() { printf '\n>>> %s\n' "$*"; }
stop() { printf '\nSTOPPED: %s\n' "$*"; exit 1; }

[ "$(id -u)" != 0 ] || stop "run this as your normal user, not as root"
command -v retroarch > /dev/null || stop "RetroArch is not installed"

say "1/4 Close RetroArch"
pkill -x -u "$(id -u)" retroarch 2> /dev/null
for _ in $(seq 20); do pgrep -x -u "$(id -u)" retroarch > /dev/null || break; sleep 0.5; done
pkill -KILL -x -u "$(id -u)" retroarch 2> /dev/null && sleep 1 # it can ignore the first request
pgrep -x -u "$(id -u)" retroarch > /dev/null && stop "RetroArch is still open. Close it, then run this again"
echo ok

say "2/4 Button maps for controllers, from the RetroArch project"
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
curl -fsSL --retry 2 --max-time 60 -o "$T/maps.tar.gz" \
	"https://github.com/libretro/retroarch-joypad-autoconfig/archive/$MAPS.tar.gz" || stop "the download failed. Is the Wi-Fi on?"
tar -xzf "$T/maps.tar.gz" -C "$T" || stop "the download is damaged, run this again"
S=$T/retroarch-joypad-autoconfig-$MAPS
[ -f "$S/udev/8BitDo_Ultimate_2C_Wireless_Controller_BT.cfg" ] || stop "the download is not what it should be"
mkdir -p "$AUTO/udev" "$AUTO/sdl2" && cp "$S"/udev/*.cfg "$AUTO/udev/" && cp "$S"/sdl2/*.cfg "$AUTO/sdl2/" || stop "cannot write to $AUTO"
echo "ok: $(find "$AUTO/udev" -name '*.cfg' | wc -l) maps"

say "3/4 Settings"
if [ -f "$CFG" ]; then
	[ -f "$CFG.before-setup" ] || cp "$CFG" "$CFG.before-setup" || exit 1
elif [ -f /etc/retroarch.cfg ]; then
	cp /etc/retroarch.cfg "$CFG" || exit 1 # what RetroArch does on its first start
else
	: > "$CFG" || exit 1
fi
[ -z "$(tail -c1 "$CFG")" ] || echo >> "$CFG"
set_key() { # name value
	if grep -q "^$1 *=" "$CFG"; then
		sed -i "s|^$1 *=.*|$1 = \"$2\"|" "$CFG"
	else
		printf '%s = "%s"\n' "$1" "$2" >> "$CFG"
	fi
	grep -qxF "$1 = \"$2\"" "$CFG" || stop "could not change $1 in $CFG"
}
mkdir -p "$ROMS"/{NES,"Super Nintendo","Nintendo 64","Nintendo DS","Game Boy","Game Boy Advance",Genesis,Dreamcast,PlayStation,PSP} || exit 1
set_key menu_pointer_enable true          # touch in the menus
set_key input_autodetect_enable true      # use the button maps
set_key joypad_autoconfig_dir "$AUTO"
set_key menu_swap_ok_cancel_buttons true  # lower button (A) = OK, right button (B) = back
# where "Load Content" starts, unless you chose a folder yourself
grep -qE '^rgui_browser_directory *= *"?[~/]' "$CFG" || set_key rgui_browser_directory "$ROMS"
echo "ok: touch is on, the games folder is $(sed -n 's/^rgui_browser_directory *= *"\(.*\)"$/\1/p' "$CFG")"

say "4/4 Look for the controller"
PAD=
find_pad() { # sets PAD, NAME, IDS
	local d s
	for d in "$EV"/event*; do
		udevadm info -q property -n "$d" 2> /dev/null | grep -x ID_INPUT_JOYSTICK=1 > /dev/null || continue
		s=$CLASS/${d##*/}/device
		PAD=$d; NAME=$(cat "$s/name"); IDS=$(cat "$s/id/vendor"):$(cat "$s/id/product")
		return 0
	done
	return 1
}
if ! find_pad; then
	echo "Turn the controller on now: press its Home button. Waiting up to $WAIT seconds..."
	for _ in $(seq "$WAIT"); do sleep 1; find_pad && break; done
fi
if [ -z "$PAD" ]; then
	ON=$(timeout 5 bluetoothctl devices Connected 2> /dev/null | grep '^Device' | cut -d' ' -f3-)
	echo "Linux sees no controller. Connected Bluetooth devices: ${ON:-none}"
	[ -e /dev/uhid ] && echo "UHID: there" || echo "UHID: missing in this kernel"
	printf '\nTOUCH-DONE, CONTROLLER-MISSING\n'
	exit 0
fi
echo "found: $NAME ($IDS) on $PAD"
[ -r "$PAD" ] && [ -w "$PAD" ] || { printf 'but your user may not open it\n\nTOUCH-DONE, CONTROLLER-NO-ACCESS\n'; exit 0; }
V=$((16#${IDS%:*})); P=$((16#${IDS#*:}))
MAP=$(grep -lE "^input_product_id *= *\"?$P\"?\s*$" "$AUTO"/udev/*.cfg | tr '\n' '\0' | xargs -0 -r grep -lE "^input_vendor_id *= *\"?$V\"?\s*$" | head -n1)
[ -n "$MAP" ] || MAP=$(grep -lxF "input_device = \"$NAME\"" "$AUTO"/udev/*.cfg | head -n1)
[ -n "$MAP" ] || { printf 'but there is no button map for it\n\nTOUCH-DONE, CONTROLLER-NO-MAP\n'; exit 0; }
echo "its button map: ${MAP##*/}"
# Also for RetroArch: until a pad has sent something, its right stick counts as a trigger there
echo "Press the A button on the controller now."
# EV_KEY (1), a button code, pressed (1): a stick that trembles is not a press
timeout "$WAIT" python3 -c '
import struct, sys
with open(sys.argv[1], "rb", buffering=0) as f:
    while True:
        kind, code, value = struct.unpack("HHi", f.read(24)[16:])
        if kind == 1 and value == 1 and 0x130 <= code < 0x140: break
' "$PAD" || { printf 'no button press arrived\n\nTOUCH-DONE, CONTROLLER-SILENT\n'; exit 0; }
echo "ok: the press arrives"
printf '\nALL-DONE. Open RetroArch now.\n'
