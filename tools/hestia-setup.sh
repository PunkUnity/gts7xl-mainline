#!/bin/bash
# Hestia (game streaming, github.com/Open-Pantheon/hestia) as a normal pacman package.
#
#   sudo bash hestia-setup.sh   once, on the tablet. Installs the package "hestia", adds the
#                               repo [hestia], a folder on this tablet, to /etc/pacman.conf and
#                               removes copies in the home folder. Settings and paired PCs stay
#
# After that Hestia comes with every "sudo pacman -Syu", like all other programs. Hestia has no
# pacman repo of its own, only a download per nightly build. So a timer (hestia-repo.timer,
# once a day) calls this script with "refresh": it makes a package of the newest nightly and
# puts it into that folder. It installs nothing. By hand: sudo systemctl start hestia-repo
set -uo pipefail
export LC_ALL=C; umask 022; shopt -s nullglob
RELEASE=1 # raise it when something in this script changes the package
URL=https://github.com/Open-Pantheon/hestia/releases/download/nightly
PICTURE=https://raw.githubusercontent.com/Open-Pantheon/hestia/main/apps/hestia-app/android/res/mipmap-xxxhdpi/ic_launcher.png
REPO=/var/lib/hestia-repo
ME=/usr/lib/hestia/hestia-repo
say() { printf '\n>>> %s\n' "$*"; }
ok() { printf 'ok: %s\n' "$*"; }
stop() { printf '\nSTOPPED: %s\n' "$*"; exit 1; }
get() { curl -fsSL --retry 3 --connect-timeout 20 --speed-limit 1000 --speed-time 60 "$@"; }

