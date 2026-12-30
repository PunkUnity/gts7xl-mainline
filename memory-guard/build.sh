#!/bin/bash
# build.sh: makes the package gts7xl-memory and one script that installs it, in out/.
# On a PC or on the tablet. Needs rustup, git, bsdtar and zstd. DROIDLOOM=folder takes a clone you have.
set -euo pipefail
V=1-2                  # raise this for every new version
RUST=1.93.0            # DroidLoom asks for exactly this one
DROIDLOOM_TAG=v0.1.0-75
TARGET=aarch64-unknown-linux-musl
cd "$(dirname "$0")"; HERE=$PWD; OUT=$HERE/out; W=$(mktemp -d); D=$W/package; I=install
trap 'rm -rf "$W"' EXIT
export CARGO_TARGET_AARCH64_UNKNOWN_LINUX_MUSL_LINKER=rust-lld CARGO_TARGET_DIR=$W/target CARGO_PROFILE_RELEASE_STRIP=true
export RUSTFLAGS="--remap-path-prefix=$HOME=/build --remap-path-prefix=$W=/build"
mkdir -p "$OUT" "$D"
rustup toolchain install "$RUST" --profile minimal --target "$TARGET" > /dev/null 2>&1

echo "1/3 memory-guard"
cargo "+$RUST" build --quiet --locked --release --target "$TARGET"
echo "2/3 DroidLoom's lmkd, with the patches in lmkd/"
git -c advice.detachedHead=false clone --quiet --depth 1 --branch "$DROIDLOOM_TAG" "${DROIDLOOM:-https://github.com/denialwm/droidloom}" "$W/droidloom"
git -C "$W/droidloom" apply "$HERE"/lmkd/*.patch
(cd "$W/droidloom" && cargo "+$RUST" build --quiet --locked --release --target "$TARGET" -p droidloom-lmkd-compat)
cd package; B=$W/target/$TARGET/release
echo "3/3 The package"
$I -Dm755 "$B/memory-guard" "$D/usr/bin/memory-guard"
$I -Dm755 notify "$D/usr/lib/memory-guard/notify"; $I -Dm755 droidloom "$D/usr/lib/memory-guard/droidloom"
$I -Dm755 "$B/droidloom-lmkd-compat" "$D/usr/lib/memory-guard/droidloom-lmkd"; $I -Dm644 droidloom-lmkd.rc "$D/usr/lib/memory-guard/droidloom-lmkd.rc"
$I -Dm644 memory-guard.service "$D/usr/lib/systemd/system/memory-guard.service"
mkdir -p "$D/usr/lib/systemd/system/multi-user.target.wants"; ln -s ../memory-guard.service "$D/usr/lib/systemd/system/multi-user.target.wants/"
$I -Dm644 sysctl.conf "$D/usr/lib/sysctl.d/71-gts7xl-memory.conf"; $I -Dm644 tmpfiles.conf "$D/usr/lib/tmpfiles.d/gts7xl-memory.conf"
$I -Dm644 zram.conf "$D/usr/lib/systemd/zram-generator.conf.d/50-gts7xl-memory.conf"
$I -Dm644 droidloom.hook "$D/usr/share/libalpm/hooks/95-gts7xl-memory-droidloom.hook"
$I -Dm644 memory-guard.conf "$D/etc/memory-guard.conf"; $I -m644 INSTALL "$D/.INSTALL"
cat > "$D/.PKGINFO" <<P
pkgname = gts7xl-memory
pkgbase = gts7xl-memory
xdata = pkgtype=pkg
pkgver = $V
pkgdesc = Keeps the tablet running when memory runs out, whatever app or desktop is on
url = https://github.com/PunkUnity/gts7xl-mainline
builddate = $(date +%s)
packager = PunkUnity <10164258+PunkUnity@users.noreply.github.com>
size = $(du -sb "$D" | cut -f1)
arch = aarch64
license = MIT
license = GPL-3.0-or-later
backup = etc/memory-guard.conf
depend = zram-generator
depend = systemd
depend = glib2
P
cd "$D"; export LANG=C; bsdtar -cf .MTREE --uid 0 --gid 0 --gzip --format=mtree --options='!all,use-set,type,uid,gid,mode,time,size,sha256,link' .PKGINFO .INSTALL etc usr
bsdtar --uid 0 --gid 0 --uname root --gname root -cf - .MTREE .PKGINFO .INSTALL etc usr | zstd -19 -q -f -o "$OUT/gts7xl-memory-$V-aarch64.pkg.tar.zst"
{ cat "$HERE/package/install-head.sh"; base64 -w 100 "$OUT/gts7xl-memory-$V-aarch64.pkg.tar.zst"; echo "#END-OF-FILE"; } > "$OUT/install-memory-guard.sh"
ls -l "$OUT"
