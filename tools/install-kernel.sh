#!/bin/bash
# Install the kernel package next to this script on a running Galaxy Tab S7+ Wi-Fi.
# tools/build-kernel.sh copies both to the tablet and starts it.
#
#   sudo bash install-kernel.sh install   check, install, look at the result
#   sudo bash install-kernel.sh after     only look, after the restart
#   sudo bash install-kernel.sh back      put the previous kernel's boot image back
#
# The package's own hook (rootfs/linux-gts7xl.install) writes the boot partition and
# keeps the way back: the boot image that last started and its modules.
set -uo pipefail
export LC_ALL=C
D=$(dirname "$(realpath "$0")")
SAVE=/boot/gts7xl; PREV=$SAVE/boot-prev.img; UNTRIED=/run/linux-gts7xl.untried
LOG=/var/log/install-kernel.log
PART=$(realpath /dev/disk/by-partlabel/boot 2> /dev/null)
# Colors on a terminal, or when the caller asks for them with COLOR=1 because it also writes a file
if [ -t 1 ] || [ -n "${COLOR:-}" ]; then cR=$'\e[1;31m' cG=$'\e[1;32m' cY=$'\e[1;33m' cB=$'\e[1;36m' cN=$'\e[0m'; else cR= cG= cY= cB= cN=; fi
ok() { echo "${cG}ok:${cN} $*"; }
stop() { printf '\n%sSTOPPED: %s%s\n' "$cR" "$*" "$cN"; exit 1; }
read1() { local v=; { read -r v < "$1"; } 2> /dev/null; echo "${v:-not there}"; }
# Does the boot partition start with this file? Read from the storage, not from memory
holds() { blockdev --flushbufs "$PART" && cmp -s -n "$(stat -c %s "$1")" "$1" "$PART"; }
modules() { find "/usr/lib/modules/$1" -name '*.ko' -size +0 2> /dev/null | wc -l; }
# The copy the package's hook makes, if something cut the update off before it was put back
restore() {
	local k=/usr/lib/modules/.keep-$1
	[ -d "$k" ] || return 0
	if [ "$(modules ".keep-$1")" -gt "$(modules "$1")" ]; then
		rm -rf "/usr/lib/modules/$1"; mv "$k" "/usr/lib/modules/$1" || stop "could not put the modules of kernel $1 back"
	fi
	rm -rf "$k"; sync -f /usr/lib/modules
}
# Are the files of these packages on the disk as they are in the package?
same() { local p; for p; do tar -dzf "$p" -C / --wildcards '*.ko' > /dev/null 2>&1 || return 1; done
	tar -xzOf "$1" "${img#/}" | cmp -s - "$img"; }
# What a power cut during pacman leaves behind: its lock and half an entry. Both stop every later run
repair() {
	local d
	if [ -e /var/lib/pacman/db.lck ]; then
		[ -z "$(find /proc/[0-9]*/fd -lname /var/lib/pacman/db.lck -print -quit 2> /dev/null)" ] ||
			stop "pacman is busy. Close the software centre or wait for the update, then run this again"
		rm -f /var/lib/pacman/db.lck; ok "removed the lock of a pacman that was cut off"
	fi
	for d in /var/lib/pacman/local/{linux-gts7xl,hid-apple,hid-magicmouse,gts7xl-tapwake}-[0-9]*/; do
		[ ! -d "$d" ] || { [ -s "$d/desc" ] && [ -s "$d/files" ]; } || { rm -rf "$d"; ok "removed the half entry $(basename "$d")"; }
	done
	restore "$old"
}

device() {
	[ "$EUID" = 0 ] || stop "run this with sudo"
	exec 9> /run/install-kernel.lock; flock -n 9 || stop "this script is already running. Wait for it"
	tr '\0' '\n' < /proc/device-tree/compatible 2> /dev/null | grep -Fxq samsung,gts7xlwifi ||
		stop "this is not a Galaxy Tab S7+ Wi-Fi"
	[ -b "$PART" ] && [ "$(head -c 8 "$PART")" = 'ANDROID!' ] || stop "no boot partition with a boot image found"
}

