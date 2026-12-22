#!/bin/bash
# Add the uhid module to a tablet that runs a kernel without it.
#
# Bluetooth LE controllers, keyboards and mice need /dev/uhid: bluetoothd hands their
# input to the kernel through it. Without CONFIG_UHID they connect, but no app sees them.
# The module is built with the settings the tablet's running kernel reports itself, and
# loaded once before it is installed. The boot partition is not touched.
#
# On the PC:      add-uhid.sh <kernel folder with linux/ and out/> <user@tablet>
# On the tablet:  sudo bash add-uhid.sh on-tablet   (the PC part does this)
#                 sudo bash add-uhid.sh undo        (take it out again)
set -Eeuo pipefail
export LC_ALL=C
trap 'printf "\nSTOPPED at line %s\n" "$LINENO"' ERR
SELF=$(realpath "$0"); D=$(dirname "$SELF")
say() { printf '\n>>> %s\n' "$*"; }
ok() { echo "ok: $*"; }
stop() { printf '\nSTOPPED: %s\n' "$*"; exit 1; }

# --- on the tablet, as root
SYS=${SYS:-}; DEV=${DEV:-/dev/uhid} # only for tests
bluetooth_again() {
	systemctl restart bluetooth && sleep 2 && systemctl is-active --quiet bluetooth ||
		stop "Bluetooth did not come back. Restart the tablet"
}
on_tablet() {
	[ "$EUID" = 0 ] || stop "run this with sudo"
	local k m new have
	k=$(uname -r); m=$SYS/usr/lib/modules/$k/kernel/drivers/hid/uhid.ko
	if [ -c "$DEV" ] && modprobe -n uhid 2> /dev/null; then
		ok "this kernel already has UHID"
	else
		(cd "$D" && sha256sum --quiet -c SHA256SUMS) || stop "the copy is damaged, run the command on the PC again"
		new=$(modinfo -F vermagic "$D/uhid.ko"); have=$(modinfo -F vermagic hidp)
		[ "$new" = "$have" ] || stop "the module is for '$new', this tablet has '$have'"
		[ -d "$SYS/sys/module/uhid" ] || insmod "$D/uhid.ko" || stop "the kernel refused the module: $(dmesg | tail -n 2)"
		udevadm settle -t 5 || true
		[ -c "$DEV" ] || stop "the module is loaded, but $DEV is missing"
		ok "the kernel takes the module"
		install -D -m 644 "$D/uhid.ko" "$m" && depmod "$k" && sync || stop "could not install the module"
		modprobe -n uhid || stop "the module is not found after installing it"
		ok "installed, from now on it loads by itself"
	fi
	bluetooth_again
	ok "Bluetooth restarted"
}
undo() {
	[ "$EUID" = 0 ] || stop "run this with sudo"
	systemctl stop bluetooth || true
	rmmod uhid 2> /dev/null || true
	rm -f "$SYS/usr/lib/modules/$(uname -r)/kernel/drivers/hid/uhid.ko"
	depmod "$(uname -r)"
	bluetooth_again
	ok "UHID is out again"
}
case ${1:-} in
on-tablet) on_tablet; exit ;;
undo) undo; exit ;;
esac

# --- on the PC
[ $# = 2 ] || { sed -n '2,12s/^# \?//p' "$SELF"; exit 1; }
BASE=$(realpath "$1"); T=$2; W=$(dirname "$D")/work; O=$W/out
trap 'printf "\nSTOPPED at line %s. Log: %s\n" "$LINENO" "$W/build.log"' ERR
for t in make gcc flex bison bc perl python3 ssh tar sha256sum; do
	command -v "$t" > /dev/null || stop "$t is not installed"
done
[ -f "$BASE/linux/drivers/hid/uhid.c" ] || stop "no kernel source in $BASE/linux"
mkdir -p "$O"; : > "$W/build.log"
tab() { ssh -o ConnectTimeout=15 -o ControlMaster=auto -o ControlPath="$W/ssh" -o ControlPersist=10m "$@"; }
trap 'ssh -o ControlPath="$W/ssh" -O exit "$T" 2> /dev/null || true' EXIT

say "1/4 Ask the tablet"
tab "$T" 'uname -r; zcat /proc/config.gz' > "$W/tablet.txt" || stop "cannot reach $T. Is the tablet on and connected?"
K=$(head -n1 "$W/tablet.txt"); tail -n +2 "$W/tablet.txt" > "$W/tablet.config"
grep -q '^CONFIG_HID=y' "$W/tablet.config" || stop "the tablet did not send its kernel settings"
if grep -q '^CONFIG_UHID=' "$W/tablet.config"; then stop "the tablet's kernel $K was built with UHID, nothing to add"; fi
ok "kernel $K, built without UHID"
tab "$T" 'for m in $(timeout 5 bluetoothctl devices Connected 2> /dev/null | cut -d" " -f2); do
	i=$(timeout 5 bluetoothctl info $m); n=$(echo "$i" | sed -n "s/^[[:space:]]*Name: //p")
	case $i in *00001812-*) echo "connected: $n, a Bluetooth LE input device: needs UHID" ;;
	*00001124-*) echo "connected: $n, a classic Bluetooth input device" ;; esac; done' < /dev/null || true

