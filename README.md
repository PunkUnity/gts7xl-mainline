# Linux on the Galaxy Tab S7+ Wi-Fi (SM-T970), made for games

Arch Linux ARM with Linux v7.4 on the tablet with the Snapdragon 865: Plasma, Denial or GNOME on the desktop, Android apps through Waydroid or DroidLoom, emulators and game streaming, all with a controller.

**This is a fork of [JeyKul's gts7-mainline](https://github.com/JeyKul/gts7-mainline).** JeyKul brought mainline Linux to this tablet. The drivers for the display, touch, pen, sound, cameras, charging and sensors are JeyKul's work, and so is the installer. JeyKul's commits are in the history as they were made. Problems with this fork belong here, not to JeyKul.

## What this fork adds

- **Kernel:** Linux v7.4 with JeyKul's patches and 96 more. 48 were written here, 48 are fixes by other people that are not in v7.4 yet.
- **When memory runs out:** [memory-guard](memory-guard/README.md) closes one app before the whole tablet stands still.
- **Double tap to wake:** [tapwake](tapwake/README.md), also from sleep.
- **Android apps:** binder in the kernel, and what [Waydroid and DroidLoom](docs/waydroid-droidloom.md) need for games and controllers.
- **Memory that is not ours:** no device can reach memory it was not given, as on the stock system, and the firmware's own memory is left alone.
- **Games:** 1000 Hz, NTSYNC, controllers over Bluetooth and USB, a performance mode while a game runs.
- **A way back:** every new kernel keeps the last one that started, and is checked before and after it is written.
- **Reports:** if the tablet restarts by itself, `tools/crash-report.sh` shows who did it.

All of it, with the reasons: [docs/FORK.md](docs/FORK.md).

## What works

Nearly everything: [the hardware list](docs/hardware.md). What was tested with which kernel of this fork: [docs/testing.md](docs/testing.md).

## Install

Everything on the tablet is erased. **Back up all partitions first**, above all `efs`, `sec_efs`, `persist` and `param`: they belong to this one tablet and cannot be downloaded. The rules are in [docs/safety.md](docs/safety.md).

1. Install Arch Linux with [JeyKul's installer](https://github.com/JeyKul/gts7-mainline#installing).
2. On a Linux PC, build this kernel and send it to the tablet over ssh:

       git clone https://github.com/PunkUnity/gts7xl-mainline
       bash gts7xl-mainline/tools/build-kernel.sh ~/tabkernel user@<address of the tablet>

3. Restart the tablet, then look if everything is there: `sudo bash gts7xl-kernel/install-kernel.sh after`
4. Back to the kernel before: `sudo bash gts7xl-kernel/install-kernel.sh back`

The long version, step by step: [docs/TABLET-GUIDE.md](docs/TABLET-GUIDE.md).

Use it at your own risk. Nobody is responsible for damage. Only the Wi-Fi model SM-T970 was tested.

## Where things are

- `linux-patches/`: the patches on Linux v7.4. 0001 to 0122 are JeyKul's series, except 0107. The others came with this fork. Each one names its author
- `config/`: the kernel's settings
- `tools/`: build, install, reports, setup for Hestia, RetroArch and DroidLoom
- `memory-guard/`, `tapwake/`: the two services
- `rootfs/`, `initramfs/`, `sensord/`, `gnss/`, `fingerprint/`, `android/`: JeyKul's system files, with small changes in `rootfs/` and `sensord/`
- [docs/fork-notes.md](docs/fork-notes.md): what was found, what was wrong, what is open. JeyKul's notes are in [NOTES.md](NOTES.md)

## Credits

- **[JeyKul](https://github.com/JeyKul/gts7-mainline)**: this port. How it was made and whom it builds on is on JeyKul's page.
- The authors of the 48 fixes from other people. Their names are in the patches.
- This fork is made with the help of Claude.

JeyKul's port stands on:

- **[Linux](https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git)** and its Qualcomm (SM8250, msm, interconnect, remoteproc, audio) maintainers and contributors: the base of everything here.
- **[aaronsb/sm-x800-linux](https://github.com/aaronsb/sm-x800-linux)**: the Galaxy Tab S8+ mainline port. The `max77705_usbc` Type-C/PD driver started from its MAX77705 driver.
- **Samsung's GPL kernel source for the SM-T970** ([shezik/samsung-kernel-T970XXS7DXH1](https://github.com/shezik/samsung-kernel-T970XXS7DXH1)) and **[LineageOS android_kernel_samsung_sm8250](https://github.com/LineageOS/android_kernel_samsung_sm8250)**: device trees, voltages, panel sequences and the protocols behind the touchscreen, S Pen, pogo keyboard, amplifier and USB-C drivers.
- **[agcarbajo/postmarketos-galaxy-tab-s9-ultra](https://github.com/agcarbajo/postmarketos-galaxy-tab-s9-ultra)**: the Tab S9 Ultra port; its built-in display stack showed the way to a clean boot handoff.
- **[portare-ch/portareos](https://github.com/portare-ch/portareos)** (with Armada's SM8550 sleep fixes): their suspend investigation guides the deep-sleep work.
- **[v4l2loopback](https://github.com/v4l2loopback/v4l2loopback)**: the webcam device behind `gts7xl-webcam`.
- **[linux-firmware](https://git.kernel.org/pub/scm/linux/kernel/git/firmware/linux-firmware.git)**: GPU, Wi-Fi and Bluetooth firmware. Other firmware comes from the tablet's own partitions at runtime, except the Android port's speaker blobs below.
- **Samsung and Cirrus Logic**: the sensor DSP configs (`proprietary/etc/sensors`, Samsung/Qualcomm) and the CS35L41 speaker protection firmware in `android/device/samsung/gts7xlwifi/proprietary/` come from Samsung's stock SM-T970 firmware (Cirrus Logic's amplifier DSP code), redistributed unmodified. Speaker calibration is not shipped: each tablet's own values are read from its `sec_efs` at boot.
- **[LineageOS](https://lineageos.org)** mainline device work (android_device_mainline_*, android_kernel_mainline_configs, external/mesa) and **[Linaro](https://www.linaro.org)**'s drm_hwcomposer/minigbm device setup: the base of the Android port in `android/`.
- **[Mu-Silicium](https://github.com/Project-Silicium/Mu-Silicium)**: base of the early UEFI attempt in `uefi/`.
- **[Arch Linux ARM](https://archlinuxarm.org)** and **[Alpine Linux](https://alpinelinux.org)**: the installed system and the installer.
- **Claudius** (claudiusthebot): the RTC offset, thermal zones and throttling, and the gyroscope, magnetometer and compass bridge.
- **[agcarbajo/ubuntu-galaxy-tab-s9-ultra](https://github.com/agcarbajo/ubuntu-galaxy-tab-s9-ultra)** (Tab S9 Ultra mainline port): the S Pen pairing flow (pen-initiated pairing after a digitizer reset) and the rear garage charge sequence.

## License

MIT, see [LICENSE](LICENSE): free to use, change and share. Please mention [JeyKul](https://github.com/JeyKul). The patches in `linux-patches/` have the license of the Linux files they change.
