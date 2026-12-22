#!/bin/bash
# Put boot-0106.img (tools/build-fix-0106.sh) on the boot partition of a running
# Galaxy Tab S7+ Wi-Fi. Run on the tablet, as root, with these files next to it:
# boot-0106.img boot-before-0106.img SHA256SUMS
#
# install-boot-0106.sh check     only look, change nothing
# install-boot-0106.sh install   check, back up, write, read back; undo on a difference
# install-boot-0106.sh restore   put the backup back
# install-boot-0106.sh after     only look, after the restart
set -uo pipefail
export LC_ALL=C
D=$(dirname "$(realpath "$0")")
PART=${PART:-/dev/disk/by-partlabel/boot}; ROOT=${ROOT:-}   # both only for tests
SIZE=71303168; KERNEL=7.4.0-rc5-gts7xl
SAVE=$ROOT/boot/gts7xl; BACKUP=$SAVE/boot-before-0106.img; RAM=/dev/shm/boot-0106
stop() { printf '\nSTOPPED: %s\n' "$*"; exit 1; }
ok() { echo "ok: $*"; }
sha() { sha256sum | cut -d' ' -f1; }
read1() { local v=; { read -r v < "$1"; } 2>/dev/null; echo "${v:-not there}"; }
listed() { awk -v n="$1" '$2==n {print $1}' "$D/SHA256SUMS"; }
partsize() { if [ -b "$PART" ]; then blockdev --getsize64 "$PART"; else stat -c %s "$PART"; fi; }
writepart() { dd if="$1" of="$PART" bs=1M oflag=direct conv=notrunc,fsync status=none; }
partsha() { dd if="$PART" bs=1M iflag=direct status=none | sha; }

