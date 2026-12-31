#!/bin/bash
# After the tablet restarted by itself: who did it, and what was going on.
#
#   sudo bash crash-report.sh        on the tablet, before the next restart
#
# Reads the last kernel log, the power chip, the start before this one, and the record that
# Samsung's boot loader keeps in the partition "debug" (kernel build 7 and newer ask for it).
# Saves a copy of the kernel log in /var/log/reset-DATE and changes nothing else. The lines
# are filtered, but look through them before you publish them.
set -uo pipefail
export LC_ALL=C
[ "$EUID" = 0 ] || exec sudo bash "$0" "$@"
# Another root only for the tests
R=${CRASH_ROOT:-}
if [ -t 1 ] || [ -n "${COLOR:-}" ]; then cG=$'\e[1;32m' cB=$'\e[1;36m' cN=$'\e[0m'; else cG= cB= cN=; fi
h() { printf '\n%s== %s%s\n' "$cB" "$*" "$cN"; }
# No serial numbers, addresses or accounts
c() {
	grep -avE 'serial|imei|audit|sshd|sudo|tailscaled|androidboot\.(ap_|em\.did|ucs)' |
		sed -E 's/([0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}/MAC/g; s/[^ ]+@[^ ]+[.][a-z]+/MAIL/g; s/([0-9]{1,3}\.){3}[0-9]{1,3}/ADDRESS/g' |
		cut -c1-170 | head -n "$1"
}
BLOCK='Blocked unknown Stream|Unexpected global fault|Unhandled context fault|gpu fault|hangcheck|GMU|WARNING: |BUG: |Oops'

n=$R/var/log/reset-$(date +%m%d-%H%M)
mkdir -m 700 -p "$n"
cp -r "$R/sys/fs/pstore" "$R/var/lib/systemd/pstore" "$n/" 2> /dev/null
f=$(find "$n" -name 'console-ramoops*' -printf '%T@ %p\n' | sort -n | tail -n 1 | cut -d' ' -f2-)

h "now: $(uname -r), $(uptime -p)"
timeout 20 journalctl --list-boots --no-pager | tail -n 3 | sed -E 's/[0-9a-f]{32}//'

h "the power chip (08c2: 02 = the chip reset itself, 08c5: what turned it off)"
for i in 00 04; do
	printf '%s: ' $i
	dd if="$R/sys/kernel/debug/regmap/0-$i/registers" bs=108 iflag=skip_bytes,count_bytes skip=20160 count=108 2> /dev/null | tr '\n' ' '
	echo
done

h "the last lines of the kernel before it"
if [ -n "$f" ]; then tail -n 12 "$f" | c 12; else echo "none: the tablet was switched off or restarted since"; fi

h "stopped devices and graphics errors before it"
if [ -n "$f" ]; then grep -aE "$BLOCK" "$f" | c 30; fi
timeout 40 journalctl -k -b -1 -o short-monotonic --no-pager 2> /dev/null | grep -E "$BLOCK" | tail -n 30 | c 30

h "the same since this start"
dmesg | grep -E "$BLOCK" | c 20
dmesg | grep -E 'uh_heap|b1800000|failed to reserve|OVERLAP' | c 6

h "Samsung's record"
d=$R/dev/disk/by-partlabel/debug
if [ ! -r "$d" ]; then echo "partition debug not found"; else
	part() { # name, start in KiB, size in KiB, lines
		local t
		t=$(dd if="$d" bs=1024 skip="$2" count="$3" 2> /dev/null | tr -c '\n[:print:]' '\n' | grep -aE '.{6}' | c "$4")
		if [ -n "$t" ]; then printf -- '-- %s\n%s\n' "$1" "$t"; else echo "-- $1: empty"; fi
	}
	echo "header:"; od -An -tx4 -N 48 "$d"
	part "history of resets" 16 556 30
	part "on and off" 572 64 12
	part "TrustZone" 5120 12 60
	part "power controller and comment" 5132 64 40
	echo "-- what the boot loader says about resets, how often"
	dd if="$d" bs=1M skip=1 count=2 2> /dev/null | tr -c '\n[:print:]' '\n' |
		grep -aiE 'reset|reason|upload|fatal|TZBSP|noc_?err|xpu|wdog|watchdog|pon[ _:=]|dload|ramdump' |
		sed -E 's/^.?[{[(] *[0-9.]+ *[])}] *//' | c 4000 | sort | uniq -c | sort -rn | head -n 50
fi
printf '\n%sCRASH-REPORT-DONE%s\n' "$cG" "$cN"
