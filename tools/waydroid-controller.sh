#!/bin/bash
# Waydroid: a controller that is already on when Android starts works right away.
#
#   sudo bash waydroid-controller.sh          once, on the tablet. It counts from the next start of Android
#   sudo bash waydroid-controller.sh remove   take it out again
#
# Android makes the file of an input device when the kernel reports that it was switched on. In
# Waydroid it cannot ask for the devices that are there already, because /sys is read-only. So
# after its start Android makes the missing ones itself here, but only for game controllers:
# touch, keyboard and buttons reach Android through the window. See docs/waydroid-droidloom.md, 2.5
set -euo pipefail
E=/var/lib/waydroid/overlay/system/etc
[ "$EUID" = 0 ] || exec sudo bash "$0" "$@"
[ -d /var/lib/waydroid/overlay ] || { echo "STOPPED: Waydroid is not set up on this tablet"; exit 1; }
if [ "${1:-}" = remove ]; then rm -f "$E/controllers.sh" "$E/init/touch-with-controller.rc"; echo "WAYDROID-CONTROLLER-REMOVED"; exit; fi
umask 022; mkdir -p "$E/init"
cat > "$E/controllers.sh" << 'EOF'
# Runs in Android, as root with the group input, so that a new file has the right owner at once
umask 007
odd() { case $1 in *[13579bdf]) return 0;; esac; return 1; }
for d in /sys/class/input/event*; do
	n=/dev/input/${d##*/}
	[ ! -e "$n" ] || continue
	set -- $(cat "$d/device/capabilities/key")
	[ $# -ge 5 ] || continue
	shift $(($# - 5))
	# The keys 256 to 319. 288 is the first one of a joystick, 304 the first one of a gamepad
	k=0000000000000000$1 # leading zeros are left out in /sys
	if odd "${k%????????????}" || odd "${k%????????}"; then
		set -- $(sed 's/:/ /' "$d/dev")
		mknod "$n" c "$1" "$2" && log -t controllers "$n: $(cat "$d/device/name")"
	fi
done
EOF
cat > "$E/init/touch-with-controller.rc" << 'EOF'
on post-fs
    mkdir /dev/input 0755 system system

on property:sys.boot_completed=1
    exec_background - root input -- /system/bin/sh /system/etc/controllers.sh
EOF
chmod 644 "$E/controllers.sh" "$E/init/touch-with-controller.rc"
echo "WAYDROID-CONTROLLER-DONE. It counts from the next start of Android"
