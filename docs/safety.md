# Safety

These rules are JeyKul's, and this fork keeps to them.

- Never write to `efs`, `sec_efs`, `modem*`, `persist`, `abl*`, `xbl*`, `tz*`, `hyp*`, `keymaster*`, `vbmeta*` or any other partition of the boot loader. Only `boot`, `dtbo` and `userdata`. The installer also clears one byte in `param`, and the Android port writes `super`.
- Back up a partition before it is written for the first time.
- `boot` is written like this: look for `ANDROID!` at the start of the image, write it, read it back and compare. Only then restart. `tools/install-kernel.sh` does it.
- Firmware comes from the tablet's own partitions. The exception is what the Android port needs, in `android/device/samsung/gts7xlwifi/proprietary/`.
