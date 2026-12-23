#!/bin/bash
# What the tablet knows about a screen or a hub at its USB-C port.
#
#   bash screen-report.sh      on the tablet, with the screen or hub plugged in
#
# Changes no setting. If something is plugged in and the USB-C chip answers, it
# is asked for the last replies of the screen or hub, which is up to 8 short
# read commands. Serial numbers are left out.
# The report is also saved as screen-report.txt in your home folder.
# The last line is SCREEN-REPORT-DONE, or SCREEN-REPORT-FAILED and why.
if [ "$1" != --as-root ]; then
	S=
	if [ "$EUID" != 0 ]; then
		S=sudo
		sudo true || { echo "SCREEN-REPORT-FAILED: it needs your tablet password. Run it again and type the password."; exit 1; }
	fi
	$S bash "$0" --as-root | tee "$HOME/screen-report.txt"
	printf '\nSaved in %s\nSCREEN-REPORT-DONE\n' "$HOME/screen-report.txt"
	exit
fi
export LC_ALL=C
D=/sys/kernel/debug

say() { printf '\n== %s\n' "$*"; }
# one line: name and content of a small file, nothing if it is not there
val() { local v; v=$(timeout 5 cat "$2" 2>/dev/null | tr '\n' ' ') && [ -n "$v" ] && printf '%s: %s\n' "$1" "${v% }"; return 0; }
# MAC addresses and serial numbers do not belong into a report
clean() {
	sed -E -e '/serial ?(number|no\b|:|=)/Id' \
		-e 's/([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}/xx:xx:xx:xx:xx:xx/g'
}

# EDID as numbers -> text. Serial numbers (bytes 12-15 and the text
# descriptor 255) are zeroed first.
edid() {
	timeout 5 od -An -v -tu1 -w1 "$1" 2>/dev/null | awk '
	{ b[n++] = $1 + 0 }
	function text(o,  i, s) { for (i = o + 5; i < o + 18 && b[i] != 10; i++) s = s sprintf("%c", b[i]); return s }
	function timing(o,  w, h, hb, vb, c) {
		c = b[o] + 256 * b[o + 1]
		w = b[o + 2] + 256 * int(b[o + 4] / 16); hb = b[o + 3] + 256 * (b[o + 4] % 16)
		h = b[o + 5] + 256 * int(b[o + 7] / 16); vb = b[o + 6] + 256 * (b[o + 7] % 16)
		if (w && h) printf "  timing: %dx%d %.1f Hz, %.1f MHz\n", w, h, c * 10000 / ((w + hb) * (h + vb)), c / 100
	}
	function descriptors(o, e,  i) {
		for (; o + 18 <= e; o += 18) {
			if (b[o] || b[o + 1]) { timing(o); continue }
			if (b[o + 3] == 252) print "  name: " text(o)
			if (b[o + 3] == 253) printf "  range: %d-%d Hz, up to %d MHz\n", b[o + 5], b[o + 6], b[o + 9] * 10
			if (b[o + 3] == 255) for (i = o + 5; i < o + 18; i++) b[i] = 0
		}
	}
	function cta(s,  i, e, l, t, x, k, v) {
		e = s + b[s + 2]
		for (i = s + 4; i < e; i += l + 1) {
			l = b[i] % 32; t = int(b[i] / 32); x = b[i + 1]
			if (t == 2) { printf "  video codes:"; for (k = 1; k <= l; k++) { v = b[i + k]; if (v > 128 && v < 193) v -= 128; printf " %d", v }; print "" }
			if (t == 3 && b[i + 3] == 0 && b[i + 2] == 12 && b[i + 1] == 3) printf "  HDMI: up to %d MHz\n", (l >= 7 ? b[i + 7] * 5 : 165)
			if (t == 3 && b[i + 3] == 196 && b[i + 2] == 93 && b[i + 1] == 216) printf "  HDMI 2: up to %d MHz\n", b[i + 5] * 5
			if (t == 7 && x == 6) print "  HDR: yes"
			if (t == 7 && x == 14) print "  4:2:0 only modes: yes"
			if (t == 7 && x == 15) print "  4:2:0 also possible: yes"
		}
		if (b[s + 2] >= 4) descriptors(e, s + 127)
	}
	END {
		if (n < 128) { print "  no EDID"; exit }
		m = b[8] * 256 + b[9]
		printf "  maker: %c%c%c, product %02x%02x, year %d, EDID %d.%d, %d bytes\n", 64 + int(m / 1024) % 32, 64 + int(m / 32) % 32, 64 + m % 32, b[11], b[10], 1990 + b[17], b[18], b[19], n
		if (b[20] >= 128) printf "  input: digital, colour depth code %d, interface code %d\n", int(b[20] / 16) % 8, b[20] % 16
		for (i = 12; i < 16; i++) b[i] = 0
		descriptors(54, 126)
		for (s = 128; s + 128 <= n; s += 128) {
			if (b[s] == 2) cta(s)
			else printf "  block %d: type %d, may hold a serial number, not shown\n", s / 128, b[s]
		}
		print "  raw, without serial number and checksum:"
		for (s = 0; s + 128 <= n; s += 128) {
			if (s && b[s] != 2) continue
			for (i = s; i < s + 127; i++) printf "%s%02x%s", (i % 16 ? "" : "  "), b[i], (i % 16 == 15 || i == s + 126 ? "\n" : "")
		}
	}'
}

say "tablet"
echo "kernel $(uname -r), on for $(awk '{print int($1/60)}' /proc/uptime) minutes"
val oops /sys/kernel/oops_count
for p in msm/parameters/dp_max_link_rate max77705_usbc/parameters/clear_on_detach max77705_usbc/parameters/dp_prefer_pin_c; do
	val "${p##*/}" /sys/module/$p