heap() {
	local h=$ROOT/proc/device-tree/reserved-memory/adsp-rpc-remote-heap
	if [ -e "$h/no-map" ]; then echo "fixed (no-map)"
	elif [ -e "$h/reusable" ]; then echo "has the bug (reusable)"
	else echo "unknown"; fi
}
info() {
	echo "running kernel: $(uname -r)"
	echo "audio memory: $(heap)"
	echo "handed to the audio chip: $([ -e /dev/fastrpc-adsp ] && echo yes || echo no)"
	echo "kernel errors since start: oops $(read1 /sys/kernel/oops_count), taint $(read1 /proc/sys/kernel/tainted)"
	grep -E '^(MemFree|MemAvailable|CmaTotal|CmaFree):' /proc/meminfo
	echo "speaker files kept from updates: $(grep -q '^NoExtract.*cs35l41-dsp1-spk-prot' /etc/pacman.conf 2>/dev/null && echo yes || echo NO)"
}
device() {
	[ "$EUID" = 0 ] || stop "run this with sudo"
	tr '\0' '\n' < "$ROOT/proc/device-tree/compatible" 2>/dev/null | grep -Fxq 'samsung,gts7xlwifi' || stop "this is not a Galaxy Tab S7+ Wi-Fi"
	[ -e "$PART" ] || stop "no boot partition found"
	[ "$(partsize)" = "$SIZE" ] || stop "the boot partition has an unexpected size"
	[ "$(head -c 8 "$PART")" = 'ANDROID!' ] || stop "the boot partition holds no Android boot image"
}
STATE=
check() {
	device; ok "Galaxy Tab S7+ Wi-Fi, boot partition found"
	[ "$(uname -r)" = "${WANT_KERNEL:-$KERNEL}" ] || stop "running kernel is $(uname -r), expected $KERNEL"
	ok "running kernel matches"
	local f n s
	for f in boot-0106.img boot-before-0106.img; do
		s=$(listed "$f")
		[ -n "$s" ] && [ -f "$D/$f" ] || stop "$f or its checksum is missing"
		[ "$(sha < "$D/$f")" = "$s" ] || stop "$f is damaged, copy it again"
	done
	ok "both image files are complete"
	for f in boot-before-0106.img boot-0106.img; do
		n=$(stat -c %s "$D/$f"); [ "$n" -lt "$SIZE" ] || stop "$f is too big"
		[ "$(head -c "$n" "$PART" | sha)" = "$(listed "$f")" ] && STATE=$f
	done
	case $STATE in
	boot-before-0106.img) ok "the boot partition holds the image we expect" ;;
	boot-0106.img) ok "the new image is already installed" ;;
	*) stop "the boot partition holds an image I do not know. Nothing was changed" ;;
	esac
	local b c
	for b in "$ROOT"/sys/class/power_supply/*; do
		[ "$(read1 "$b/type")" = Battery ] && [ "$(read1 "$b/scope")" != Device ] || continue
		c=$(read1 "$b/capacity"); [[ $c =~ ^[0-9]+$ ]] || continue
		[ "$c" -ge 30 ] || stop "battery is at $c %, charge to 30 % first"
		ok "battery $c %"
	done
}
put() { # file in RAM, exactly one partition long
	local want; want=$(sha < "$1")
	writepart "$1" && [ "$(partsha)" = "$want" ]
}

case ${1:-} in
check)
	check; echo; info
	printf '\nCHECK-PASSED\n' ;;
install)
	check
	[ "$STATE" = boot-0106.img ] && { printf '\nINSTALL-PASSED (nothing to do)\n'; exit 0; }
	trap '' HUP INT TERM   # a lost ssh connection must not stop the write halfway
	rm -rf "$RAM"; mkdir -p "$RAM" "$SAVE" || stop "no room in memory"
	dd if="$PART" of="$RAM/old" bs=1M iflag=direct status=none || stop "could not read the boot partition"
	cp "$D/boot-0106.img" "$RAM/new" && truncate -s "$SIZE" "$RAM/new" || stop "no room in memory"
	[ "$(stat -c %s "$RAM/old")" = "$SIZE" ] || stop "short read"
	head -c "$(stat -c %s "$D/boot-before-0106.img")" "$RAM/old" | cmp -s - "$D/boot-before-0106.img" || stop "backup differs"
	cp "$RAM/old" "$BACKUP" && (cd "$SAVE" && sha256sum boot-before-0106.img > boot-before-0106.img.sha256) &&
		sync "$BACKUP" "$BACKUP.sha256" && cmp -s "$RAM/old" "$BACKUP" || stop "could not save the backup. Nothing was changed"
	ok "backup saved: $BACKUP"
	echo "writing the new image, a few seconds. Do not turn the tablet off"
	if put "$RAM/new"; then
		ok "read back, identical"
		rm -rf "$RAM"
		printf '\nINSTALL-PASSED\n'
	else
		echo "the new image did not read back correctly, putting the old one back"
		if put "$RAM/old"; then stop "the old image is back in place and checked. The tablet is as before"
		else stop "the old image could not be written. DO NOT RESTART OR TURN OFF. Send this output"; fi
	fi ;;
restore)
	device
	(cd "$SAVE" && sha256sum -c --status boot-before-0106.img.sha256) || stop "no intact backup in $SAVE"
	trap '' HUP INT TERM
	rm -rf "$RAM"; mkdir -p "$RAM" && cp "$BACKUP" "$RAM/old" || stop "no room in memory"
	put "$RAM/old" || stop "could not write the backup. DO NOT RESTART OR TURN OFF. Send this output"
	rm -rf "$RAM"; printf '\nRESTORE-PASSED\n' ;;
after)
	[ "$EUID" = 0 ] || stop "run this with sudo"
	info; echo
	for r in /sys/class/remoteproc/remoteproc*; do
		echo "chip $(read1 "$r/name"): $(read1 "$r/state")"
	done
	echo "sensor chip crashes since start: $(dmesg | grep -c 'handling crash.*slpi')"
	echo "sensors: $(timeout 20 gts7xl-sensord --list 2>/dev/null | tail -n1)"
	echo "speaker firmware: $(dmesg | grep -c 'cs35l41.*DSP1: Firmware:') loaded, $(dmesg | grep -ci 'cs35l41.*failed') errors"
	echo "failed services: $(systemctl --failed --no-legend --plain 2>/dev/null | awk '{print $1}' | tr '\n' ' ')"
	printf '\nDONE\n' ;;
*) sed -n '6,9s/^# //p' "$0"; exit 1 ;;
esac
