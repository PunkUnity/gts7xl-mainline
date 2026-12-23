#!/bin/bash
# Hestia (game streaming, github.com/Open-Pantheon/hestia) on the tablet: download the
# newest nightly for ARM and add it to the app menu. Run it as your normal user, no root
# needed. Run it again to update. Settings and paired PCs are kept.
set -uo pipefail
URL=https://github.com/Open-Pantheon/hestia/releases/download/nightly/hestia-rs-linux-aarch64.tar.gz
TO=$HOME/.local/opt/hestia-rs
APPS=${XDG_DATA_HOME:-$HOME/.local/share}/applications
say() { printf '\n>>> %s\n' "$*"; }
stop() { printf '\nSTOPPED: %s\n' "$*"; exit 1; }
[ "$(id -u)" != 0 ] || stop "run this as your normal user, not as root"
[ "$(uname -m)" = aarch64 ] || stop "this is not the tablet"

say "1/3 Download Hestia"
mkdir -p "$HOME/.local/opt" "$APPS" || exit 1
T=$(mktemp -d "$HOME/.local/opt/hestia.XXXXXX") || exit 1
trap 'rm -rf "$T"' EXIT
curl -fL --retry 3 --connect-timeout 20 -sS -o "$T/h.tar.gz" "$URL" || stop "the download failed. Is the Wi-Fi on?"
tar -xzf "$T/h.tar.gz" -C "$T" && [ -x "$T/hestia-rs/hestia-app" ] || stop "the download is damaged, run this again"
echo "ok: $(du -h "$T/h.tar.gz" | cut -f1)"

say "2/3 Does it fit this system"
M=$(ldd "$T/hestia-rs/hestia-app" "$T/hestia-rs"/lib/*.so* 2> /dev/null | awk '/not found/ {print $1}' | sort -u | xargs)
P=$(for p in gst-plugins-base gst-plugins-good gst-plugins-bad-libs; do pacman -Q "$p" > /dev/null 2>&1 || echo "$p"; done | xargs)
[ -z "$M$P" ] || stop "something is missing. Send this line: libraries [$M] packages [$P]"
echo "ok: all libraries are there"
D=$(gst-inspect-1.0 2> /dev/null | grep -oE 'v4l2[a-z0-9]*h26[45]dec' | sort -u | xargs)
echo "video chip decoders: ${D:-none found}"

say "3/3 Install"
pkill -x hestia-app 2> /dev/null && sleep 1
rm -rf "$TO.old"
[ ! -e "$TO" ] || mv "$TO" "$TO.old" || stop "cannot replace $TO"
mv "$T/hestia-rs" "$TO" || stop "cannot write $TO"
rm -rf "$TO.old"
cat > "$APPS/hestia-rs.desktop" << EOF || stop "cannot write to $APPS"
[Desktop Entry]
Type=Application
Name=Hestia RS
Comment=Stream games from your PC
Exec="$TO/hestia-app"
Icon=applications-games
Categories=Game;
Terminal=false
EOF
echo "ok: $TO"
printf '\nHESTIA-DONE. Open Hestia RS from the app menu on the tablet.\n'