say "2/4 Build the module"
WANT=$(sed -n 's/^CONFIG_CC_VERSION_TEXT="\(.*\)"$/\1/p' "$W/tablet.config"); GCC=
while read -r g; do
	[ "$("$g" --version 2> /dev/null | head -n1)" = "$WANT" ] && { GCC=$g; break; }
done < <({ command -v aarch64-none-linux-gnu-gcc aarch64-linux-gnu-gcc || true
	find "$BASE" "$HOME" /opt -maxdepth 7 -name 'aarch64*-linux-gnu-gcc' -not -path "$W/*" 2> /dev/null || true; })
[ -n "$GCC" ] || stop "the compiler of the tablet's kernel is not here: $WANT"
ok "compiler: $GCC"
build() {
	make -C "$BASE/linux" O="$O" ARCH=arm64 CROSS_COMPILE="${GCC%gcc}" LOCALVERSION= -j"$(nproc)" "$@" \
		>> "$W/build.log" 2>&1 || { tail -n 20 "$W/build.log"; stop "the build failed"; }
}
# versions of tools that a C module does not use may differ, the PC gets updates
settings() { grep -E '^(# )?CONFIG_' "$1" | grep -vE 'CONFIG_(PAHOLE_|BINDGEN|OPENSSL_SUPPORTS_|(HAVE_)?RUST)' | sort; }
cp "$W/tablet.config" "$O/.config"; build olddefconfig
cp "$O/.config" "$W/before.config"
"$BASE/linux/scripts/config" --file "$O/.config" -m UHID; build olddefconfig
C=$(diff <(settings "$W/before.config") <(settings "$O/.config") | grep '^[<>]' || true)
[ "$C" = $'< # CONFIG_UHID is not set\n> CONFIG_UHID=m' ] || stop "more than UHID would change: $C"
C=$(diff <(settings "$W/tablet.config") <(settings "$W/before.config") | grep '^[<>]' || true)
[ -z "$C" ] || stop "this PC would build with other settings than the tablet's kernel: $C"
ok "settings: the tablet's own, plus UHID"
build modules_prepare
[ "$(cat "$O/include/config/kernel.release")" = "$K" ] || stop "the source is for $(cat "$O/include/config/kernel.release"), the tablet runs $K"
rm -f "$O/vmlinux.o"; warn=
if [ -f "$BASE/out/vmlinux.o" ]; then cp --reflink=auto "$BASE/out/vmlinux.o" "$O/"; else warn=KBUILD_MODPOST_WARN=1; fi
build $warn drivers/hid/uhid.ko
cp "$O/drivers/hid/uhid.ko" "$W/"
grep -aq "vermagic=$K " "$W/uhid.ko" || stop "the module is not for $K"
ok "uhid.ko, $(stat -c %s "$W/uhid.ko") bytes"

say "3/4 Copy it to the tablet"
cp "$SELF" "$D/retroarch-setup.sh" "$W/"
(cd "$W" && sha256sum uhid.ko add-uhid.sh retroarch-setup.sh > SHA256SUMS)
tar -C "$W" -cf - uhid.ko add-uhid.sh retroarch-setup.sh SHA256SUMS | tab "$T" 'mkdir -p uhid && tar -C uhid -xf - && sync' || stop "the copy failed"
ok "it is in the folder uhid on the tablet"

say "4/4 Install it. Type your TABLET password if it asks"
tab -t "$T" 'sudo bash uhid/add-uhid.sh on-tablet && bash uhid/retroarch-setup.sh' || exit 1