battery() {
	local b c
	for b in /sys/class/power_supply/*; do
		[ "$(read1 "$b/type")" = Battery ] && [ "$(read1 "$b/scope")" != Device ] || continue
		c=$(read1 "$b/capacity"); [[ $c =~ ^[0-9]+$ ]] || continue
		[ "$c" -ge 30 ] || stop "the battery is at $c %, charge it to 30 % first"
		ok "battery $c %"
	done
}

lock_kernel() { # pacman -Syu must not swap the kernel, whatever repositories are added later
	pacman-conf IgnorePkg | grep -Fxq linux-gts7xl && return 0
	cp -a /etc/pacman.conf /etc/pacman.conf.before-kernel-lock
	sed -i '0,/^\[options\]/s//[options]\nIgnorePkg = linux-gts7xl hid-apple hid-magicmouse/' /etc/pacman.conf
	if pacman-conf IgnorePkg 2> /dev/null | grep -Fxq linux-gts7xl; then
		ok "updates with pacman -Syu leave the kernel alone from now on"
	else
		cp -a /etc/pacman.conf.before-kernel-lock /etc/pacman.conf
		stop "could not add the kernel lock to /etc/pacman.conf"
	fi
}

sleep_hook() { # what runs before and after system sleep. Not part of a package, so it comes along here
	local new=$D/gts7xl-sleep h=/usr/lib/systemd/system-sleep/gts7xl-sleep t=/usr/lib/systemd/gts7xl-sleep.new
	[ -s "$new" ] || return 0
	cmp -s "$new" "$h" && [ -x "$h" ] && return 0
	# Never half a script there, and never one that systemd cannot start: in place in one step
	if mkdir -p "$SAVE" "${h%/*}" && { [ ! -e "$h" ] || cmp -s "$new" "$h" || cp "$h" "$SAVE/gts7xl-sleep.before"; } &&
		install -m755 "$new" "$t" && sync "$t" && mv -f "$t" "$h" && sync -f "$h"; then
		ok "new sleep script, the old one is $SAVE/gts7xl-sleep.before"
	else
		rm -f "$t"
		echo "NOTE: the new sleep script could not be put in place. The kernel does not need it, but do not test sleep"
	fi
}

tap_wake() { # double tap lights the dark screen: the kernel reports it, this small service asks Plasma for the picture
	local p ver old=/etc/udev/rules.d/91-gts7xl-doubletap.rules
	p=$(find "$D/extra" -maxdepth 1 -name 'gts7xl-tapwake-*.pkg.tar.gz' 2> /dev/null | head -n1); [ -f "$p" ] || return 0
	ver=$(tar -xzOf "$p" .PKGINFO 2> /dev/null | sed -n 's/^pkgver = //p')
	if [ "$(pacman -Q gts7xl-tapwake 2> /dev/null)" != "gts7xl-tapwake $ver" ]; then
		pacman -U --noconfirm --overwrite '/usr/bin/gts7xl-tapwake,/usr/lib/systemd/user/gts7xl-tapwake.service,/usr/lib/udev/rules.d/70-gts7xl-tapwake.rules,/usr/share/licenses/gts7xl-tapwake/*' "$p" >> "$LOG" 2>&1 ||
			{ tail -n 3 "$LOG"; echo "NOTE: gts7xl-tapwake could not be installed. The kernel does not need it, but double tap will not light the screen. To try again, on the tablet: sudo bash $D/install-kernel.sh install "; return 0; }
	fi
	# The rule of the first tests did what the package's rule does now
	if [ -f "$old" ] && [ "$(grep -vc '^ACTION=="bind", SUBSYSTEM=="i2c", DRIVER=="fts5cu56a", ATTR{power/wakeup}="enabled"$' "$old")" = 0 ]; then
		rm -f "$old"; udevadm control --reload 2> /dev/null
	fi
	ok "double tap to wake: gts7xl-tapwake $ver, switch $(read1 "$(echo /sys/bus/i2c/drivers/fts5cu56a/*/power/wakeup)")"
}

