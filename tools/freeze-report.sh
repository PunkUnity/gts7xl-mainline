#!/bin/bash
# After a freeze: collect what the tablet knows about it, and the state of the sound.
# Changes nothing on the tablet.
#
#   freeze-report.sh user@tablet now   on the PC, while the picture stands still. Do not
#                                      restart the tablet before it is done, about a minute
#   freeze-report.sh user@tablet       on the PC, after a restart. Waits until the tablet answers
#
# "now" shows what KWin, the shell and the display driver wait for. Touch the screen when it
# says so. The report is also saved on the PC, as ~/freeze-now.txt or ~/freeze-report.txt. It
# holds log lines of your programs: look through it before you publish it.
set -uo pipefail
export LC_ALL=C

on_tablet() {
	[ "$EUID" = 0 ] || exec sudo bash "$0" on-tablet "$(id -un)"
	local U=${2:-user} b n
	ID=$(id -u "$U"); H=$(getent passwd "$U" | cut -d: -f6)
	t() { timeout -k 2 "$@" 2>&1; }
	as() { t 8 runuser -u "$U" -- env XDG_RUNTIME_DIR="/run/user/$ID" "$@"; }
	say() { printf '\n== %s\n' "$*"; }
	W='BUG|WARNING: |Oops|Unable to handle|panic|blocked for more|stall|lockup|timed? ?out|fail|error|crash|fatal|q6|adsp|remoteproc|cs35l41|asoc|snd|gpu fault|hangcheck|out of memory|oom|ufshcd|I/O'
	N='Bluetooth|audit|usb usb|thermal_zone'
	say "tablet: $(uname -r), on for $(awk '{print int($1/60)}' /proc/uptime) minutes, oops $(cat /sys/kernel/oops_count), taint $(cat /proc/sys/kernel/tainted)"
	t 10 journalctl --list-boots --no-pager | tail -n 3 | sed -E 's/[0-9a-f]{32}//'
	ls /sys/fs/pstore 2> /dev/null | head
	# The newest start that ended without a proper shutdown is the one that froze
	F=
	for b in -1 -2 -3 -4 -5; do
		t 20 journalctl -b $b --no-pager -n 40 > /tmp/freeze-report.end || break
		grep -qE 'systemd-(poweroff|reboot|halt)\.service|Reached target.*(Power Off|Reboot)|Shutting down\.' /tmp/freeze-report.end || { F=$b; break; }
	done
	rm -f /tmp/freeze-report.end
	if [ -z "$F" ]; then say "no start without a proper shutdown found"; else
		say "the start that froze ($F): what looks wrong in the kernel"
		t 20 journalctl -k -b "$F" --no-pager -o short -n 3000 | grep -iE "$W" | grep -vE "$N|DSP1: |Calibration" | cut -d' ' -f1-3,6- | tail -n 30 | cut -c1-190
		say "its last 45 lines, all programs"
		t 20 journalctl -b "$F" --no-pager -o short -n 1500 | grep -vE 'sshd|sudo|NetworkManager|wpa_supplicant|tailscaled|audit' | cut -d' ' -f1-3,5- | tail -n 45 | cut -c1-190
		say "its sound"
		t 20 journalctl -b "$F" --no-pager -o short | grep -iE 'pulseaudio|audio-up|plasma-pa|snd-sm8250|q6a|cs35l41.*(fail|error)|Session [0-9c]+ of|New session' | grep -v 'sshd' | cut -d' ' -f1-3,5- | tail -n 30 | cut -c1-190
	fi
	say "this start: logins and sound"
	readlink /etc/systemd/system/display-manager.service
	t 20 journalctl -b 0 --no-pager -o short | grep -iE 'pulseaudio|audio-up|q6a|New session|Removed session' | grep -v sshd | cut -d' ' -f1-3,5- | tail -n 20 | cut -c1-190
	ps -eo user:12,lstart,comm | grep -E 'pulseaudio|pipewire|kwin|gnome-shell|COMMAND'
	tail -n 5 /var/log/audio-up.log 2> /dev/null
	as pactl list short modules | grep -vE 'module-(device|stream|card|always|intended|role|rescue|native|dbus|filter|switch)' | cut -c1-170
	grep -rsn 'combine' "$H/.config/pulse" "$H"/.config/plasma*rc /etc/pulse 2> /dev/null | grep -v ':#' | cut -c1-150 | head -n 5
	say "programs that are stuck now"
	ps -eo stat,pid,wchan:30,comm | awk '$1 ~ /^D/' | head
	say "sound"
	shopt -s nullglob
	for n in /sys/class/remoteproc/remoteproc*; do echo "chip $(cat "$n/name"): $(cat "$n/state")"; done
	grep . /proc/asound/cards 2> /dev/null | head -n 4
	for n in /proc/asound/card*/pcm*p/sub0/status; do echo "${n#/proc/asound/} $(head -n1 "$n")"; done
	pgrep -a -f audio-up | cut -c1-80 | head -n 2
	as pactl info | grep -E 'Server Name|Default Sink|refused|failure'
	as pactl list sinks | grep -E '^\s+(Name|State|Mute|Volume|Active Port):' | cut -c1-110
	as pactl list sink-inputs | grep -E '^\s+(Sink|Corked|Mute|Volume|application.name)' | cut -c1-110
	say "RetroArch sound settings"
	grep -E '^audio_(driver|device|enable|mute_enable|mixer_mute_enable|volume|out_rate|latency|sync) ' "$H/.config/retroarch/retroarch.cfg" 2> /dev/null
	printf '\nREPORT-DONE\n'
}

