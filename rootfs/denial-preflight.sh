#!/bin/sh
# Run as the desktop user after booting the tablet's Arch Linux ARM system.
set -eu

compatible=/sys/firmware/devicetree/base/compatible
if [ "$(uname -m)" != aarch64 ] || [ ! -r "$compatible" ] ||
    ! tr '\000' '\n' < "$compatible" | grep -Fxq 'samsung,gts7xlwifi'; then
    printf '%s\n' 'Run this on the SM-T970 after booting its native Linux system.' >&2
    exit 1
fi

printf 'SM-T970 | Linux %s\n' "$(uname -r)"
printf 'Desktop session: %s (%s)\n' "${XDG_CURRENT_DESKTOP:-unknown}" "${XDG_SESSION_TYPE:-unknown}"

show_device() {
    if [ -c "$1" ]; then
        printf 'FOUND %s\n' "$1"
    else
        printf 'CHECK %s is missing\n' "$1"
    fi
}

show_device /dev/dri/panel
[ ! -L /dev/dri/panel ] || printf 'Panel card: %s\n' "$(readlink /dev/dri/panel)"
for connector in /sys/class/drm/card*-*/status; do
    [ -r "$connector" ] || continue
    name=${connector%/status}
    printf '%s: %s\n' "${name##*/}" "$(cat "$connector")"
done

set -- /dev/dri/renderD*
if [ -c "$1" ]; then
    for render in "$@"; do
        printf 'FOUND %s\n' "$render"
    done
else
    printf '%s\n' 'CHECK no GPU render node found'
fi

found_battery=no
for supply in /sys/class/power_supply/*; do
    [ -r "$supply/type" ] || continue
    [ "$(cat "$supply/type")" = Battery ] || continue
    found_battery=yes
    for value in status capacity; do
        [ -r "$supply/$value" ] || continue
        printf 'Battery %s: %s\n' "$value" "$(cat "$supply/$value")"
    done
done
[ "$found_battery" = yes ] || printf '%s\n' 'CHECK no battery supply found'

if command -v pacman >/dev/null 2>&1; then
    for package in linux-gts7xl mesa vulkan-freedreno denial denial-flutter-engine; do
        pacman -Q "$package" 2>/dev/null || printf '%s\n' "$package is absent"
    done
fi
if command -v systemctl >/dev/null 2>&1; then
    for unit in display-manager.service NetworkManager.service; do
        printf '%s: ' "$unit"
        systemctl is-active "$unit" || :
    done
fi

printf '%s\n' 'Device inventory complete. Confirm the panel, GPU, input, network and charging in the desktop.'
