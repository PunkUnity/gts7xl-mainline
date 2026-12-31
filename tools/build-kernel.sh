#!/bin/bash
# Build this repository's kernel on the PC and install it on the tablet.
#
#   build-kernel.sh <work folder> [user@tablet]
#
# Linux comes from kernel.org at the commit in config/linux.version. On top go
# linux-patches/, config/gts7xl_defconfig and config/gaming.config. The result is what
# .github/workflows/build.yml makes: the pacman package linux-gts7xl with kernel, modules
# and a boot image with rescue mode. Only the RAM installer is left out. With it comes
# the package gts7xl-tapwake from tapwake/, the service for double tap to wake.
# The compilers are found on the PC or downloaded into the work folder: Arm's for C, and
# for binder (Waydroid, DroidLoom) kernel.org's Rust and bindgen. Nothing is installed.
# Without user@tablet it only builds. Downloads and compiled files stay in the work
# folder, so the next build is quick. With ccache installed it stays quick after the folder
# was deleted. tools/install-kernel.sh does the part on the tablet.
set -Eeuo pipefail
export LC_ALL=C
SELF=$(realpath "$0"); REPO=$(dirname "$(dirname "$SELF")")
[ $# = 1 ] || [ $# = 2 ] || { sed -n '2,15s/^# \?//p' "$SELF"; exit 1; }
mkdir -p "$1"; W=$(realpath "$1"); T=${2:-}; LOG=$W/build.log
# Colors on a terminal, or when the caller asks for them with COLOR=1 because it also writes a file
if [ -t 1 ] || [ -n "${COLOR:-}" ]; then cR=$'\e[1;31m' cG=$'\e[1;32m' cY=$'\e[1;33m' cB=$'\e[1;36m' cN=$'\e[0m'; else cR= cG= cY= cB= cN=; fi
say() { printf '\n%s>>> %s%s\n' "$cB" "$*" "$cN"; echo ">>> $*" >> "$LOG"; }
ok() { echo "${cG}ok:${cN} $*"; }
stop() { printf '\n%sSTOPPED: %s%s\nThe tablet was not changed. Log: %s\n' "$cR" "$*" "$cN" "$LOG"; exit 1; }
trap 'printf "\nSTOPPED at line %s. The tablet was not changed. Log: %s\n" "$LINENO" "$LOG"' ERR
exec 9> "$W/lock"; flock -n 9 || stop "this script is already running"
: > "$LOG"
[[ $W =~ ^/[A-Za-z0-9_./@+-]+$ ]] && [ ${#W} -le 80 ] || stop "use a short folder name without spaces, for example ~/tabkernel"

KERNEL_TAG=; KERNEL_COMMIT=; BUILD=; RUST_NAME=; RUST_SHA=; BINDGEN_VERSION=; BINDGEN_SHA=
. "$REPO/config/linux.version"
# Raise it when something in tapwake/ changes, and BUILD too: a tablet that runs this kernel is left alone
TAPWAKE_VERSION=1-1
L=$W/linux; O=$L/build; I=$W/initramfs; M=$W/modroot; P=$W/package
DTB=qcom/sm8250-samsung-gts7xlwifi.dtb
# The compiler of the tablet's kernels so far, from Arm
GCC_VERSION='aarch64-none-linux-gnu-gcc (Arm GNU Toolchain 14.2.Rel1 (Build arm-14.52)) 14.2.1 20241119'
GCC_NAME=arm-gnu-toolchain-14.2.rel1-x86_64-aarch64-none-linux-gnu
GCC_SHA=47aeefc02b0ee39f6d4d1812110952975542d365872a7474b5306924bca4faa1
# Runs the first steps of the tablet's start: Debian's static busybox for arm64
BB_DEB=busybox-static_1.37.0-6+b9_arm64.deb
BB_SHA=c833be48abfa16bc19c4966ec93e289ff1ce5d2f1476cad3a57bd105378cd15c
BB_URLS="https://deb.debian.org/debian/pool/main/b/busybox/$BB_DEB
	https://snapshot.debian.org/file/6d31276d7d9ae8fd1fd27b9b368bef89e7677d62"
MKBOOTIMG=d2bb0af5ba6d3198a3e99529c97eda1be0b5a093

MISS=; for t in git make gcc flex bison bc perl python3 curl tar gzip xz ar modinfo depmod sha256sum ${T:+ssh}; do
	command -v "$t" > /dev/null || MISS="$MISS $t"
done
[ -z "$MISS" ] || stop "missing on this PC:$MISS. Install them with: sudo pacman -S --needed base-devel bc git curl python perl kmod openssh xz"
sha() { sha256sum "$1" | cut -d' ' -f1; }
get() { # file, sha256, address...
	local f=$1 s=$2 u; shift 2
	[ -f "$f" ] && [ "$(sha "$f")" = "$s" ] && return 0
	for u in "$@"; do
		curl -fL --retry 3 --connect-timeout 20 -sS -o "$f.new" "$u" 2>> "$LOG" || continue
		[ "$(sha "$f.new")" = "$s" ] && { mv "$f.new" "$f"; return 0; }
		echo "wrong contents: $u" >> "$LOG"
	done
	rm -f "$f.new"; stop "could not download $(basename "$f")"
}
tab() { ssh -o ConnectTimeout=15 -o ControlMaster=auto -o ControlPath="$W/ssh" -o ControlPersist=120m \
	-o ServerAliveInterval=30 "$@"; }

if [ -n "$T" ]; then
	say "Ask the tablet"
	trap 'ssh -o ControlPath="$W/ssh" -O exit "$T" 2> /dev/null || true' EXIT
	tab "$T" 'tr "\0" "\n" < /proc/device-tree/compatible | grep -Fxq samsung,gts7xlwifi' ||
		stop "cannot reach a Galaxy Tab S7+ at $T. Is the tablet on and connected?"
	ok "it runs $(tab "$T" 'echo "$(uname -r), battery $(for b in /sys/class/power_supply/*; do [ "$(cat $b/type 2> /dev/null)" = Battery ] && [ "$(cat $b/scope 2> /dev/null)" != Device ] && cat $b/capacity; done | head -n1) %"')"
fi

say "1/6 Compilers"
GCC=; rm -rf "$W/toolchain.new"
while read -r g; do
	# One that was only half unpacked still tells its version
	[[ $g != *[[:space:]]* ]] && [ "$("$g" --version 2> /dev/null | head -n1)" = "$GCC_VERSION" ] &&
		echo 'int main(void){return 0;}' | "$g" -static -x c - -o "$W/cctest" 2> /dev/null && { GCC=$g; break; }
done < <({ command -v aarch64-none-linux-gnu-gcc || true
	find "$W/toolchain" "$HOME" /opt -maxdepth 6 -name aarch64-none-linux-gnu-gcc 2> /dev/null || true; })
if [ -z "$GCC" ]; then
	echo "downloading it from Arm, about 140 MB"
	get "$W/$GCC_NAME.tar.xz" "$GCC_SHA" "https://developer.arm.com/-/media/Files/downloads/gnu/14.2.rel1/binrel/$GCC_NAME.tar.xz"
	rm -rf "$W/toolchain"; mkdir "$W/toolchain.new"
	tar -xJf "$W/$GCC_NAME.tar.xz" -C "$W/toolchain.new"
	mv "$W/toolchain.new" "$W/toolchain"
	GCC=$W/toolchain/$GCC_NAME/bin/aarch64-none-linux-gnu-gcc
	[ "$("$GCC" --version | head -n1)" = "$GCC_VERSION" ] || stop "the downloaded compiler does not run"
fi
CROSS=${GCC%gcc}; ok "$GCC"

RUST=; rm -rf "$W/rust.new"
while read -r r; do
	r=${r%/bin/rustc}
	# The folder's name is the version. Complete: it compiles, and all three parts are there
	[[ $r != *[[:space:]]* ]] && [ -e "$r/lib/libclang.so" ] && [ -e "$r/lib/rustlib/src/rust/library/core/src/lib.rs" ] &&
		echo 'fn main() {}' | "$r/bin/rustc" -o "$W/rusttest" - 2> /dev/null && { RUST=$r; break; }
done < <(find "$W/rust" "$HOME" /opt -maxdepth 6 -path "*/$RUST_NAME/bin/rustc" 2> /dev/null || true)
if [ -z "$RUST" ]; then
	echo "downloading Rust from kernel.org, 245 MB. Nothing moves here until it is done"
	get "$W/$RUST_NAME.tar.xz" "$RUST_SHA" "https://www.kernel.org/pub/tools/llvm/rust/files/$RUST_NAME.tar.xz"
	rm -rf "$W/rust"; mkdir "$W/rust.new"
	tar -xJf "$W/$RUST_NAME.tar.xz" -C "$W/rust.new"
	mv "$W/rust.new" "$W/rust"
	RUST=$W/rust/$RUST_NAME
	echo 'fn main() {}' | "$RUST/bin/rustc" -o "$W/rusttest" - 2>> "$LOG" || stop "the downloaded Rust does not run"
fi
ok "$RUST"
export LIBCLANG_PATH=$RUST/lib # bindgen reads the kernel's C headers with it
BINDGEN=
for b in "$W/bindgen/bin/bindgen" "$(command -v bindgen || true)"; do
	[[ $b != *[[:space:]]* ]] && [ "$("$b" --version 2> /dev/null)" = "bindgen $BINDGEN_VERSION" ] && { BINDGEN=$b; break; }
done
if [ -z "$BINDGEN" ]; then
	echo "making bindgen, one or two minutes"
	get "$W/bindgen-cli-$BINDGEN_VERSION.crate" "$BINDGEN_SHA" "https://static.crates.io/crates/bindgen-cli/bindgen-cli-$BINDGEN_VERSION.crate"
	rm -rf "$W/bindgen"; B=$(mktemp -d /var/tmp/bindgen.XXXXXX)
	tar -xzf "$W/bindgen-cli-$BINDGEN_VERSION.crate" -C "$B"
	# cargo reads .cargo/config.toml in every folder above the source, so not below $HOME:
	# the PC's own Rust settings stay out of this, and its ~/.cargo stays as it is
	(unset RUSTFLAGS CARGO_ENCODED_RUSTFLAGS RUSTC_WRAPPER RUSTC_WORKSPACE_WRAPPER "${!CARGO_BUILD_@}" "${!CARGO_TARGET_@}"
	CARGO_HOME=$B/cargo RUSTC=$RUST/bin/rustc "$RUST/bin/cargo" install --locked \
		--path "$B/bindgen-cli-$BINDGEN_VERSION" --target-dir "$B/target" --root "$W/bindgen") >> "$LOG" 2>&1 ||
		{ tail -n 5 "$LOG"; rm -rf "$B"; stop "could not make bindgen"; }
	rm -rf "$B"
	BINDGEN=$W/bindgen/bin/bindgen
fi
ok "$BINDGEN"
# With ccache the next build is quick even when the work folder was deleted: its cache is in the home folder
CCACHE=; if command -v ccache > /dev/null; then CCACHE='ccache '; ok "$(ccache --version | head -n 1), old results are used again"; fi
# KRUSTFLAGS: Rust's messages name their source file. Without it this PC's folders are in the kernel
# KCFLAGS, KAFLAGS: the same for the debug information. ccache needs it too, or a work folder with another name finds little
mk() {
	make -C "$L" O=build ARCH=arm64 CROSS_COMPILE="$CROSS" CC="$CCACHE${CROSS}gcc" LOCALVERSION="-$BUILD" \
		RUSTC="$RUST/bin/rustc" HOSTRUSTC="$RUST/bin/rustc" RUSTFMT="$RUST/bin/rustfmt" BINDGEN="$BINDGEN" \
		KRUSTFLAGS="--remap-path-prefix=$RUST/lib/rustlib/src/rust=/rust" \
		KCFLAGS="-fdebug-prefix-map=$L=/linux" KAFLAGS="-fdebug-prefix-map=$L=/linux" \
		KBUILD_BUILD_USER=gts7xl KBUILD_BUILD_HOST=mainline KBUILD_BUILD_TIMESTAMP="@$STAMP" -j"$(nproc)" "$@" \
		>> "$LOG" 2>&1 || { grep -nE '(error|Error|undefined|No rule|^\*\*\* )' "$LOG" | tail -n 15; stop "the build failed"; }
}

say "2/6 Linux $KERNEL_TAG and our patches"
# Nobody's git settings: no signing of every patch, no hooks
git_() { git -C "$L" -c user.name=build -c user.email=build@localhost -c commit.gpgsign=false -c core.hooksPath=/dev/null \
	-c core.autocrlf=false -c gc.auto=0 "$@"; }
[ -d "$L/.git" ] || git init -q "$L"
find "$L/.git" -maxdepth 1 -name '*.lock' -delete # left behind by a power cut
if ! git_ cat-file -e "$KERNEL_COMMIT^{tree}" 2> /dev/null; then
	echo "downloading it from kernel.org, about 270 MB"
	for u in https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git https://github.com/gregkh/linux.git; do
		git_ fetch -q --depth 1 --no-tags "$u" "refs/tags/$KERNEL_TAG" 2>> "$LOG" &&
			[ "$(git_ rev-parse 'FETCH_HEAD^{commit}')" = "$KERNEL_COMMIT" ] && break
	done
	git_ cat-file -e "$KERNEL_COMMIT^{tree}" 2> /dev/null || stop "could not download Linux $KERNEL_TAG"
fi
STAMP=$(git_ log -1 --format=%ct "$KERNEL_COMMIT")
SERIES=$(echo "$KERNEL_COMMIT" | cat - "$REPO"/linux-patches/*.patch | sha256sum | cut -d' ' -f1)
if [ "$(cat "$W/series" 2> /dev/null)" != "$SERIES" ] || [ -n "$(git_ status --porcelain -uno)" ]; then
	rm -f "$W/series"
	git_ am --abort 2> /dev/null || true
	rm -rf "$L/.git/rebase-apply"
	git_ checkout -q -f --detach "$KERNEL_COMMIT"
	git_ clean -fdq # new files of a patch that was cut off. build/ ignores itself and stays
	git_ am -q "$REPO"/linux-patches/*.patch >> "$LOG" 2>&1 || { tail -n 5 "$LOG"; stop "a patch does not apply"; }
	echo "$SERIES" > "$W/series"
fi
ok "$(git_ rev-list --count "$KERNEL_COMMIT..HEAD") patches on $KERNEL_TAG"

say "3/6 Settings"
install -d "$I"/{bin,dev,proc,sys,tmp,mnt}
get "$W/$BB_DEB" "$BB_SHA" $BB_URLS
rm -rf "$W/bb"; mkdir "$W/bb"
(cd "$W/bb" && ar x "$W/$BB_DEB" && tar -xf data.tar.*)
install -m755 "$W/bb/usr/bin/busybox" "$I/bin/busybox"
install -m755 "$REPO/initramfs/init" "$I/init"
"$GCC" -static -O2 -o "$I/bin/usbroute" "$REPO/tools/usbroute.c" >> "$LOG" 2>&1
"$GCC" -static -O2 -o "$I/bin/reboot-recovery" "$REPO/tools/rr.c" >> "$LOG" 2>&1
cp "$REPO"/config/{gts7xl_defconfig,gaming.config} "$L/arch/arm64/configs/"
mk rustavailable
mk gts7xl_defconfig gaming.config
"$L/scripts/config" --file "$O/.config" --set-str INITRAMFS_SOURCE ../../initramfs \
	--set-val INITRAMFS_ROOT_UID "$(id -u)" --set-val INITRAMFS_ROOT_GID "$(id -g)"
mk olddefconfig
MISSING=$(grep -vxFf "$O/.config" "$REPO/config/gaming.config" | grep '^CONFIG_' || true)
[ -z "$MISSING" ] || stop "these settings did not arrive: $MISSING"
grep -qx CONFIG_ANDROID_BINDER_IPC_RUST=y "$O/.config" || stop "binder is not in the settings, so Waydroid and DroidLoom would not work"
mk prepare
K=$(cat "$O/include/config/kernel.release")
[[ $K =~ ^[0-9]+\.[0-9]+\.[0-9]+(-rc[0-9]+)?-gts7xl-[0-9]+$ ]] || stop "unexpected kernel name $K"
ok "kernel $K"
if [ -n "$T" ] && [ "$(tab "$T" 'uname -r')" = "$K" ]; then
	printf "\n${cG}INSTALL-PASSED${cN}\n"'The tablet already runs kernel %s. Nothing to do.\n(Patches or settings changed? Then raise BUILD in config/linux.version.)\n' "$K"; exit 0
fi

say "4/6 Compile. This is the long part"
mk Image modules "$DTB"
rm -rf "$M" "$P"; mkdir -p "$M" "$P"
mk INSTALL_MOD_PATH="$M" INSTALL_MOD_STRIP=1 modules_install
SUM=$(cd "$M" && find . -name '*.ko' | sort | xargs sha256sum | sha256sum | cut -d' ' -f1)
ok "$(find "$M" -name '*.ko' | wc -l) modules, checksum of all: ${SUM:0:16}"

say "5/6 Boot image and package"
python3 -I "$REPO/tools/module-repo.py" modules "$M" "$P" >> "$LOG" 2>&1
CC=$GCC "$REPO/rootfs/stage1/assemble.sh" "$O" "$I" "${CROSS}strip" >> "$LOG" 2>&1 ||
	{ tail -n 5 "$LOG"; stop "could not put the rescue mode together. Run the same command again, it is quick now"; }
mk Image
if [ "$(git -C "$W/mkbootimg" rev-parse HEAD 2> /dev/null)" != "$MKBOOTIMG" ]; then
	rm -rf "$W/mkbootimg"
	git clone -q https://android.googlesource.com/platform/system/tools/mkbootimg "$W/mkbootimg" 2>> "$LOG" || stop "could not download mkbootimg"
	git -C "$W/mkbootimg" checkout -q "$MKBOOTIMG"
fi
gzip -9nc "$O/arch/arm64/boot/Image" | cat - "$O/arch/arm64/boot/dts/$DTB" > "$W/kernel-dtb"
printf '\0' > "$W/rd"
python3 "$W/mkbootimg/mkbootimg.py" --header_version 1 --pagesize 2048 --base 0x10000000 \
	--kernel_offset 0x00008000 --ramdisk_offset 0x01000000 --tags_offset 0x00000100 \
	--kernel "$W/kernel-dtb" --ramdisk "$W/rd" -o "$W/boot.img"
python3 -I "$REPO/tools/module-repo.py" kernel "$M" "$P" "$W/boot.img" "$REPO/rootfs/linux-gts7xl.install" >> "$LOG" 2>&1
# Double tap to wake needs a small program in the session. Not in the folder of the kernel's
# packages: those are installed in one step, and this one must not hold the kernel up
rm -rf "$W/tapwake"; mkdir -p "$W/tapwake" "$P/extra"
"$GCC" -O2 -std=gnu17 -Wall -Wextra -Werror -D_GNU_SOURCE -o "$W/tapwake/gts7xl-tapwake" "$REPO/tapwake/gts7xl-tapwake.c" >> "$LOG" 2>&1 ||
	{ tail -n 5 "$LOG"; stop "could not build gts7xl-tapwake"; }
"${CROSS}strip" "$W/tapwake/gts7xl-tapwake"
cp "$REPO"/tapwake/{gts7xl-tapwake.service,70-gts7xl-tapwake.rules,gts7xl-tapwake.install} "$REPO/LICENSE" "$W/tapwake/"
python3 -I "$REPO/tools/module-repo.py" files "$W/tapwake" "$P/extra" gts7xl-tapwake "$TAPWAKE_VERSION" \
	"Double tap lights the dark screen of the Galaxy Tab S7+ in Plasma" gts7xl-tapwake.install systemd \
	usr/bin/gts7xl-tapwake=gts7xl-tapwake=755 \
	usr/lib/systemd/user/gts7xl-tapwake.service=gts7xl-tapwake.service \
	usr/lib/udev/rules.d/70-gts7xl-tapwake.rules=70-gts7xl-tapwake.rules \
	usr/share/licenses/gts7xl-tapwake/LICENSE=LICENSE >> "$LOG" 2>&1

say "6/6 Look at the result"
python3 -I "$REPO/tools/check-boot-img.py" "$W/boot.img" "$K" "$O/arch/arm64/boot/dts/$DTB" "$O/usr/initramfs_data.cpio" || stop "the boot image is not right"
# The sleep hook belongs to the sleep patches: install-kernel.sh puts it in place
(cd "$P" && rm -f gts7xl.db && cp "$REPO"/tools/{install-kernel,sleep-test,crash-report}.sh "$REPO/rootfs/overlay/usr/lib/systemd/system-sleep/gts7xl-sleep" . &&
	sha256sum -- *.pkg.tar.gz extra/*.pkg.tar.gz install-kernel.sh sleep-test.sh crash-report.sh gts7xl-sleep > SHA256SUMS)
ok "$(cd "$P" && ls linux-gts7xl-*.pkg.tar.gz), $(du -h "$P"/linux-gts7xl-*.pkg.tar.gz | cut -f1)"
[ -n "$T" ] || { printf "\n${cG}BUILD-PASSED${cN}\n"'The packages are in %s\n' "$P"; exit 0; }

say "Copy it to the tablet"
if [ -t 0 ]; then read -rp "The kernel is ready. Wake the tablet up and unlock it, then press Enter here. " _ || true; fi
tar -C "$P" -cf - . | tab "$T" '! systemctl -q is-active install-kernel && rm -rf gts7xl-kernel && mkdir gts7xl-kernel && tar -C gts7xl-kernel -xf - && cp gts7xl-kernel/install-kernel.sh gts7xl-kernel/sleep-test.sh . && sync' ||
	stop "the copy failed. Wake the tablet up and run the same command again, it is quick now"
ok "it is in the folder gts7xl-kernel on the tablet"

say "Install it. Type your TABLET password if it asks"
trap - ERR
tab -t "$T" 'sudo bash gts7xl-kernel/install-kernel.sh install' || {
	printf '\nIt did not finish. Read the lines above. If they only talk about the password or the connection, run the same command again, it is quick now.\n'; exit 1; }
