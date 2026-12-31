# Treble, GSI and CDD compliance plan (AOSP 17 on the mainline kernel)

Goal set by the user (2026-12-27): a build that follows Google's rules: any
Android GSI boots on our vendor, VINTF is enforced, SELinux is enforcing, data
is encrypted, and CTS/VTS are the yardstick. LineageOS's official trees
(`LineageOS/android_device_samsung_{gts7xl,gts7xlwifi,sm8250-common}`,
lineage-24.0, studied in `research/lineage/`) show what they solved on the stock
kernel; we take the ideas, not their Samsung userspace.

Status legend: ✅ done, 🟡 partly, ❌ open, ⛔ not possible on this hardware/rules.

## 1. Treble / GSI

| Rule | State | Plan |
|---|---|---|
| Everything device-specific in vendor (or odm/vendor_dlkm), nothing in system | 🟡 | HALs, init, firmware, sensors are in vendor. Move what is left in product: the framework/SystemUI/Settings overlays become vendor RROs (`runtime_resource_overlay`, `vendor: true`), Gts7xlHwTest becomes optional (not in the default build) |
| A GSI boots on our vendor | ❌ | Build `gsi_arm64-userdebug` from the same tree, flash its `system.img` over our system/system_ext/product (super, TWRP), boot, run VTS's `vts_treble_*` |
| No VNDK (removed since 15) | 🟡 | Drop `BOARD_VNDK_VERSION`; vendor links only LL-NDK and its own libs |
| Vendor init/props/sepolicy only in vendor | 🟡 | Check with `treble_sepolicy_tests` and `checkvintf` in the build |
| `PRODUCT_SHIPPING_API_LEVEL` 37, FCM level matches | 🟡 | `target-level` of the vendor manifest = the FCM of 17; every HAL declares itself (vintf_fragments) |

## 2. VINTF

- Enforce: drop `PRODUCT_OTA_ENFORCE_VINTF_KERNEL_REQUIREMENTS := false`.
- Kernel: the mainline config must meet `kernel/configs/<release>/android-*/android-base.config`
  (and the arm64 fragment) for the kernel version. Add a config fragment to the
  repo's defconfig for what is missing; `checkvintf` reads `/proc/config.gz`.
- Kernel version: VINTF lists the GKI branches (android16-6.12, ...). A 7.x
  mainline kernel is newer than every listed branch: needs checking which rule
  applies (kernel_version_matrix); worst case a device compatibility matrix entry.
- HALs: AIDL only (no HIDL), each with its own vintf fragment.

## 3. SELinux

- ❌ Enforcing (`androidboot.selinux=permissive` today). Write domains for our
  daemons: gts7xl-sensord, qrtr-ns/tqftpserv, firmware-links, btaddr, power,
  vibrator, sensors HAL, fplegacy, fingerprint HAL; then boot enforcing and fix
  every denial with a proper type, never `permissive` domains.
- Neverallow-clean: the build runs the checks; `treble_sepolicy_tests` passes.

## 4. Encryption and keys

- ❌ FBE v2 + metadata encryption on userdata
  (`fileencryption=aes-256-xts:aes-256-cts:v2+inlinecrypt_optimized`,
  `metadata_encryption=aes-256-xts`, `keydirectory=/metadata/vold/metadata_encryption`).
  UFS inline crypto (ICE) exists on SM8250 upstream (qcom ICE driver): use it.
- 🟡 KeyMint/Gatekeeper: software (`keymint.rust_nonsecure`, `gatekeeper.nonsecure`)
  works for FBE but is not hardware-backed. CDD wants a TEE KeyMint for a secure
  lock screen. Research: Samsung's keymaster TA through QSEECOM, the same way
  fplegacy already drives the fingerprint TA (see `fingerprint/`).

## 5. Verified boot

- ⛔ vbmeta: this project never writes vbmeta (docs/safety.md), and the
  bootloader is unlocked. We still build with `BOARD_AVB_ENABLE` (hashtree
  footers on every partition, dm-verity active) where that needs no vbmeta write.
  LineageOS flashes a vbmeta with `--flags 3`; we do not.

## 6. Kernel

- ⛔ GKI: needs boot header v4 and vendor_boot; this bootloader has neither
  (header v2 at most, Samsung). The mainline kernel stays, configured to GKI's
  requirements (android-base config, binder, memfd, BPF, incfs, ...) with
  vendor modules in vendor_dlkm, which is what the rules ask of a non-GKI device.
- incremental-fs: needed for CTS (adb install --incremental); not in mainline:
  carry it or document the failure.

### Kernel version vs Android 17 (decision 2026-12-27)

Android 17 r2 only supports LTS kernels (6.12, 6.18). Its network module's BPF
programs stop at 7.3: above that only 27Q2 variants exist, which this release's
loader skips, so netd aborts (`prog_netd_ingress_stats` missing) and init reboots.
The user chose to keep mainline 7.4 and patch AOSP (patches/packages_modules_Connectivity:
the 26Q2 variants of ingress stats, getsockopt and setsockopt without the 7.3
upper bound). ⛔ Not compliant; the compliant path is a 6.18 LTS kernel with our
patches backported (long-term).

## 7. Hardware features (declare only what works)

Feature XMLs in vendor must match reality (CTS checks each one): drop compass
until the magnetometer is calibrated, no camera feature until cameras work, add
fingerprint once it enrolls.

## 8. Fingerprint (under-display, optical)

LineageOS: Samsung's stock HAL (fingerprint.default.so + libbauth*) behind
`hardware/samsung/aidl/fingerprint`, UDFPS location 876|2614 r77, illumination
through the panel's mask brightness, SurfaceFlinger extension for the z-order.

LineageOS's service (`hardware/samsung/aidl/fingerprint`, Apache-2.0) dlopens
Samsung's `libbauthserver.so` (`ss_fingerprint_*`) and is set up only through
vendor properties (`ro.vendor.fingerprint.type=udfps_optical`,
`sensor_location=876|2614|77`, `mask_brightness_path`, `request_touch_event`).
That suits a GSI-clean vendor: we carry it in the device tree, credited.
Its blobs (`libbauthserver.so`, `libbauthtzcommon.so` and the sensor-test libs)
go to `proprietary/` (allowed by the 2026-11-16 decision; super holds our build,
so there is no stock vendor to read at runtime on Android).

Ours, AOSP-stock framework only:
- AIDL `android.hardware.biometrics.fingerprint` service in vendor, with
  `SensorProps.sensorLocations` = 876,2614 r77 (portrait, at 320 dpi; same as Lineage),
  `sensorType = UNDER_DISPLAY_OPTICAL`, `halControlsIllumination = true`: the HAL
  turns the panel's HBM on (patch 0122 `hbm` sysfs) and SystemUI draws the
  white spot itself; no SurfaceFlinger patch.
- QSEECOM: mainline has no qseecom driver; fplegacy (our TA service over SCM)
  runs in vendor, and our libQSEEComAPI.so shim talks to it, as on Linux.

## 9. Tests

- Build: `checkvintf`, sepolicy tests, `m dist` artifacts.
- Device: VTS (`vts-core`), CTS subsets first (CtsSecurityTestCases, CtsBiometricsTestCases,
  CtsHardwareTestCases, CtsSensorTestCases), GSI boot.
- Results go to NOTES.md with dates.

## Order of work

1. Sync to android-17.0.0_r2, rebuild as is (baseline).
2. Vendor RROs, drop VNDK, enforce VINTF; kernel config fragment.
3. SELinux domains, enforcing.
4. FBE + metadata encryption.
5. Fingerprint AIDL HAL.
6. GSI boot test, VTS/CTS runs.