refresh() {
	local sum name date ver T R d f
	exec 9> /run/hestia-repo.lock; flock -w 600 9 || stop "another run does not end"
	T=$(mktemp -d /var/tmp/hestia-repo.XXXXXX) || exit 1
	# shellcheck disable=SC2064
	trap "rm -rf '$T'" EXIT
	get -o "$T/sums" "$URL/SHA256SUMS" || stop "no connection to github.com. Try again later"
	# The newest name for the ARM download, whatever it is called today
	read -r sum name < <(awk '$2 ~ /^\*?[A-Za-z0-9._-]*linux-aarch64\.tar\.gz$/ {sub(/^\*/, "", $2); print $1, $2; exit}' "$T/sums")
	[[ ${sum:-} =~ ^[0-9a-f]{64}$ ]] || stop "the newest nightly has no download for ARM"
	if [ "$sum $RELEASE" = "$(cat "$REPO/newest" 2> /dev/null)" ]; then ok "this is the newest Hestia already"; return; fi
	date=$(get -o "$T/h.tar.gz" -w '%header{last-modified}' "$URL/$name") || stop "the download broke off. Try again"
	echo "$sum  $T/h.tar.gz" | sha256sum -c --status || stop "the download is damaged, or a new nightly is just going online. Try again in a few minutes"
	# Nightlies have no number of their own. The date of the build is one that always goes up
	ver=$(date -u -d "$date" +%Y.%m.%d.%H%M) || stop "no date for this nightly"
	mkdir "$T/x" && tar --no-same-owner -xzf "$T/h.tar.gz" -C "$T/x" || stop "the download does not unpack"
	d=$(find "$T/x" -maxdepth 2 -type f -name hestia-app -printf '%h\n' -quit)
	[ -n "$d" ] && [ -f "$d/hestia" ] && [ -d "$d/lib" ] || stop "the download looks different than before. This script must be adapted"

	R=$T/root
	mkdir -p "$R"/usr/{bin,lib/hestia,lib/systemd/system/timers.target.wants,share/applications,share/icons/hicolor/192x192/apps,share/licenses/hestia}
	cp -r "$d/hestia-app" "$d/hestia" "$d/lib" "$R/usr/lib/hestia/" && install -m 755 "$SELF" "$R$ME" || exit 1
	chmod -R u=rwX,go=rX "$R/usr/lib/hestia"
	ln -s ../lib/hestia/hestia-app ../lib/hestia/hestia "$R/usr/bin/"
	[ ! -f "$d/LICENSE" ] || install -m 644 "$d/LICENSE" "$R/usr/share/licenses/hestia/"
	for f in "$d"/*.rules; do install -Dm 644 "$f" -t "$R/usr/lib/udev/rules.d/"; done # motion sensors of controllers
	get -o "$R/usr/share/icons/hicolor/192x192/apps/hestia.png" "$PICTURE" || stop "no connection to github.com. Try again later"
	# The window tells the desktop "hestia-rs", its name until December 2026, and a desktop finds
	# the entry of a window by the file name. Nobody gets to see that name
	cat > "$R/usr/share/applications/hestia-rs.desktop" <<- 'EOF'
		[Desktop Entry]
		Type=Application
		Name=Hestia
		Comment=Stream games from your PC
		Exec=hestia-app
		Icon=hestia
		Categories=Game;
		Terminal=false
		StartupWMClass=hestia-rs
	EOF
	cat > "$R/usr/lib/systemd/system/hestia-repo.service" <<- EOF
		[Unit]
		Description=Make a package of the newest Hestia for pacman
		Wants=network-online.target
		After=network-online.target
		StartLimitIntervalSec=6h
		StartLimitBurst=6

		[Service]
		Type=oneshot
		ExecStart=$ME refresh
		Restart=on-failure
		RestartSec=15min
		Nice=10
		IOSchedulingClass=idle
	EOF
	cat > "$R/usr/lib/systemd/system/hestia-repo.timer" <<- 'EOF'
		[Unit]
		Description=Look for a new Hestia once a day

		[Timer]
		OnCalendar=daily
		RandomizedDelaySec=1h
		Persistent=true

		[Install]
		WantedBy=timers.target
	EOF
	ln -s ../hestia-repo.timer "$R/usr/lib/systemd/system/timers.target.wants/"
	cat > "$R/.PKGINFO" <<- EOF
		pkgname = hestia
		pkgbase = hestia
		pkgver = $ver-$RELEASE
		pkgdesc = Stream games from your PC
		url = https://github.com/Open-Pantheon/hestia
		builddate = $(date +%s)
		packager = hestia-repo on this computer
		size = $(du -sb "$R/usr" | cut -f1)
		arch = aarch64
		license = GPL-3.0-only
		$(printf 'depend = %s\n' glibc alsa-lib fontconfig libglvnd wayland libxkbcommon dbus gst-plugins-base gst-plugins-good gst-plugins-bad-libs)
	EOF
	f=hestia-$ver-$RELEASE-aarch64.pkg.tar.zst
	(cd "$R" && bsdtar -czf .MTREE --format=mtree --uid 0 --gid 0 --uname root --gname root --options='!all,use-set,type,uid,gid,mode,time,size,sha256,link' .PKGINFO usr &&
		bsdtar --uid 0 --gid 0 --uname root --gname root -cf - .PKGINFO .MTREE usr | zstd -q -T0 -o "$T/$f") || stop "the package could not be made. Is the disk full?"
	mkdir -p "$REPO" && mv "$T/$f" "$REPO/" && repo-add -q -R "$REPO/hestia.db.tar.gz" "$REPO/$f" > "$T/log" 2>&1 || { cat "$T/log"; stop "the package could not be added"; }
	echo "$sum $RELEASE" > "$REPO/newest"
	ok "package hestia $ver-$RELEASE is ready"
}

setup() {
	local U H ID p f names
	U=${SUDO_USER:-}; [ -n "$U" ] && [ "$U" != root ] || stop "run it as your own user, with sudo in front"
	H=$(getent passwd "$U" | cut -d: -f6); ID=$(id -u "$U"); [ -d "$H" ] || stop "no home folder for $U"
	as() { runuser -u "$U" -- env HOME="$H" XDG_RUNTIME_DIR="/run/user/$ID" "$@"; }
	[ "$(uname -m)" = aarch64 ] || stop "this is for 64-bit ARM"
	[ ! -e /var/lib/pacman/db.lck ] || stop "pacman is busy. Wait for the other update, then run this again"

	say "1/3 Get the newest Hestia and make a package of it, about a minute"
	refresh

	say "2/3 Install it"
	if ! grep -q '^\[hestia\]' /etc/pacman.conf; then
		cp /etc/pacman.conf /etc/pacman.conf.before-hestia
		printf '\n# Hestia, made on this tablet by hestia-repo.timer\n[hestia]\nSigLevel = Optional TrustAll\nServer = file://%s\n' "$REPO" >> /etc/pacman.conf
		[ "$(pacman-conf --repo hestia Server 2> /dev/null)" = "file://$REPO" ] || { cp /etc/pacman.conf.before-hestia /etc/pacman.conf; stop "/etc/pacman.conf could not be changed. It is as before"; }
		ok "Hestia now comes with every: sudo pacman -Syu"
	fi
	# Only this list. A new list of the other repos without an update of the system would be wrong
	install -m 644 "$REPO/hestia.db.tar.gz" /var/lib/pacman/sync/hestia.db
	p=$(echo "$REPO"/hestia-*.pkg.tar.zst)
	pkill -x -u "$U" hestia-app && sleep 1
	pacman -U --noconfirm "$p" > /run/hestia-setup.log 2>&1; f=$?
	[ $f = 0 ] && pacman -Qkq hestia > /dev/null 2>&1 || { tail -n 15 /run/hestia-setup.log; stop "pacman did not install it ($f)"; }
	systemctl start hestia-repo.timer
	f=$(ldd /usr/lib/hestia/hestia-app /usr/lib/hestia/lib/*.so* 2> /dev/null | awk '/not found/ {print $1}' | sort -u | xargs)
	[ -z "$f" ] || stop "libraries are missing: $f"
	ok "$(pacman -Q hestia)"

	say "3/3 Remove the copies in the home folder"
	# As the user: links in a home folder must not lead root anywhere
	as bash -s <<- 'EOF' || stop "an old copy could not be removed"
		shopt -s nullglob nocaseglob; cd || exit 1
		A=${XDG_DATA_HOME:-$HOME/.local/share}
		for f in .local/opt/hestia{,-rs}{,.old} "$A"/icons/hestia{,-rs}.png "$A"/icons/hicolor/*/apps/hestia{,-rs}.png hestia-setup.sh \
			{.,Downloads,Applications,Desktop,.local/bin}/hestia{,-rs}-{linux-,}{aarch64,x86_64}*.{appimage,tar.gz}; do
			[ -e "$f" ] || [ -L "$f" ] || continue
			rm -rf "$f" && echo "ok: removed $f" || exit 1
		done
		for f in "$A"/applications/*.desktop Desktop/*.desktop; do
			grep -qiE '^(Exec|TryExec)=.*hestia' "$f" || continue
			rm -f "$f" && echo "ok: removed the menu entry $(basename "$f")" || exit 1
		done
		# The menu looks at the date of the folder only
		mkdir -p "$A/applications" && touch "$A/applications"
	EOF
	touch /usr/share/applications
	names=$(grep -ilE '^Exec=.*hestia' /usr/share/applications/*.desktop /usr/local/share/applications/*.desktop "$H"/.local/share/applications/*.desktop "$H"/Desktop/*.desktop 2> /dev/null | xargs -r -d '\n' grep -h '^Name=')
	[ "$names" = Name=Hestia ] || stop "there is another entry in the menu: $names"
	ok "one entry in the menu, and it is called Hestia"
	# The shell keeps the name it once read until it starts again. Open programs go on
	if as systemctl --user --quiet is-active plasma-plasmashell.service; then
		as systemctl --user restart plasma-plasmashell.service; sleep 3
		as systemctl --user --quiet is-active plasma-plasmashell.service && ok "the menu is loaded again" || echo "NOTE: restart the tablet once, then the menu is right too"
	elif pgrep -x -u "$U" plasmashell > /dev/null; then echo "NOTE: restart the tablet once, then the menu is right too"; fi
	printf '\nHESTIA-DONE. It is a normal package now: %s\nIt updates with: sudo pacman -Syu\n' "$(pacman -Q hestia)"
}

SELF=$(realpath "$0")
[ "$EUID" = 0 ] || exec sudo bash "$SELF" "$@"
case ${1:-setup} in
	setup) setup ;;
	refresh) refresh ;;
	*) stop "usage: sudo bash hestia-setup.sh" ;;
esac
