#!/bin/bash
# Keeps the tablet running when memory runs out, whatever app, game or desktop is on.
# Runs on the tablet, or on a PC or phone that reaches it with ssh under the name "tablet" (or T=user@address).
# "undo" at the end takes everything out again.
S=$0; T=${T:-tablet}; R=$'\e[1;31m' G=$'\e[1;32m' Y=$'\e[1;33m' B=$'\e[1;36m' N=$'\e[0m'
stop() { printf '\n%sNOT-DONE: %s%s\n' "$R" "$*" "$N"; exit 1; }
say() { printf '\n%s>>> %s%s\n' "$B" "$*" "$N"; }
ok() { printf '%s    OK  %s%s\n' "$G" "$*" "$N"; }
note() { printf '%s    %s%s\n' "$Y" "$*" "$N"; }
[ "$(tail -n 1 "$S")" = "#END-OF-FILE" ] || stop "the download is not complete. Download the file again"
case ${1:-} in ''|undo|root|root-undo) ;; *) stop "unknown word: $1";; esac

if [ ! -e /etc/arch-release ]; then
	say "Copy the fix to the tablet"
	ssh -o ConnectTimeout=20 "$T" 'cat > ~/.memory-fix.sh' < "$S" || stop "the tablet does not answer. Is it on, and does 'ssh $T' work?"
	ok "copied"
	ssh -t -o ConnectTimeout=20 "$T" "bash ~/.memory-fix.sh ${1:-}"; exit
fi
case $(uname -r) in *gts7xl*) ;; *) stop "this is not the tablet, or it does not run our kernel";; esac

# Makes the new swap size count now. It is only safe while hardly anything is in the swap
resize_swap() {
	local used avail want have i
	want=$(awk '/^MemTotal/{print int($2/1024)}' /proc/meminfo)
	have=$(($(cat /sys/block/zram0/disksize 2> /dev/null || echo 0) / 1048576))
	[ "$have" -lt $((want * 9 / 10)) ] || return 0
	used=$(awk '/^SwapTotal/{t=$2}/^SwapFree/{f=$2}END{print int((t-f)/1024)}' /proc/meminfo)
	avail=$(awk '/^MemAvailable/{print int($2/1024)}' /proc/meminfo)
	[ $((used * 2)) -lt "$avail" ] || return 1
	systemctl daemon-reload
	systemctl stop systemd-zram-setup@zram0.service 2> /dev/null; swapoff /dev/zram0 2> /dev/null
	for i in 1 2 3 4 5; do
		udevadm settle
		[ "$(cat /sys/block/zram0/initstate 2> /dev/null || echo 0)" = 1 ] || break
		{ echo 1 > /sys/block/zram0/reset; } 2> /dev/null && break
		sleep 1
	done
	systemctl reset-failed systemd-zram-setup@zram0.service dev-zram0.swap 2> /dev/null
	systemctl start systemd-zram-setup@zram0.service && systemctl start dev-zram0.swap && udevadm settle
	have=$(($(cat /sys/block/zram0/disksize 2> /dev/null || echo 0) / 1048576))
	grep -q '^/dev/zram0' /proc/swaps && [ "$have" -ge $((want * 9 / 10)) ]
}

if [ "${1:-}" = root ]; then
	trap '' HUP PIPE # finish, even if the connection drops halfway
	say "1/4 Install the package"
	pacman -U --noconfirm --needed "$2" || stop "pacman did not install it. Read the lines above"
	ok "$(pacman -Q gts7xl-memory)"
	say "2/4 More room: compressed swap as large as the memory"
	sysctl -q -p /usr/lib/sysctl.d/71-gts7xl-memory.conf || note "the kernel did not take one setting. It is set at the next start"
	systemd-tmpfiles --create gts7xl-memory.conf || note "large pages are set at the next start"
	if resize_swap; then ok "swap: $(awk '/^SwapTotal/{print int($2/1024)}' /proc/meminfo) MB"
	else note "the swap is in use, so its new size counts after the next restart"; touch /run/memory-guard-restart; fi
	say "3/4 The guard that closes one app before everything stands still"
	systemctl daemon-reload; systemctl restart memory-guard.service; sleep 3
	systemctl is-active --quiet memory-guard.service || stop "the guard did not start: $(journalctl -b -u memory-guard -n 5 --no-pager -o cat)"
	systemctl is-enabled --quiet memory-guard.service || note "the guard does not start by itself"
	ok "$(journalctl -b -u memory-guard -n 1 --no-pager -o cat)"
	exit 0
