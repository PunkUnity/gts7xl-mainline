#!/bin/bash
# Sound of Android apps (Droidloom) on the tablet's speakers.
#
# Droidloom plays into PipeWire. The speakers belong to PulseAudio, and only its output
# "limited" protects them. This joins the two with parts both already have: PipeWire writes
# into a pipe, PulseAudio reads it and plays it on "limited". PipeWire never opens the card.
#
#   bash droidloom-sound.sh        on the tablet, as the normal user: put it in place
#   bash droidloom-sound.sh off    take it out again
set -uo pipefail
export LC_ALL=C
C=${XDG_CONFIG_HOME:-$HOME/.config}
CONF=$C/droidloom/android-sound.conf
UNIT=$C/systemd/user/droidloom-sound.service
BIN=$HOME/.local/lib/droidloom-sound
WP=$C/wireplumber/wireplumber.conf.d/50-droidloom-no-sound-card.conf
stop() { echo "STOPPED: $*"; exit 1; }
pa() { timeout 10 pactl "$@"; }

ours() { pa list short modules | grep "source_name=android_pipe\|source=android_pipe" | cut -f1 | sort -rn; }
unload() { local m; for m in $(ours); do pa unload-module "$m"; done; }

run() { # what the service does
	local fifo=$XDG_RUNTIME_DIR/droidloom-sound.fifo
	for _ in $(seq 1 90); do pa list short sinks 2> /dev/null | cut -f2 | grep -qx limited && break; sleep 1; done
	pa list short sinks | cut -f2 | grep -qx limited || stop "PulseAudio has no output called limited"
	unload; rm -f "$fifo"
	pa load-module module-pipe-source source_name=android_pipe file="$fifo" format=s16le rate=48000 channels=2 source_properties=device.description=Android > /dev/null || stop "no pipe"
	pa load-module module-loopback source=android_pipe sink=limited latency_msec=60 source_dont_move=true > /dev/null || stop "no way to the speakers"
	pipewire -c "$CONF" & local p=$!
	# Ends with PulseAudio, then the service starts again and joins the new one
	pactl subscribe > /dev/null & local s=$!
	trap 'kill $p $s 2> /dev/null; exit 0' TERM INT
	wait -n "$p" "$s"; kill "$p" "$s" 2> /dev/null; exit 1
}

on() {
	[ "$(id -u)" -ge 1000 ] || stop "run this as the normal user, without sudo"
	[ -x /usr/bin/pipewire ] || stop "PipeWire is not installed"
	ls /usr/lib/pipewire-0.3/libpipewire-module-pipe-tunnel.so > /dev/null || stop "PipeWire has no pipe module"
	mkdir -p "${CONF%/*}" "${UNIT%/*}" "${BIN%/*}" "${WP%/*}"
	install -m 755 "$(realpath "$0")" "$BIN" || stop "cannot write $BIN"
	cat > "$WP" <<-'E'
		# The sound card and Bluetooth sound belong to PulseAudio
		wireplumber.profiles = { main = { hardware.audio = disabled, hardware.bluetooth = disabled } }
	E
	cat > "$CONF" <<-'E'
		context.spa-libs = {
		    audio.convert.* = audioconvert/libspa-audioconvert
		    support.* = support/libspa-support
		}
		context.modules = [
		    { name = libpipewire-module-rt flags = [ ifexists nofail ] }
		    { name = libpipewire-module-protocol-native }
		    { name = libpipewire-module-client-node }
		    { name = libpipewire-module-adapter }
		    { name = libpipewire-module-pipe-tunnel
		      args = {
		        tunnel.mode = sink
		        pipe.filename = ${XDG_RUNTIME_DIR}/droidloom-sound.fifo
		        audio.format = S16LE
		        audio.rate = 48000
		        audio.channels = 2
		        audio.position = [ FL FR ]
		        stream.props = { node.name = android_speakers node.description = "Tablet speakers" media.class = Audio/Sink
		                       # Droidloom asks for steps of 256, which stutter on another Snapdragon (its issue 186)
		                       node.force-quantum = 512 }
		      }
		    }
		]
	E
	sed -i "s,\${XDG_RUNTIME_DIR},$XDG_RUNTIME_DIR," "$CONF"
	cat > "$UNIT" <<-'E'
		[Unit]
		Description=Sound of Android apps on the tablet's speakers
		PartOf=droidloom.service
		Wants=pipewire.service
		After=pipewire.service pulseaudio.service gts7xl-sound.service
		StartLimitIntervalSec=0

		[Service]
		ExecStart=%h/.local/lib/droidloom-sound run
		ExecStopPost=-%h/.local/lib/droidloom-sound unload
		Restart=always
		RestartSec=2
		Slice=session.slice

		[Install]
		WantedBy=droidloom.service
	E
	systemctl --user daemon-reload && systemctl --user enable --quiet droidloom-sound.service || stop "could not switch it on"
	systemctl --user try-restart wireplumber.service
	systemctl --user is-active --quiet droidloom.service && systemctl --user restart droidloom-sound.service
	echo "SOUND-ON. Android apps now play on the tablet's speakers"
}

off() {
	systemctl --user disable --now --quiet droidloom-sound.service
	rm -f "$UNIT" "$CONF" "$BIN" "$WP"; systemctl --user daemon-reload
	systemctl --user try-restart wireplumber.service
	echo "SOUND-OFF. The tablet's sound is as it was before"
}

case ${1:-on} in on) on ;; off) off ;; run) run ;; unload) unload ;; *) echo "on or off"; exit 1 ;; esac
