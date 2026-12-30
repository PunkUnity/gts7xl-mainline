#!/bin/bash
# Speakers for whoever logs in, also after PulseAudio was restarted, on a tablet that is
# already installed. New installs get the same files from rootfs/overlay.
#
#   sound-fix.sh user@tablet     on the PC. The first run installs it, then restart the
#                                tablet and log in. The next run plays a test sound.
#                                A newer version is put in place without a restart
#   sudo bash sound-fix/sound-fix.sh undo     on the tablet: the old files back
set -uo pipefail
export LC_ALL=C
SELF=$(realpath "$0"); D=$(dirname "$SELF")
ok() { echo "ok: $*"; }
stop() { printf '\nSTOPPED: %s\n' "$*"; exit 1; }
# file in rootfs/overlay = its place on the tablet
FILES="usr/local/sbin/audio-up usr/local/bin/gts7xl-sound usr/lib/systemd/user/gts7xl-sound.service"
SAVED=before-sound-fix

as() { # run in the session of the user who called
	timeout 25 runuser -u "$U" -- env XDG_RUNTIME_DIR="/run/user/$(id -u "$U")" \
		DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$(id -u "$U")/bus" "$@"
}

install_it() {
	local f m new=1
	[ ! -e /usr/lib/systemd/user/gts7xl-sound.service ] || new=
	for f in $FILES; do
		m=755; [[ $f != *.service ]] || m=644
		if [ -n "$new" ] && [ -e "/$f" ] && [ ! -e "/$f.$SAVED" ]; then cp -a "/$f" "/$f.$SAVED" || stop "cannot save /$f"; fi
		install -D -m "$m" "$D/${f##*/}" "/$f" || stop "cannot write /$f"
	done
	systemctl --global enable gts7xl-sound 2> /dev/null || stop "could not switch gts7xl-sound on"
	ok "the desktop gets the speakers at login"
	if [ -z "$new" ]; then update; return; fi
	# One output made of all outputs: with no speakers there it was an empty one
	as dconf reset -f /org/freedesktop/pulseaudio/module-groups/combine/ && ok "simultaneous output is off"
	echo; echo "The crash of the sound system, for the report:"
	timeout 40 coredumpctl info --no-pager pulseaudio 2> /dev/null | grep -E '^ +(Timestamp|Signal|#[0-9]+)' | sed 's/^ *//' | cut -c1-120 | head -n 24
	sync; printf '\nINSTALLED. Now restart the tablet, log in, and run the same command once more.\n'
}

vol() { as pactl get-sink-volume limited 2> /dev/null | grep -o '[0-9]*%' | head -n1; }
again() { # restart PulseAudio, as after a crash, and wait for the speakers
	as systemctl --user restart pulseaudio.service || stop "PulseAudio does not restart"
	local i; for i in $(seq 1 25); do
		sleep 1; as pactl list short sinks 2> /dev/null | cut -f2 | grep -qx limited && { sleep 2; ok "the speakers were back after about $i s"; return; }
	done
	as systemctl --user status gts7xl-sound --no-pager -n 15 2>&1 | cut -c1-160 | tail -n 22
	stop "the speakers did not come back"
}
voice() {
	echo "Listen now: a voice says front left and front right"
	as speaker-test -D pulse -c 2 -t wav -l 1 > /dev/null 2>&1 || stop "the test sound did not play"
}

update() { # also the test that the speakers survive a restart of PulseAudio
	local was; was=$(vol)
	as systemctl --user daemon-reload; again; voice
	as pactl set-sink-volume limited 40%; sleep 2; again
	if [ "$(vol)" = 40% ]; then ok "the volume stays as it was"; else echo "NOT OK: the volume was 40%, now $(vol)"; fi
	voice; [ -z "$was" ] || as pactl set-sink-volume limited "$was"
	dmesg | grep -E 'cs35l41.*(ailed|rror)|DSP1 event failed' | tail -n 6
	printf '\nUPDATE-DONE. Did you hear the voice two times?\n'
}

look() {
	local s
	s=$(as pactl list short sinks 2>&1 | cut -f2 | xargs)
	echo "outputs: ${s:-none}, in use: $(as pactl get-default-sink 2>&1)"
	if [[ " $s " != *" speakers "* ]]; then
		as systemctl --user status gts7xl-sound --no-pager -n 15 2>&1 | cut -c1-160 | tail -n 22
		tail -n 5 /var/log/audio-up.log
		stop "the desktop has no speakers. Did you restart the tablet and log in? If so, send this output"
	fi
	ok "the desktop has the speakers"
	voice
	dmesg | grep -E 'cs35l41.*(ailed|rror)|DSP1 event failed' | tail -n 4
	printf '\nSOUND-DONE. Did you hear the voice?\n'
}

undo() {
	local f
	systemctl --global disable gts7xl-sound 2> /dev/null
	for f in $FILES; do rm -f "/$f"; [ ! -e "/$f.$SAVED" ] || mv "/$f.$SAVED" "/$f"; done
	printf '\nUNDO-DONE. Restart the tablet.\n'
}

case ${1:-} in
on-tablet | undo)
	[ "$EUID" = 0 ] || stop "run this with sudo"
	U=${SUDO_USER:-user}
	tr '\0' '\n' < /proc/device-tree/compatible 2> /dev/null | grep -Fxq samsung,gts7xlwifi || stop "this is not a Galaxy Tab S7+ Wi-Fi"
	[ "$1" != undo ] || { undo; exit; }
	same=1; for f in $FILES; do cmp -s "$D/${f##*/}" "/$f" || same=; done
	if [ -n "$same" ]; then look; else install_it; fi ;;
*@*)
	W=$(mktemp -d) || exit 1; trap 'rm -rf "$W"' EXIT
	cp "$SELF" "$W/" || exit 1
	for f in $FILES; do cp "$D/../rootfs/overlay/$f" "$W/" || exit 1; done
	echo "Type your TABLET password, maybe twice."
	# one connection: the files travel in the command, so the terminal stays free for sudo
	ssh -t -o ConnectTimeout=20 -o ServerAliveInterval=10 "$1" \
		"rm -rf sound-fix && mkdir sound-fix && echo $(tar -C "$W" -czf - . | base64 -w0) | base64 -d | tar -C sound-fix -xzf - && sudo bash sound-fix/sound-fix.sh on-tablet"
	r=$?; [ $r != 255 ] || stop "cannot reach $1. Is the tablet on and connected?"
	exit $r ;;
*) sed -n '2,8s/^# \?//p' "$SELF"; exit 1 ;;
esac