done

say "USB-C port"
for p in /sys/class/typec/port[0-9]*; do
	[ -d "$p" ] || { echo "no USB-C port found"; break; }
	case ${p##*/} in
	*-partner*) for f in type usb_power_delivery_revision supports_usb_power_delivery accessory_mode; do val "partner $f" "$p/$f"; done ;;
	*-cable* | *.*) ;;
	*) for f in data_role power_role vconn_source orientation power_operation_mode; do val "$f" "$p/$f"; done
		[ -d "$p-partner" ] || echo "nothing plugged in" ;;
	esac
done
for p in /sys/class/power_supply/*; do
	case $(cat "$p/type" 2>/dev/null) in
	USB | Mains) echo "${p##*/}: online $(cat "$p/online" 2>/dev/null), $(($(cat "$p/voltage_now" 2>/dev/null || echo 0) / 1000)) mV, limit $(($(cat "$p/current_max" 2>/dev/null || echo 0) / 1000)) mA" ;;
	Battery) echo "${p##*/}: $(cat "$p/status" 2>/dev/null), $(cat "$p/capacity" 2>/dev/null) %" ;;
	esac
done

# the folder of the USB-C driver, empty if it did not start
P=$(find "$D" -maxdepth 2 -name pdos 2>/dev/null | head -n 1)
U=${P%/pdos}
[ -n "$U" ] || echo "the USB-C driver has no debug folder, did it start?"
if [ -n "$U" ]; then
	say "charger offers (* = in use)"
	timeout 10 cat "$U/pdos"
fi

say "screen"
S=; for c in /sys/class/drm/card*-DP-* /sys/class/drm/card*-HDMI-*; do
	[ -d "$c" ] || continue
	S=1; n=${c##*/}
	echo "$n: $(cat "$c/status"), $(cat "$c/enabled"), dpms $(cat "$c/dpms")"
	[ "$(cat "$c/status")" = connected ] || continue
	edid "$c/edid"
	echo "modes offered:"
	uniq -c "$c/modes" | awk '{ printf "%s%s", (NR % 4 == 1 ? "  " : ", "), $2 ($1 > 1 ? " x" $1 : ""); if (NR % 4 == 0) print ""; k = NR } END { if (k % 4) print "" }'
done
[ -n "$S" ] || echo "no DisplayPort output found"

say "link"
for f in "$D"/dri/*/DP-*/dp_debug; do
	[ -f "$f" ] || continue
	timeout 5 cat "$f" | awk -F'= *' '
	/dp_link:/ { t = 1 }
	/[^_]rate = / && !/refresh/ && !t { r = $2 }
	/num_lanes/ { if (t) tl = $2; else l = $2 }
	/active = / { a = $2 } /refresh/ { h = $2 } /pixel clock/ { p = $2 } /bpp/ { b = $2 }
	/lclk/ { k = $2 / 1000 }
	/v_level/ { v = $2 } /p_level/ { q = $2 }
	END {
		printf "screen and cable can: %d lanes at %.2f Gbit/s\n", l, r / 100000
		printf "trained:              %d lanes at %.2f Gbit/s, voltage level %d, pre-emphasis %d\n", tl, k / 100000, v, q
		printf "mode:                 %s, %d Hz, %d kHz, %d bpp\n", a, h, p, b
		if (tl && p) printf "needs %.2f of %.2f Gbit/s (half of it as 4:2:0)\n", p * b / 1000000, tl * k * 8 / 1000000
	}'
	break
done
for f in /sys/devices/platform/soc@0/*.display-subsystem/*.displayport-controller/power/runtime_status; do val "DP controller" "$f"; done
timeout 5 grep -hE '^[[:space:]]*(connector|crtc)\[|self_refresh|active=|enable=|^[[:space:]]*mode:|max bpc|crtc=' "$D"/dri/[0-9]*/state 2>/dev/null | head -n 30

say "USB devices"
for d in /sys/bus/usb/devices/[0-9]*; do
	[ -f "$d/idVendor" ] || continue
	echo "$(cat "$d/idVendor"):$(cat "$d/idProduct") $(cat "$d/speed") Mbit/s $(cat "$d/product" 2>/dev/null)"
done | sort | uniq -c

STEPS=
if [ -n "$U" ] && [ -f "$U/log" ]; then
	say "USB-C steps (newest last)"
	STEPS=$(timeout 10 cat "$U/log" | tail -n 90)
	printf '%s\n' "$STEPS"
fi

say "kernel messages"
W='max77705|typec|ps5169|sbu|DP: |[[]drm|msm_dp|msm-dp|dp_|displayport|qmp|aux|link train|edid|hdcp|dwc3|xhci|usb [0-9]|vbus|WARNING|Oops|Unable to handle'
timeout 15 journalctl -k -b --no-pager -o short-monotonic --no-hostname 2>/dev/null |
	awk -v w="${W,,}" 'tolower($0) ~ w || /(^|[^A-Za-z])BUG([^A-Za-z]|$)/' | clean | cut -c1-200 | tail -n 100 || true

if [ -n "$U" ] && [ -f "$U/vdm" ]; then
	say "answers of the screen or hub"
	# This asks the USB-C chip, so it comes last, and not at all if the chip
	# did not answer lately (-110 is a timeout). The identity is left out.
	if ! ls -d /sys/class/typec/port*-partner >/dev/null 2>&1; then
		echo "not asked, nothing is plugged in"
	elif printf '%s\n' "$STEPS" | tail -n 20 | grep -q ': -110,'; then
		echo "not asked, the USB-C chip did not answer the last commands"
	else
		timeout 30 cat "$U/vdm" 2>/dev/null | grep -v '^id:'
	fi
fi
