#!/bin/bash
# SPDX-License-Identifier: MIT
# Why does a Hestia stream stutter? Run on the tablet WHILE it streams:
#   bash stream-report.sh
# Reads only, changes nothing. Measures for about 20 seconds, then asks you
# to leave the stream, because Hestia saves its numbers at the end.
# Shows the Wi-Fi link, clocks and temperatures, Hestia's threads, its
# settings, and the newest stream report and log.
set -u
D=${HESTIA_DATA:-$HOME/.local/share/hestia-rs}
S=${GTS7XL_SYSFS_ROOT:-}/sys
say() { printf '\n>>> %s\n' "$*"; }
rd() { cat "$1" 2>/dev/null || echo '?'; }
num() { local v; v=$(rd "$1" | tr -cd 0-9); echo $((${v:-0} / $2)); }
# Keys, PINs and tokens never leave the tablet, whatever a log line holds.
hide() { sed -E 's/((rikey|key|pin|passphrase|password|token|secret|salt|cert|uniqueid|uuid)[a-z_]*"?[=: ]+"?)[^ ",&]+/\1(hidden)/Ig; s/[0-9A-Fa-f]{32,}/(hidden)/g'; }

say "1/5 Wi-Fi"
W=$(cd "$S/class/net" 2>/dev/null && for i in *; do [ -d "$i/wireless" ] && echo "$i"; done | head -n 1)
if command -v iw >/dev/null && [ -n "$W" ]; then
    iw dev "$W" link | grep -E 'freq|signal|bitrate'
    iw dev "$W" get power_save
elif command -v nmcli >/dev/null; then
    nmcli -f IN-USE,FREQ,RATE,SIGNAL,BARS dev wifi list --rescan no | grep -E '^\*|IN-USE'
fi
command -v bluetoothctl >/dev/null && echo "Bluetooth devices connected: $(timeout 5 bluetoothctl devices Connected 2>/dev/null | grep -c '^Device')"
P=$(pgrep -x hestia-app | head -n 1)
H=${1:-}
[ -n "$H" ] || H=$(grep -rhoE '192\.168\.[0-9]+\.[0-9]+' "$D"/reports/app-current.log 2>/dev/null | sort | uniq -c | sort -rn | awk 'NR==1{print $2}')
if [ -n "$H" ]; then
    echo "ping to the PC ($H), 40 times:"
    ping -n -c 40 -i 0.2 -W 1 "$H" | tail -n 2
fi

say "2/5 Speed and temperature"
for i in 1 2 3; do
    printf 'CPU MHz:'
    for p in "$S"/devices/system/cpu/cpufreq/policy*; do
        [ -e "$p" ] || continue
        printf ' %s/%s(%s)' "$(num "$p/scaling_cur_freq" 1000)" \
            "$(num "$p/scaling_max_freq" 1000)" "$(rd "$p/scaling_governor")"
    done
    for g in "$S"/class/devfreq/*gpu*; do
        [ -e "$g" ] && printf ' | GPU MHz: %s/%s' "$(num "$g/cur_freq" 1000000)" "$(num "$g/max_freq" 1000000)"
    done
    echo
    [ "$i" = 3 ] || sleep 1
done
for z in "$S"/class/thermal/thermal_zone*; do
    t=$(rd "$z/temp"); case $t in ''|*[!0-9]*) continue ;; esac
    printf '%s %s\n' "$((t / 1000))" "$(rd "$z/type")"
done | sort -rn | head -n 5 | sed 's/^/degrees C: /'
command -v powerprofilesctl >/dev/null && echo "power profile: $(timeout 5 powerprofilesctl get 2>/dev/null)"
free -m | sed -n 1,3p

# The video chip's clock and its memory reservation; only root may read them.
if [ -n "$P" ] && [ -t 0 ]; then
    echo "The video chip's speed needs your tablet password (it only reads):"
    C=/sys/kernel/debug/clk/clk_summary
    if sudo test -r "$C"; then
        for _ in $(seq 20); do
            sudo cat "$C" | awk '$1 == "video_cc_mvs0_clk" {printf "%d ", $5 / 1000000}'
            sleep 0.2
        done
        echo "MHz, video chip, 20 readings"
        sudo grep aa00000 /sys/kernel/debug/interconnect/interconnect_summary | sort | uniq -c | head -n 12
    else
        echo "not readable"
    fi
fi

say "3/5 Hestia's threads"
if [ -n "$P" ]; then
    top -H -b -d 3 -n 2 -p "$P" | awk '/^top/{n++} n==2' | sed -n '3p;7,19p'
else
    echo "Hestia isn't running."
fi

say "4/5 Settings"
grep -hE '"?(preset|codec|width|height|fps|bitrate[a-z_]*|hdr[a-z_0-9]*|hardware_decoding|gpu_video|[a-z_]*pacing|vsync|vulkan[a-z_]*|resolution|refresh[a-z_]*)"? *[:=]' \
    "$D"/*.json "$D"/*.toml 2>/dev/null | hide | cut -c1-160 | head -n 40

say "5/5 Stream report and log"
newest() { find "$D/reports" -maxdepth 1 -name 'stream-*.txt' 2>/dev/null | sort | tail -n 1; }
R=$(newest)
# Hestia writes the second-by-second numbers when the stream ends.
if [ -n "$P" ]; then
    echo "NOW LEAVE THE STREAM ON THE TABLET (Disconnect). Waiting up to 3 minutes..."
    for _ in $(seq "${WAIT:-180}"); do
        N=$(newest)
        [ "$N" = "$R" ] || { R=$N; sleep 1; break; }
        sleep 1
    done
fi
if [ -n "$R" ]; then
    echo "newest finished stream: ${R##*/}"
    sed '/^== Log/,$d' "$R" | hide | cut -c1-230 | awk '/^== Statistics/{s=1} !s{print; next} {row[++n]=$0} END{for(i=1;i<=n;i++) if(i<=12||i>n-35) print row[i]; else if(i==13) print "  ..."}'
else
    echo "No finished stream yet."
fi
echo; echo "log of this run:"
grep -vE 'DEBUG|TRACE' "$D/reports/app-current.log" 2>/dev/null | hide | cut -c1-230 | tail -n 45

echo; echo "STREAM-REPORT-DONE"
