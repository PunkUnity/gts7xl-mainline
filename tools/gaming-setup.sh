#!/bin/bash
# CachyOS's settings that help games, the ones that do something on this tablet.
#
#   sudo bash gaming-setup.sh         set them up. Safe to run again
#   sudo bash gaming-setup.sh undo    take them all out again
#
# Needs our kernel from 7.4 on (compressed swap, ntsync). The files are the ones in
# rootfs/overlay, which new installs get anyway.
set -uo pipefail
export LC_ALL=C
SRC=$(dirname "$(dirname "$(realpath "$0")")")/rootfs/overlay
APPS=/usr/local/share/applications
FILES="etc/sysctl.d/70-gts7xl-games.conf etc/udev/rules.d/61-gts7xl-writeback-limits.rules
	etc/systemd/zram-generator.conf etc/gamemode.ini etc/modules-load.d/gts7xl-ntsync.conf
	usr/local/bin/game-performance"
SAVED=before-gaming-setup
WROTE=/var/lib/gts7xl/gaming-setup.sha256 # what this script wrote, to tell it from files of your own
say() { printf '\n>>> %s\n' "$*"; }
ok() { echo "ok: $*"; }
stop() { printf '\nSTOPPED: %s\n' "$*"; exit 1; }
ours() { [ -e "/$1" ] && { cmp -s "$SRC/$1" "/$1" || grep -Fxqs "$(sha256sum "/$1")" "$WROTE"; }; }
icons() { # RetroArch and PPSSPP: the only ones that profit
	grep -lsE '^Exec=(/usr/bin/)?(retroarch|PPSSPP)' /usr/share/applications/*.desktop
}

[ "$EUID" = 0 ] || stop "run this with sudo"
tr '\0' '\n' < /proc/device-tree/compatible 2> /dev/null | grep -Fxq samsung,gts7xlwifi || stop "this is not a Galaxy Tab S7+ Wi-Fi"

if [ "${1:-}" = undo ]; then
	if ours etc/systemd/zram-generator.conf; then
		systemctl stop systemd-zram-setup@zram0.service 2> /dev/null
		# udev still looks at the device after swapoff, and then it cannot be cleared
		for _ in 1 2 3 4 5; do
			udevadm settle
			[ "$(cat /sys/block/zram0/initstate 2> /dev/null)" = 1 ] || break
			{ echo 1 > /sys/block/zram0/reset; } 2> /dev/null && break
			sleep 1
		done
		systemctl reset-failed systemd-zram-setup@zram0.service 2> /dev/null
	fi
	for f in $FILES; do
		if ours "$f"; then rm -f "/$f"; elif [ -e "/$f" ]; then echo "left alone, not from this script: /$f"; continue; fi
		[ ! -e "/$f.$SAVED" ] || mv "/$f.$SAVED" "/$f"
	done
	for f in "$APPS"/*.desktop; do grep -qs '^Exec=game-performance ' "$f" && rm -f "$f"; done
	rm -f "$WROTE"
	systemctl daemon-reload; udevadm control --reload
	sysctl -q vm.dirty_ratio=20 vm.dirty_background_ratio=10 vm.vfs_cache_pressure=100 vm.swappiness=60 vm.page-cluster=3
	printf '\nUNDO-DONE\n'; exit 0
fi

say "1/4 Kernel"
for m in zram ntsync; do modprobe -n "$m" 2> /dev/null || stop "kernel $(uname -r) has no $m. Install our 7.4 kernel first"; done
ok "$(uname -r)"

say "2/4 Packages"
NEED=; for p in zram-generator python-dbus; do pacman -Q "$p" > /dev/null 2>&1 || NEED="$NEED $p"; done
if [ -n "$NEED" ]; then
	# Arch only supports installing into an up to date system
	pacman-conf IgnorePkg | grep -Fxq linux-gts7xl || stop "the kernel is not locked yet. Run install-kernel.sh first"
	pacman -Syu --noconfirm --needed $NEED || stop "pacman did not finish, see above. Nothing else was changed"
fi
ok "zram-generator, python-dbus"

say "3/4 Settings"
mkdir -p "${WROTE%/*}" || exit 1
for f in $FILES; do
	if [ -e "/$f" ] && ! ours "$f" && [ ! -e "/$f.$SAVED" ]; then cp -a "/$f" "/$f.$SAVED" || stop "cannot save /$f"; fi
	m=644; [ "${f#usr/local/bin/}" = "$f" ] || m=755
	install -D -m "$m" "$SRC/$f" "/$f" || stop "cannot write /$f"
	sha256sum "/$f" >> "$WROTE"
done
mkdir -p "$APPS"
for f in $(icons); do
	sed -E 's,^Exec=,Exec=game-performance ,' "$f" > "$APPS/$(basename "$f")" && ok "$(basename "$f" .desktop) starts with the Performance profile on battery"
done
sysctl -q -p /etc/sysctl.d/70-gts7xl-games.conf || stop "the kernel did not take the memory settings"
modprobe ntsync || stop "ntsync does not load"
udevadm control --reload && udevadm trigger --action=change --subsystem-match=block --property-match=DEVTYPE=disk
systemctl daemon-reload
systemctl start systemd-zram-setup@zram0.service && systemctl start dev-zram0.swap || stop "the compressed swap did not start"

say "4/4 Look at the result"
udevadm settle
swapon --noheadings --show=NAME,SIZE,PRIO | grep -q '^/dev/zram0' || stop "the compressed swap is not on"
ok "compressed swap: $(zramctl --noheadings -o DISKSIZE,ALGORITHM /dev/zram0 | xargs)"
ok "$(sysctl vm.swappiness vm.dirty_ratio vm.vfs_cache_pressure | tr '\n' ' ')"
[ -c /dev/ntsync ] || stop "/dev/ntsync is missing"; ok "ntsync"
printf '\nGAMING-DONE\n'