# While the picture stands still: which thread waits for what, does the hardware still report
now_on_tablet() {
	[ "$EUID" = 0 ] || exec sudo bash "$0" on-tablet-now
	local p t f i D
	D=$(mktemp -d); shopt -s nullglob
	say() { printf '\n== %s\n' "$*"; }
	# A file of the display driver can wait for a lock for ever, and then nothing can end the reader
	look() { # file
		local p i
		echo "-- $1"; : > "$D/look"
		cat "$1" > "$D/look" 2>&1 & p=$!
		for ((i = 0; i < 25; i++)); do kill -0 $p 2> /dev/null || break; sleep 0.2; done
		cat "$D/look"
		if kill -0 $p 2> /dev/null; then
			echo "STUCK: reading this does not end. It waits here:"; cat "/proc/$p/stack"
			kill -9 $p; disown $p; D=$(mktemp -d) # it may still write to the old file
		fi
	}
	threads() { # process
		local t
		echo "-- process $1 $(cat "/proc/$1/comm")"; grep -E 'State|VmRSS|VmSwap|Threads' "/proc/$1/status"
		for t in /proc/"$1"/task/*; do
			echo "- thread $(cat "$t/comm"), $(sed -n 's/^State:\t//p' "$t/status"), waits in $(cat "$t/wchan")"
			cat "$t/stack"
		done 2> /dev/null
	}
	say "tablet: $(date '+%F %T'), $(uname -r), $(uptime)"
	echo "oops $(cat /sys/kernel/oops_count), taint $(cat /proc/sys/kernel/tainted)"
	free -m; cat /proc/swaps
	grep . /proc/pressure/*
	say "KWin and the shell"
	for p in $(pgrep -x kwin_wayland) $(pgrep -x plasmashell) $(pgrep -x plasma-keyboard) $(pgrep droidloom); do threads "$p"; done
	say "everything that is stuck in the kernel"
	for t in /proc/[0-9]*/task/*; do
		grep -q '^State:.D' "$t/status" 2> /dev/null || continue
		echo "- $(cat "$t/comm"), waits in $(cat "$t/wchan")"; cat "$t/stack"
	done 2> /dev/null
	say "kernel messages"
	dmesg | grep -E -A 30 'blocked for more|soft lockup|hung|stall' | tail -n 120
	echo "-- the last 80"; dmesg | tail -n 80
	say "the last 200 log lines, all programs"
	timeout -k 2 20 journalctl -b --no-pager -o short-precise -n 400 | grep -vE 'sshd|sudo|NetworkManager|wpa_supplicant|tailscaled|audit' | cut -d' ' -f1-3,5- | tail -n 200
	say "TOUCH THE SCREEN NOW, for ten seconds"
	for i in 1 2; do
		echo "-- round $i, $(date +%T). The counts must grow from 1 to 2"
		grep -iE 'fts|touch|msm|dpu|gpu|dsi' /proc/interrupts
		cat /proc/pressure/memory
		for f in /sys/kernel/debug/dri/[0-9]/debug/core_irq /sys/kernel/debug/dri/[0-9]/encoder*/status; do look "$f"; done
		sleep 5
	done
	say "display state, twice"
	for i in 1 2; do
		for f in /sys/kernel/debug/dri/[0-9]/state; do look "$f"; done
		sleep 3
	done
	rm -rf "$D"
	printf '\nREPORT-DONE\n'
}

if [ "${1:-}" = on-tablet ]; then on_tablet "$@"; exit; fi
if [ "${1:-}" = on-tablet-now ]; then now_on_tablet; exit; fi
T=${1:-}; [[ $T == *@* ]] && [[ ${2:-now} == now ]] || { sed -n '2,12s/^# \?//p' "$0"; exit 1; }
HOST=${T#*@}; OUT=$HOME/freeze-report.txt; WHAT=on-tablet
[ -z "${2:-}" ] || { OUT=$HOME/freeze-now.txt; WHAT=on-tablet-now; }
alive() { [ "$(timeout 8 bash -c 'exec 3<> "/dev/tcp/$1/22" && head -c 4 <&3' _ "$HOST" 2> /dev/null)" = SSH- ]; }
if ! alive && [ $WHAT = on-tablet-now ]; then
	printf 'STOPPED: the tablet does not answer, so more than the picture stands still.\nRestart it: hold Power and Volume Down together until the screen goes black, then let go.\nThen run this again without the word now.\n'; exit 1
fi
if ! alive; then
	printf 'The tablet does not answer. Restart it now and leave this running:\nhold Power and Volume Down together until the screen goes black, then let go.\nWaiting up to 10 minutes...\n'
	for _ in $(seq 60); do sleep 5; alive && break; done
	alive || { printf '\nSTOPPED: the tablet still does not answer. Is it on the desktop, with Wi-Fi?\n'; exit 1; }
	echo "it answers"; sleep 20 # let the desktop and the sound come up
fi
echo "Type your TABLET password, maybe twice."
ssh -t -o ConnectTimeout=20 -o ServerAliveInterval=10 "$T" "echo $(gzip -9c "$0" | base64 -w0) | base64 -d | gzip -d > freeze-report.sh && bash freeze-report.sh $WHAT" 2>&1 | tee "$OUT"
sed -i 's/\r$//' "$OUT"
grep -q '^REPORT-DONE' "$OUT" || printf '\nSTOPPED: the report is not complete. Send what is above.\n'
