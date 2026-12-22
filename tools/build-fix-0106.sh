#!/bin/bash
# Build a boot image with linux-patches/0106 (ADSP remote heap no-map) on the PC.
# Usage: build-fix-0106.sh <kernel build folder with linux/ and out/> <install zip or boot.img>...
# (the first zip or image that holds the installed boot image is used)
#
# 0106 only changes the device tree, so Image, initramfs and modules stay exactly the
# installed ones: the device tree is built from source and replaces the old one at the
# end of the kernel. Works in <this repo>/work; the two inputs are only read.
# Every step is checked against known hashes and stops on a difference.
set -euo pipefail
[ $# -ge 2 ] || { sed -n '2,4s/^# //p' "$0"; exit 1; }
BASE=$(realpath "$1"); shift
REPO=$(dirname "$(dirname "$(realpath "$0")")"); W=$REPO/work
BOOT_SHA=${BOOT_SHA:-593a93793e59428ee84c3f6bfbb2db8790e27284020b1537685ba6dfab88d1e2}
OLD_SHA=a2a37bafb4ce01721758606030e08aa0cf78df37cbf4349f9ebbecf3f5181dd5
NEW_SHA=99a0833b1f9599dee09e85f6f740dae9da589614b6115e2a48a2dde7aa55e4c4
DTB=arch/arm64/boot/dts/qcom/sm8250-samsung-gts7xlwifi.dtb
say() { printf '\n>>> %s\n' "$*"; }
stop() { printf '\nSTOPPED: %s\nNothing outside %s was changed.\n' "$*" "$W"; exit 1; }
trap 'printf "\nSTOPPED at line %s. Log: %s\n" "$LINENO" "$W/build.log"' ERR
sha() { sha256sum "$1" | cut -d' ' -f1; }

for t in make gcc flex bison patch python3 unzip sha256sum; do
	command -v "$t" >/dev/null || stop "$t is not installed"
done
[ -f "$BASE/linux/Makefile" ] || stop "no kernel source in $BASE/linux"
[ -f "$BASE/out/.config" ] || stop "no kernel settings in $BASE/out/.config"
rm -rf "$W"; mkdir -p "$W/out"; : > "$W/build.log"

say "1/5 Take the installed boot image"
FOUND=
for f in "$@"; do
	[ -f "$f" ] || continue
	case "$f" in
	*.zip) unzip -p "$f" boot.img > "$W/boot-old.img" 2>> "$W/build.log" || continue ;;
	*) cp "$f" "$W/boot-old.img" ;;
	esac
	[ "$(sha "$W/boot-old.img")" = "$BOOT_SHA" ] && { FOUND=$f; break; }
done
[ -n "$FOUND" ] || stop "none of the given files holds the installed boot image"
echo "ok: $FOUND"

say "2/5 Copy the kernel source"
mkdir "$W/linux"
find "$BASE/linux/" -mindepth 1 -maxdepth 1 ! -name .git -exec cp -a --reflink=auto -t "$W/linux" {} +
cp "$BASE/out/.config" "$W/out/.config"
V=$(make -s -C "$W/linux" kernelversion)
[ "$V" = 7.4.0-rc5 ] || stop "expected kernel 7.4.0-rc5, found $V"
echo "ok: $V"

say "3/5 Find the compiler"
WANT=$(sed -n 's/^CONFIG_CC_VERSION_TEXT="\(.*\)"$/\1/p' "$W/out/.config")
GCC=; ANY=
while read -r g; do
	[ -x "$g" ] || continue
	v=$("$g" --version 2>/dev/null | head -n1) || continue
	ANY=${ANY:-$g}
	[ "$v" = "$WANT" ] && { GCC=$g; break; }
done < <({ command -v aarch64-none-linux-gnu-gcc aarch64-linux-gnu-gcc || true
	find "$BASE" "$HOME" /opt -maxdepth 7 -name 'aarch64*-linux-gnu-gcc' -not -path "$W/*" 2>/dev/null || true; })
GCC=${GCC:-$ANY}
[ -n "$GCC" ] || stop "no aarch64 compiler found"
echo "ok: $GCC"
build() {
	make -s -C "$W/linux" O="$W/out" ARCH=arm64 CROSS_COMPILE="${GCC%gcc}" LOCALVERSION= \
		-j"$(nproc)" "$@" >> "$W/build.log" 2>&1 || { tail -n 20 "$W/build.log"; stop "the build failed"; }
}

say "4/5 Build the device tree without and with the fix"
build olddefconfig
build qcom/sm8250-samsung-gts7xlwifi.dtb
cp "$W/out/$DTB" "$W/old.dtb"
[ "$(sha "$W/old.dtb")" = "$OLD_SHA" ] || stop "the unpatched device tree differs from the installed one"
echo "ok: without the fix it is identical to the installed one"
patch -s -p1 -d "$W/linux" < "$(ls "$REPO"/linux-patches/0106-*.patch)"
build qcom/sm8250-samsung-gts7xlwifi.dtb
cp "$W/out/$DTB" "$W/new.dtb"
[ "$(sha "$W/new.dtb")" = "$NEW_SHA" ] || stop "the patched device tree is not the expected one"
D=$W/out/scripts/dtc/dtc
"$D" -q -I dtb -O dts "$W/old.dtb" > "$W/old.dts"; "$D" -q -I dtb -O dts "$W/new.dtb" > "$W/new.dts"
echo "ok: the fix changes exactly this:"
diff "$W/old.dts" "$W/new.dts" | grep '^[<>]' || true

say "5/5 Put it into the boot image"
python3 -I - "$W" <<'P'
import hashlib, struct, sys
w = sys.argv[1]
read = lambda n: open(f"{w}/{n}", "rb").read()
img, old, new = read("boot-old.img"), read("old.dtb"), read("new.dtb")

def fail(msg):
    sys.exit(f"STOPPED: {msg}")

ksize, _, rsize, _, ssize, _, _, page, version, _ = struct.unpack_from("<10I", img, 8)
if img[:8] != b"ANDROID!" or version != 1 or ssize or page != 2048:
    fail("unexpected boot image layout")
if struct.unpack_from("<I", img, 1632)[0]:
    fail("unexpected recovery dtbo in the boot image")
up = lambda n: (n + page - 1) // page * page
kernel = img[page:page + ksize]
rest = page + up(ksize)
ramdisk = img[rest:rest + rsize]
tail = img[rest + up(rsize):]
if not kernel.endswith(old):
    fail("the installed kernel does not end with the old device tree")

def pack(k):
    ident = hashlib.sha1()
    for part in (k, ramdisk, b"", b""):  # kernel, ramdisk, second, recovery dtbo
        ident.update(part + struct.pack("<I", len(part)))
    head = bytearray(img[:page])
    struct.pack_into("<I", head, 8, len(k))
    head[576:608] = ident.digest().ljust(32, b"\0")
    pad = lambda b: b + bytes(up(len(b)) - len(b))
    return bytes(head) + pad(k) + pad(ramdisk) + tail

if pack(kernel) != img:
    fail("repacking the old kernel does not give back the installed boot image")
print("ok: repacking the old parts gives back the installed image, byte for byte")
out = pack(kernel[:-len(old)] + new)
if len(out) >= 71303168:
    fail("too big for the boot partition")
open(f"{w}/boot-0106.img", "wb").write(out)
P
cp "$W/boot-old.img" "$W/boot-before-0106.img"
(cd "$W" && sha256sum boot-0106.img boot-before-0106.img | tee SHA256SUMS && ls -l boot-0106.img)
printf '\nBUILD-PASSED\nNew boot image: %s\n' "$W/boot-0106.img"
