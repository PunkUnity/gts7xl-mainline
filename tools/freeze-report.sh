#!/bin/bash
# After a freeze: collect what the tablet knows about it, and the state of the sound.
# Changes nothing on the tablet.
#
#   freeze-report.sh user@tablet     on the PC. Waits until the tablet answers
#
# The report is also saved as ~/freeze-report.txt on the PC.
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
	for b in -1 0; do
		[ $b = 0 ] && n=15 || n=30
		say "kernel, $([ $b = 0 ] && echo 'this start' || echo 'the start before'): what looks wrong"
		t 20 journalctl -k -b $b --no-pager -o short-monotonic | grep -iE "$W" | grep -vE "$N" | tail -n "$n" | cut -c1-190
	done
	say "the last lines before the restart"
	t 20 journalctl -b -1 --no-pager -o short -n 400 | grep -E ' (kernel|pulseaudio|kwin_wayland|plasmashell|systemd|retroarch|gts7xl[^ ]*|tuned|sddm[^ ]*)(\[[0-9]+\])?: ' | tail -n 15 | cut -d' ' -f1-3,5- | cut -c1-190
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
	say "download"
	du -sh "$H"/.local/opt/* 2> /dev/null
	t 25 curl -sSL --max-time 20 -o /dev/null -w 'GitHub: %{size_download} bytes in %{time_total} s, first after %{time_starttransfer} s\n' \
		https://github.com/Open-Pantheon/hestia/releases/download/nightly/hestia-rs-linux-aarch64.tar.gz
	printf '\nREPORT-DONE\n'
}

if [ "${1:-}" = on-tablet ]; then on_tablet "$@"; exit; fi
T=${1:-}; [[ $T == *@* ]] || { sed -n '2,8s/^# \?//p' "$0"; exit 1; }
HOST=${T#*@}; OUT=$HOME/freeze-report.txt
alive() { [ "$(timeout 8 bash -c 'exec 3<> "/dev/tcp/$1/22" && head -c 4 <&3' _ "$HOST" 2> /dev/null)" = SSH- ]; }
if ! alive; then
	printf 'The tablet does not answer. Restart it now and leave this running:\nhold Power and Volume Down together until the screen goes black, then let go.\nWaiting up to 10 minutes...\n'
	for _ in $(seq 60); do sleep 5; alive && break; done
	alive || { printf '\nSTOPPED: the tablet still does not answer. Is it on the desktop, with Wi-Fi?\n'; exit 1; }
	echo "it answers"; sleep 20 # let the desktop and the sound come up
fi
echo "Type your TABLET password, maybe twice."
ssh -t -o ConnectTimeout=20 -o ServerAliveInterval=10 "$T" "echo $(gzip -9c "$0" | base64 -w0) | base64 -d | gzip -d > freeze-report.sh && bash freeze-report.sh on-tablet" 2>&1 | tee "$OUT"
sed -i 's/\r$//' "$OUT"
grep -q '^REPORT-DONE' "$OUT" || printf '\nSTOPPED: the report is not complete. Send what is above.\n'