install_it() {
	device; ok "Galaxy Tab S7+ Wi-Fi"
	(cd "$D" && sha256sum --quiet -c SHA256SUMS) || stop "the copy is damaged, run the command on the PC again"
	local pkg old new ver img n before size need free p name f m was tried
	pkg=$(find "$D" -maxdepth 1 -name 'linux-gts7xl-*.pkg.tar.gz'); [ -f "$pkg" ] || stop "expected one kernel package in $D"
	new=$(tar -tzf "$pkg" | sed -n 's,^usr/lib/gts7xl/boot/boot-\(.*\)\.img$,\1,p')
	ver=$(tar -xzOf "$pkg" .PKGINFO | sed -n 's/^pkgver = //p'); size=$(tar -xzOf "$pkg" .PKGINFO | sed -n 's/^size = //p')
	[ -n "$new" ] && [ -n "$ver" ] && [ -n "$size" ] || stop "the kernel package is not complete"
	old=$(uname -r); img=/usr/lib/gts7xl/boot/boot-$new.img
	ok "running kernel $old, new kernel $new"
	battery; repair

	if [ "$(pacman -Q linux-gts7xl 2> /dev/null)" = "linux-gts7xl $ver" ] &&
		same "$pkg" && holds "$img"; then
		lock_kernel; sleep_hook; tap_wake
		if [ "$old" = "$new" ]; then echo "This kernel is installed and running."
		else echo "This kernel is already installed. Restart the tablet to use it."; fi
		printf "\n${cG}INSTALL-PASSED${cN}\n"; return
	fi
	if [ -e "$UNTRIED" ] && [ "$old" = "$new" ] && same "$pkg"; then
		stop "you went back to kernel $(cat "$SAVE/boot-prev.kernel"). Restart the tablet, then run this again"
	fi
	# Its modules would be swapped under the running kernel
	[ "$old" != "$new" ] || stop "the running kernel has the same name but is another build. Raise BUILD in config/linux.version"

	need=$((size / 1048576 + $(du -sm "/usr/lib/modules/$old" | cut -f1) + 300))
	free=$(df --output=avail -m /usr | tail -n1)
	[ "$free" -ge "$need" ] || stop "only $free MB are free, it needs $need MB"
	ok "$free MB free"
	lock_kernel
	: > "$LOG"
	# Before the kernel: a closed terminal ends this script, but not the service that writes the kernel
	sleep_hook; tap_wake
	before=$(modules "$old")

	set -- "$pkg" # packages with extra modules, if they are installed: they belong to one kernel
	for p in "$D"/*.pkg.tar.gz; do
		name=$(tar -xzOf "$p" .PKGINFO | sed -n 's/^pkgname = //p')
		[ "$p" != "$pkg" ] && pacman -Q "$name" > /dev/null 2>&1 && set -- "$@" "$p"
	done
	echo "installing. Do not turn the tablet off"
	echo "If it should not start later: in the recovery, flash /data/boot/gts7xl/boot-prev.img to Boot"
	# pacman must not delete the modules of a kernel that can still start. The hook tidies up at the end
	printf '%s\n' '[options]' 'NoUpgrade = usr/lib/modules/*' "NoUpgrade = !usr/lib/modules/$new/*" 'Include = /etc/pacman.conf' > /run/install-kernel.conf
	was=$(sha256sum < "$PART"); tried=1; [ ! -e "$UNTRIED" ] || tried=
	# As a service of its own: a lost connection or a closed terminal does not stop it halfway
	systemd-run --quiet --collect --wait --unit=install-kernel -p "StandardOutput=append:$LOG" -p "StandardError=append:$LOG" \
		--setenv=LC_ALL=C systemd-inhibit --what=shutdown:sleep:handle-power-key --who=install-kernel --why="The new kernel is being written" \
		pacman --config /run/install-kernel.conf -U --noconfirm --overwrite '/usr/lib/modules/*,/usr/lib/gts7xl/*' "$@"
	n=$?; grep -E '^(>>>|error|warning: .*(boot|kernel))' "$LOG"
	if [ "$(pacman -Q linux-gts7xl 2> /dev/null)" != "linux-gts7xl $ver" ] || ! same "$@" || ! holds "$img"; then
		tail -n 5 "$LOG"
		restore "$old"; blockdev --flushbufs "$PART"
		# An image that has not started yet is no way back, its modules may be gone
		if [ -n "$tried" ] && [ "$(sha256sum < "$PART")" = "$was" ]; then stop "it did not work ($n). The old kernel is still in place, the tablet still starts"; fi
		if [ "$(cat "$SAVE/boot-prev.kernel" 2> /dev/null)" = "$old" ]; then back; stop "the new kernel did not work ($n). The running kernel was put back, the tablet still starts"; fi
		stop "the boot partition is not right ($n). DO NOT RESTART OR TURN OFF. Send this output"
	fi
	ok "the boot partition holds the new kernel, read back"
	[ "$(modules "$old")" -ge "$before" ] || stop "modules of the running kernel are missing: $(modules "$old") of $before. The new kernel is in place"
	p=$(cat "$SAVE/boot-prev.kernel" 2> /dev/null); [ -n "$p" ] && [ "$(modules "$p")" -gt 1 ] || stop "the way back is not complete. The new kernel is in place"
	ok "the old kernel $p and its $(modules "$p") modules are kept as the way back"
	for m in msm ath11k_pci uhid hid_playstation ntsync zram; do
		f=$(modprobe -n -v -S "$new" "$m" 2>&1) || stop "the new kernel has no module $m: $f"
	done
	ok "$(modules "$new") modules for the new kernel"
	sync
	printf "\n${cG}INSTALL-PASSED${cN}\n""${cY}"'Now restart the tablet when it suits you.'"${cN}"' Until then it runs on with kernel %s.\n' "$old"
}

after() {
	[ "$EUID" = 0 ] || stop "run this with sudo"
	local r c h=/usr/lib/systemd/system-sleep/gts7xl-sleep n=$D/gts7xl-kernel/gts7xl-sleep
	[ -e "$n" ] || n=$D/gts7xl-sleep
	c() { zcat /proc/config.gz | sed -n "s/^CONFIG_$1=//p"; }
	echo "running kernel: $(uname -r), HZ $(c HZ)"
	echo "kernel errors since start: oops $(read1 /sys/kernel/oops_count), taint $(read1 /proc/sys/kernel/tainted)"
	dmesg | grep -E 'WARNING: |BUG: |Oops|Unable to handle' | head -n 5
	r=$(read1 /sys/module/arm_smmu/parameters/disable_bypass)
	echo "memory guard for devices: $([ "$r" = Y ] && echo on || echo OFF), stopped so far: $(dmesg | grep -cE 'Blocked unknown Stream|Unexpected global fault|Unhandled context fault')"
	dmesg | grep -E 'Blocked unknown Stream|Unexpected global fault|Unhandled context fault' | head -n 5 | cut -c1-160
	echo "Samsung's own memory: $(dmesg | grep -E 'uh_heap_region|memory@b1800000' | grep -c ' nomap ') of 2 parts fenced off"
	echo "hangs since start: $(read1 /sys/kernel/hardlockup_count), hardware watchdog: $(read1 /sys/class/watchdog/watchdog0/state)"
	r=$(find /sys/fs/pstore /var/lib/systemd/pstore -name 'console-ramoops*' -printf '%C@ %p\n' 2> /dev/null | sort -n | tail -n 1 | cut -d' ' -f2-)
	if [ -n "$r" ]; then echo "end of the kernel log before this start:"; tail -n 4 "$r" | cut -c1-160 | sed 's/^/  /'; fi
	grep -E '^(MemTotal|MemAvailable|CmaTotal|SwapTotal):' /proc/meminfo
	for r in /sys/class/remoteproc/remoteproc*; do echo "chip $(read1 "$r/name"): $(read1 "$r/state")"; done
	echo "sensors: $(timeout 20 gts7xl-sensord --list 2> /dev/null | tail -n1)"
	echo "speaker firmware: $(dmesg | grep -c 'cs35l41.*DSP1: Firmware:') loaded, $(dmesg | grep -ci 'cs35l41.*failed') errors"
	echo "Wi-Fi: $(nmcli -t -f DEVICE,STATE device 2> /dev/null | grep -m1 '^wl')"
	echo "Bluetooth: $(systemctl is-active bluetooth), controllers can connect: $(modprobe -n uhid 2> /dev/null && [ -c /dev/uhid ] && echo yes || echo NO)"
	echo "failed services: $(systemctl --failed --no-legend --plain 2> /dev/null | awk '{print $1}' | tr '\n' ' ')"
	echo "way back: $(cat "$SAVE/boot-prev.kernel" 2> /dev/null || echo none)"
	if [ ! -e "$n" ]; then echo "sleep script: nothing to compare it with"
	elif cmp -s "$n" "$h" && [ -x "$h" ]; then echo "sleep script: the one that came with the kernel"
	else echo "sleep script: NOT the one that came with the kernel. Run: sudo bash $(dirname "$n")/install-kernel.sh install "; fi
	printf "\n${cG}DONE${cN}\n"
}

back() {
	device
	local k; k=$(cat "$SAVE/boot-prev.kernel" 2> /dev/null)
	[ -n "$k" ] && [ "$(stat -c %s "$PREV" 2> /dev/null)" = "$(blockdev --getsize64 "$PART")" ] &&
		[ "$(head -c 8 "$PREV")" = 'ANDROID!' ] || stop "there is no complete backup in $SAVE"
	restore "$k"
	find "/usr/lib/modules/$k" -name ath11k_pci.ko -size +0 2> /dev/null | grep -q . || stop "the modules of kernel $k are gone"
	if ! holds "$PREV"; then
		trap '' HUP INT TERM TSTP PIPE
		: > "$UNTRIED" # the boot partition no longer holds the running kernel
		dd if="$PREV" of="$PART" bs=1M conv=notrunc,fsync status=none && holds "$PREV" ||
			stop "could not write the old boot image. DO NOT RESTART OR TURN OFF. Send this output"
	fi
	printf "\n${cG}BACK-PASSED${cN}"': the tablet starts kernel %s again. Now restart it.\n' "$k"
}

case ${1:-} in
install) install_it ;;
after) after ;;
back) back ;;
*) sed -n '5,7s/^# *//p' "$0"; exit 1 ;;
esac
