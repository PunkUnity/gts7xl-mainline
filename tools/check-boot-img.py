#!/usr/bin/env python3
"""Look into a finished boot image before it goes to the tablet.

Usage: check-boot-img.py <boot.img> <kernel release> <device tree> <initramfs cpio>
The bootloader takes a version 1 image: gzip kernel, device tree right behind it. The
kernel needs its initramfs inside, or it finds no system to start.
"""
import struct
import sys
import zlib

PARTITION = 71303168
NEEDED = ("init", "bin/busybox", "bin/usbroute", "s1/s1ui", "s1/rescue.sh", "mods/load.sh", "mods/ath11k_pci.ko")


def check(ok, text):
    if not ok:
        sys.exit(f"wrong: {text}")
    print(f"ok: {text}")


def cpio(data):
    """name -> (mode, uid, size) of a newc archive"""
    files, pos = {}, 0
    while data[pos:pos + 6] == b"070701":
        f = [int(data[pos + 6 + i * 8:pos + 14 + i * 8], 16) for i in range(13)]
        name = data[pos + 110:pos + 110 + f[11] - 1].decode()
        if name == "TRAILER!!!":
            break
        files[name.lstrip("/")] = (f[1], f[2], f[6])
        pos = (pos + 110 + f[11] + 3) & ~3
        pos = (pos + f[6] + 3) & ~3
    return files


def main():
    image, release, tree, archive = sys.argv[1:]
    img, dtb, arc = (open(f, "rb").read() for f in (image, tree, archive))
    ksize, kaddr, rsize, _, ssize, _, tags, page, version, _ = struct.unpack_from("<10I", img, 8)
    check(img[:8] == b"ANDROID!" and version == 1 and page == 2048 and not ssize, "boot image, version 1")
    check((kaddr, tags) == (0x10008000, 0x10000100), "load addresses")
    check(len(img) < PARTITION, f"{len(img)} bytes, fits the boot partition")
    kernel = img[page:page + ksize]
    check(len(kernel) == ksize and kernel.endswith(dtb) and dtb[:4] == b"\xd0\x0d\xfe\xed", "device tree behind the kernel")
    check(b"samsung,gts7xlwifi\0" in dtb, "device tree of the Galaxy Tab S7+ Wi-Fi")
    unzip = zlib.decompressobj(31)
    raw = unzip.decompress(kernel)
    check(unzip.eof and unzip.unused_data == dtb, f"kernel unpacks, {len(raw)} bytes")
    check(raw[56:60] == b"ARM\x64", "arm64 kernel")
    check(f"Linux version {release} ".encode() in raw, f"kernel {release}")
    files = cpio(arc)
    missing = [n for n in NEEDED if not files.get(n, (0, 0, 0))[2]]
    check(not missing, f"initramfs, {len(files)} files" + (f", missing: {missing}" if missing else ""))
    check(files["init"][0] & 0o111 and files["bin/busybox"][0] & 0o111, "init and busybox can run")
    check(all(uid == 0 for _, uid, _ in files.values()), "initramfs belongs to root")


main()
