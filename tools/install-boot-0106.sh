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
RESULT=/run/boot-0106.result; LOCK=/run/boot-0106.lock
# The link can vanish for a moment when udev looks at the partition again: resolve it once
PART=$(realpath "$PART")
say() { printf '\n%s\n' "$*"; echo "$(date '+%H:%M:%S') $*" >> "$RESULT"; }
stop() { printf '\nSTOPPED: %s\n' "$*"; exit 1; }
ok() { echo "ok: $*"; }
sha() { sha256sum | cut -d' ' -f1; }
read1() { local v=; { read -r v < "$1"; } 2>/dev/null; echo "${v:-not there}"; }
listed() { awk -v n="$1" '$2==n {print $1}' "$D/SHA256SUMS"; }
partsize() { if [ -b "$PART" ]; then blockdev --getsize64 "$PART"; else stat -c %s "$PART"; fi; }
mib() { dd if="$1" of="$PART" bs=1M oflag=direct conv=nocreat,notrunc,fsync status=none "${@:2}"; }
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
	exec 9> "$LOCK" && flock -n 9 || stop "another run of this script is still working. Wait for it and do not restart the tablet"
	tr '\0' '\n' < "$ROOT/proc/device-tree/compatible" 2>/dev/null | grep -Fxq 'samsung,gts7xlwifi' || stop "this is not a Galaxy Tab S7+ Wi-Fi"
	[ -b "$PART" ] || { [ -n "$ROOT" ] && [ -f "$PART" ]; } || stop "no boot partition found"
	[ "$(partsize)" = "$SIZE" ] || stop "the boot partition has an unexpected size"
}
memfree() { awk '/^MemFree:/ {print int($2/1024)}' "${MEMINFO:-/proc/meminfo}"; }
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
	*) [ -s "$RESULT" ] && { echo "earlier runs since the start:"; cat "$RESULT"; }
		if [ -f "$BACKUP" ]; then
			stop "the boot partition holds neither image. An earlier write may have been cut off. DO NOT RESTART. Run this script again with the word restore"
		fi
		stop "the boot partition holds an image I do not know. This run changed nothing" ;;
	esac
	local b c
	for b in "$ROOT"/sys/class/power_supply/*; do
		[ "$(read1 "$b/type")" = Battery ] && [ "$(read1 "$b/scope")" != Device ] || continue
		c=$(read1 "$b/capacity"); [[ $c =~ ^[0-9]+$ ]] || continue
		[ "$c" -ge 30 ] || stop "battery is at $c %, charge to 30 % first"
		ok "battery $c %"
	done
}
# Write a file from RAM, exactly one partition long, then read it back.
# The first MiB (kernel size) and the device tree near the end must fit each other. Written
# last for the new image and first for the old one, every step in between can still start.
put() { # file, last|first
	local want got
	want=$(sha < "$1"); [ "${#want}" = 64 ] || return 1
	if [ "$2" = last ]; then mib "$1" skip=1 seek=1 && mib "$1" count=1
	else mib "$1" count=1 && mib "$1" skip=1 seek=1; fi || return 1
	got=$(partsha); [ "$got" = "$want" ]
}
SLOW=
slowhint() { # says something if the write takes far too long
	( exec 9>&- 2>/dev/null; sleep "${HINT:-60}" &&   # a killed sleep prints nothing
	  printf '\nStorage is not answering. Leave the tablet on and wait 10 minutes.\nIf nothing changes, force a restart. If Linux then does not start, open OrangeFox and\nflash boot-before-0106.img (in /data/boot/gts7xl, also on the PC) to Boot.\n' ) &
	SLOW=$!
}
slowend() { pkill -KILL -P "$SLOW"; kill -KILL "$SLOW"; wait "$SLOW"; } 2>/dev/null   # it ignores TERM too

case ${1:-} in
check)
	check; echo; info
	printf '\nCHECK-PASSED\n' ;;
install)
	check
	[ "$STATE" = boot-0106.img ] && { printf '\nINSTALL-PASSED (nothing to do)\n'; exit 0; }
	# This kernel can fail once memory is full, so do not start close to that
	[ "$(memfree)" -ge 1000 ] || { sync; echo 1 > /proc/sys/vm/drop_caches; sleep 1; }
	[ "$(memfree)" -ge 1000 ] || stop "only $(memfree) MB of memory is free. Close all apps and run this again"
	ok "$(memfree) MB of memory free"
	# a lost ssh connection must not stop the write halfway
	trap '' HUP INT QUIT TERM TSTP PIPE
	early() { rm -rf "$RAM"; stop "$1. Nothing was changed"; }
	rm -rf "$RAM"; mkdir -p "$RAM" "$SAVE" || early "no room in memory"
	dd if="$PART" of="$RAM/old" bs=1M iflag=direct status=none || early "could not read the boot partition"
	cp "$D/boot-0106.img" "$RAM/new" && truncate -s "$SIZE" "$RAM/new" || early "no room in memory"
	[ "$(head -c "$(stat -c %s "$D/boot-0106.img")" "$RAM/new" | sha)" = "$(listed boot-0106.img)" ] || early "the copy in memory is damaged"
	[ "$(stat -c %s "$RAM/old")" = "$SIZE" ] || early "short read"
	head -c "$(stat -c %s "$D/boot-before-0106.img")" "$RAM/old" | cmp -s - "$D/boot-before-0106.img" || early "the copy of the old image differs"
	cp "$RAM/old" "$BACKUP" && (cd "$SAVE" && sha256sum boot-before-0106.img > boot-before-0106.img.sha256) &&
		sync "$BACKUP" "$BACKUP.sha256" && cmp -s "$RAM/old" "$BACKUP" || early "could not save the backup"
	ok "backup saved: $BACKUP"
	echo "writing the new image, a few seconds. Do not turn the tablet off"
	slowhint
	if put "$RAM/new" last; then
		slowend; ok "read back, identical"
		rm -rf "$RAM"
		say "INSTALL-PASSED"
	else
		echo "the new image did not read back correctly, putting the old one back"
		if put "$RAM/old" first; then
			slowend; rm -rf "$RAM"
			say "STOPPED: the old image is back in place and checked. The tablet is as before"
		else
			slowend
			say "STOPPED: the old image could not be written. DO NOT RESTART OR TURN OFF. Send this output"
		fi
		exit 1
	fi ;;
restore)
	device
	(cd "$SAVE" && sha256sum -c --status boot-before-0106.img.sha256) || stop "no intact backup in $SAVE"
	trap '' HUP INT QUIT TERM TSTP PIPE
	rm -rf "$RAM"; mkdir -p "$RAM" && cp "$BACKUP" "$RAM/old" && cmp -s "$BACKUP" "$RAM/old" || stop "no room in memory"
	[ "$(stat -c %s "$RAM/old")" = "$SIZE" ] || stop "the backup has an unexpected size"
	slowhint
	if put "$RAM/old" first; then slowend; rm -rf "$RAM"; say "RESTORE-PASSED"
	else slowend; say "STOPPED: could not write the backup. DO NOT RESTART OR TURN OFF. Send this output"; exit 1; fi ;;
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
