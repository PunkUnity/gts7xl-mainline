# What this fork adds

The base is [JeyKul's gts7-mainline](https://github.com/JeyKul/gts7-mainline) as of 2026-12-29 (85df7df). JeyKul's commits are in the history unchanged, and every kernel patch keeps the name of the person who wrote it.

## Kernel

Linux v7.4 instead of v7.4-rc5. On it, in this order:

- `0001` to `0122`: JeyKul's series, 116 patches unchanged. Two are different here:
  - `0107`, the crash at shutdown: we both fixed it. This one is from 2026-12-23, JeyKul's from 2026-12-25. This one also stops the charger driver from starting new work while the tablet shuts down.
  - `0118`, the memory of the audio processor, is left out. Linux v7.4 already has the fix (c5e78d1c30a5).
- `0508` to `0602`: 95 more patches. 47 were written for this fork: screens over USB-C, double tap to wake, sleep, the graphics driver's memory, the display. 48 are fixes by other people from newer Linux, the mailing lists and other trees. The numbers start at 0508 so that they never meet JeyKul's next ones. Up to build 5 the same patches were called 0108 to 0200.

Settings: `config/gts7xl_defconfig` is JeyKul's file with two differences: the guard that keeps devices out of memory that is not theirs is on (`arm-smmu.disable_bypass=0` is gone), and Samsung's boot loader records why the tablet was reset (`qcom_scm.download_mode=full`). `config/gaming.config` goes on top: binder for Android apps (Linux v7.4 only has the one written in Rust), game controllers, 1000 Hz, NTSYNC for Windows games, compressed swap.

## Everything else

- [memory-guard](../memory-guard/README.md): closes one app when memory runs out, before everything stands still
- [tapwake](../tapwake/README.md): double tap to wake
- [Waydroid and DroidLoom](waydroid-droidloom.md): Android apps
- `tools/build-kernel.sh`: builds the kernel on a PC and installs it over ssh. `tools/install-kernel.sh` has the way back
- `tools/crash-report.sh`: after the tablet restarted by itself, who did it
- The boot image is checked before and after it is written, and the last one that started is kept
- Tablets whose `vendor` partition comes in several pieces: firmware, sensors, GPS and fingerprint files are found there too
- Sound follows whoever logs in
- [The guide for users](TABLET-GUIDE.md), [tests](testing.md), [notes](fork-notes.md)

## Keeping it current

The aim is a small pile: what JeyKul or Linux has does not belong here.

1. A new version from JeyKul: move our commits onto it (`git rebase`), export nothing that is in it already.
2. The same fix in both: the better one stays. If they are equal, the older one.
3. A fix that arrives in Linux: drop ours as soon as `config/linux.version` names a release that has it.
4. Patches for JeyKul or for Linux are offered there first, one subject at a time.

Already known for v7.5: 0104 (JeyKul's), 0565, and 0075 with 0566 and 0567 can go. 0541 and 0542 need another look, the DisplayPort driver changed.