fi
if [ "${1:-}" = root-undo ]; then
	pacman -R --noconfirm gts7xl-memory || stop "pacman did not remove it"
	printf '\n%sUNDO-DONE. Restart the tablet, then everything is as before%s\n' "$G" "$N"; exit 0
fi

[ "$EUID" != 0 ] || stop "run this without sudo"
if [ "${1:-}" = undo ]; then
	say "Take the fix out again. It asks for the tablet's password"
	exec sudo bash "$S" root-undo
fi
D=$(mktemp -d) || exit 1
sed -e '1,/^#PACKAGE$/d' -e '/^#END-OF-FILE$/d' "$S" | base64 -d > "$D/gts7xl-memory.pkg.tar.zst" || stop "the package inside is damaged"
printf '%sIt asks for the tablet'\''s password. Nothing shows while you type it.%s\n' "$Y" "$N"
sudo -v || stop "no password, nothing was changed"
sudo bash "$S" root "$D/gts7xl-memory.pkg.tar.zst" || exit 1

say "4/4 Start DroidLoom once and check its helper. This takes up to 4 minutes"
if ! command -v droidloomctl > /dev/null; then note "DroidLoom is not installed, nothing to check"
elif [ ! -S "/run/user/$UID/bus" ] || ! pgrep -x deniald > /dev/null; then note "Denial is not on the screen now. DroidLoom uses the helper at its next start"
else
	export XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/run/user/$UID}
	word=start; [ "$(systemctl --user is-active droidloom.service)" != active ] || word=restart
	helper() { # our helper runs and does not start over and over
		local a b; a=$(ours); [ -n "$a" ] || return 1
		sleep 8; b=$(ours); [ "$a" = "$b" ]
	}
	ours() { # not the one of Waydroid
		local p; for p in $(pgrep -x lmkd); do grep -q droidloomd "/proc/$p/cgroup" 2> /dev/null && echo "$p"; done
	}
	background() { # Android apps that the kernel now knows as background
		local p n=0; for p in /proc/[0-9]*; do
			[ "$(cat "$p/oom_score_adj" 2> /dev/null || echo 0)" -ge 700 ] && grep -q droidloomd "$p/cgroup" 2> /dev/null && n=$((n + 1))
		done; echo $n
	}
	if timeout 240 droidloomctl $word 2>&1 | tail -n 4 | sed 's/^/    /'; [ "${PIPESTATUS[0]}" = 0 ] && helper; then
		ok "Android runs, and it can close its background apps now ($(background) at the moment)"
	elif [ "$(systemctl --user is-active droidloom.service)" = active ] || [ -n "$(ours)" ]; then
		note "DroidLoom does not get along with the helper. The original goes back in"
		sudo /usr/lib/memory-guard/droidloom off; timeout 240 droidloomctl restart 2>&1 | tail -n 3
		note "HELPER-FAILED. The rest of the fix stays, and the guard protects DroidLoom too"
	else note "DroidLoom did not start from here. Start it on its screen. The rest of the fix is in"; fi
fi
[ ! -e /run/memory-guard-restart ] || note "Restart the tablet once, so the larger swap counts"
printf '\n%sMEMORY-FIX-DONE%s\n' "$G" "$N"
exit 0
#PACKAGE
