# CLAUDE.md: gts7xl-mainline

Galaxy Tab S7+ Wi-Fi (SM-T970, SM8250) on mainline Linux + Arch Linux ARM. The tablet is on ADB/USB serial.

## How to work
- Be terse. No summaries of what you did unless asked. Report: what changed, what was tested, what's next. Max ~5 lines.
- Don't ask permission for routine steps (build, flash boot, reboot, read logs). Ask only before anything destructive (see Safety).
- Don't re-read files you've already read this session. Use grep/sed ranges, not whole-file dumps. Pipe noisy output through `tail`/`grep`.
- Never paste full logs or dmesg into the chat. Quote only the lines that matter.
- One hypothesis at a time: say what result would prove it wrong, then test it on the device.
- State lives in files, not chat: update `NOTES.md` (dated, short) after every real finding, so a fresh session can pick up from it.

## Safety (hard rules)
- Never write to: efs, sec_efs, modem*, persist, abl*, xbl*, tz*, hyp*, keymaster*, vbmeta*, or any bootloader partition. Only boot, dtbo and userdata.
- Back up a partition before writing it, the first time.
- Firmware blobs come from the tablet's own partitions at runtime. Exception (user decision 2026-11-16): blobs Android needs may be committed under `android/device/samsung/gts7xlwifi/proprietary/`, credited in the README.

## Build / flash / test
- Kernel: v7.4 + `linux-patches/`; `config/linux.version` holds the release, its commit and our build number (the kernel is named `7.4.0-gts7xl-<BUILD>`). Raise BUILD when patches or settings change. `bash tools/build-kernel.sh <work folder> [user@tablet]` applies the patches, builds, checks the boot image (`tools/check-boot-img.py`) and packs `linux-gts7xl`; with user@tablet it also installs. Tree: `<work folder>/linux`, output in its `build/`. A good boot image was about 33 MB for build 2; a much smaller one has no initramfs and does not boot.
- Settings: `config/gts7xl_defconfig` plus `config/gaming.config`. Compilers: Arm GCC 14.2 for C, kernel.org's LLVM/Rust and bindgen for binder, versions pinned in the script and in `config/linux.version`. Commit kernel changes and export with `git format-patch -1 --start-number N -o <repo>/linux-patches`.
- Install: the package's hook writes `boot` and keeps the way back. On the tablet, in `~/gts7xl-kernel`: `sudo bash install-kernel.sh after` looks at the new kernel after the restart, `back` puts the previous boot image back. By hand only if that fails: zero `boot` (sda22, 71303168 bytes, check `ANDROID!` header first), dd the image, read it back and compare sha256 before rebooting, over SSH with sudo or from TWRP over adb (`/dev/block/by-name/boot`); from TWRP also clear byte 0 of `param`. Modules belong to `/lib/modules/$(uname -r)`; after copying a .ko there run `depmod`.
- Logs: `dmesg` over SSH. If it doesn't boot: Vol Up at power on opens Rescue (unlocks encrypted data), the USB serial shell then has `/s1/mnt/r/@/var/lib/gts7xl/early/`. TWRP (repo `twrp-linux/`) reads it with `echo <password> | linux-data` over adb, read-only, at `/linux/@/var/lib/gts7xl/early/`. Old ext4 installs: `/data/var/log/early/`. The serial console only has a shell in the installer and Rescue.

## Status
The README's status table is the source of truth. Update it when hardware state changes.
