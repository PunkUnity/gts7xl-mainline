# Tab S7+ port TODO

Last updated 2026-11-15.

## Working

See the status tables in `docs/hardware.md`.

## In progress

### Arch Linux base

- [x] Installed in `/arch` on userdata with `rootfs/arch-install.sh`, boots with `/.arch`; remove `/.arch` from TWRP to return to Alpine
- [ ] Limiter back on Arch with `swh-plugins` (ZaMaximX2 is not packaged for Arch ARM); earlier bad sound was `alsa-restore`, not the limiter; minimal distortion at full volume at -15 dB by ear. Amps at stock gain, no bass filter: confirmed perfect by ear.
- [x] `alsa-restore` wrote saved values over the amp DSP controls at boot, which sounded bitcrushed: masked, audio confirmed by ear
- [x] `linux-firmware-cirrus` overwrote the Samsung amp firmware; restored and excluded with `NoExtract`
- [ ] Run `depmod` after copying modules: kmod ignores a hand-made `modules.dep`
- [x] Alpine removed

### Audio (next)

- [x] Reserved memory map matches stock (mainline's was wrong for Samsung)
- [x] ADSP firmware boots (loaded by hand, `qcom_q6v5_pas`)
- [x] All 4 amps probe (i2c11, 0x40-0x43, 1.0uH, 4100mA, slots FL0 FR1 RL2 RR3), loaded by hand
- [x] Amp firmware and tuning loaded on all 4, factory calibration from `sec_efs:/cirrus` applied (driver patch, files in `/lib/firmware/cirrus`, not in repo)
- [x] Sound card registers: Primary TDM, 4 slots, 48kHz (loaded with `/usr/local/sbin/audio-up`)
- [x] First sound and music, speed and pitch correct
- [x] Autoloads at boot, PulseAudio sink `speakers`, amps at stock gain
- [ ] Root cause of distortion unknown; limiter reduces it, amp gain now stock, retest
- [x] Amps fail to wake from hibernate with this firmware (`-ENOMSG`, then `-110`): runtime PM off, PulseAudio idle suspend off
- [x] Limiter sink `limited` (ZaMaximX2, -6 dB) in front of the speakers: distortion a lot better by ear, autoloads; shown as "Speakers", the raw sink as "Speakers (no limiter)" (2026-12-27)
- [ ] S24 sink and the equalizer sink together made audio barely audible; S16 kept, equalizer sink removed
- [ ] `CAL_AMBIENT` reads back 0, stored value 29; unexplained
- [x] 4.0 output, one TDM slot per speaker; positions confirmed by ear
- [ ] Cap removed at user request: stock gain (Analog 17, Digital 817); `CAL_AMBIENT` still unexplained

### Native display

- [x] Works at 60Hz through `msm` and `panel-samsung-s6tuum3`; details in `docs/display.md`
- [x] 120Hz and 60Hz modes offered to GNOME
- [x] Confirm 120Hz: GNOME uses 2800x1752@120 (2026-12-25)
- [x] Screen off when idle: GNOME blanking disables the CRTC (2026-12-25)
- [x] Retry suspend with the native driver (works, see Sleep)
- [ ] Remove the unneeded link changes, then try sending the `msm` patch upstream

### Sleep (real phone/tablet sleep)

Goal: everything stays logically on while asleep, the SoC drops to its deepest state whenever nothing
is busy, Wi-Fi wakes for messages, music keeps playing with the screen off.

- [x] Full SoC sleep (AOSS/CX collapse, DDR self-refresh): `fw_devlink.sync_state=timeout`; gcc/gpucc and the interconnects never synced (2026-12-27)
- [x] OLED supply (GPIO 135, octa-vdd) off with the screen, patch 0120: 139 -> 59 mA asleep (2026-12-27)
- [x] Wi-Fi stays connected in sleep (WoWLAN), a packet to the tablet wakes it; sleep hook no longer removes PCIe (2026-12-27)
- [ ] Remaining ~30-40 mA vs stock (15-30 mA): SD card, panel rails L10A/L16A/L4C, L14A, Wi-Fi WoW, amps without hibernate, cam_vio, micbias
- [ ] Is QDSS-off (`{class: clock, res: qdss, val: 0}`) needed too? Retest without it; if yes, fix qcom_aoss (qdss clock lacks is_prepared)
- [ ] Proper sync_state fixes: GMU binding / sync-state-only links, CONFIG_CRYPTO_DEV_QCE
- [ ] Faster drain measurement (gauge QH counter instead of 2.5 mAh charge_now steps)
- [ ] Quick re-sleep after a Wi-Fi wake with the screen off (Android-style autosleep for Linux)
- [ ] Background work holds the tablet awake while it runs: downloads (Firefox has no inhibitor), copies, music; sleep right after
- [ ] Sensors keep running across suspend without sensor_process crashing (drop the sensord stop in the hook)
- [ ] Music keeps playing in suspend: ADSP plays from a big buffer while the CPUs sleep (drop the audio pause)
- [ ] Amps: hibernate wake fails (-ENOMSG/-110), fix so they can sleep
- [ ] Samsung Wi-Fi firmware crashes on PCIe remove (MHI RDDM): never ship it while anything removes the port
- [ ] Low priority: timezone from GPS position (KDE has no automatic timezone)
- [ ] The ~100 mA outlier runs (full SoC sleep, external load sometimes stays on)
- [ ] Cover sleep inverted (2026-12-27, user): flipping the keyboard cover over does not sleep, opening it sends the tablet to sleep. Not the overnight drain test per the user. Check the pogo hall values / SW_LID / tablet-mode switch path (0061-0063, gts7xl-cover-touch, logind lid handling) and the sensors (sensord: accel, hinge/lid angle, tablet mode) again
- [ ] Idea for later: evaluate a postmarketOS port (mobile-first userspace, much of our systemd glue exists there)

### Cover / sleep options (user 2026-12-27)
- [x] Galaxy Companion: sleep options (lock screen on sleep, Wi-Fi in sleep) on the Other page (Companion 1.1.0, 2026-12-27)
- [ ] Tablet mode only from pogo (keyboard attached/detached), no lid-angle sensor; plus a manual tablet-mode toggle in the system tray (Status and Notifications), e.g. a Plasma quick toggle that sets KWin's touch mode

### OLED care (user ideas 2026-12-27)
- [ ] Burn-in protection: move static UI (Plasma panel, clock, tray) by a few pixels every few minutes; KWin effect or script, also for GNOME (Shell extension)
- [ ] Battery with the screen on: panel ACL (stock acl_on_tx_cmds / acl_off) = Samsung's automatic current limiting, a panel-side power save for bright content; expose it in the panel driver and Galaxy Companion
- [x] Pixel shift overlay like crDroid's (2026-12-27: `display/`, package gts7xl-display, Companion > Other > Display; light 1/4 or medium 1/2 off, moves every 30 s/1 min/5 min, out of the way while the fingerprint is lit, checked by the user incl. fingerprint unlock and after unlock (remap crash fixed); open: current drawn): a full-screen overlay that switches off a share of the pixels in a pattern and shuffles which ones every few seconds/minutes, so no pixel stays lit all the time (less burn-in) and fewer pixels draw current (battery with the screen on). wlr-layer-shell overlay like fpspot-wl, or a KWin effect (shader, no extra copy); strength selectable in Galaxy Companion

### Fingerprint UX
- [ ] gts7xl-fp-extract, gts7xl-firstboot (with attach()) and fp-icon into the gts7xl-fingerprint package (now installer overlay only; this tablet got them by hand)
- [x] Overlay at output pixels, dim ratio measured with a camera, no flash (2026-12-27)
- [x] HBM during capture like stock (0122): unlock a lot faster (2026-12-27)
- [ ] Touch IC finger-on-display (stm,support_fod) instead of the raw-coordinate box
- [ ] Try the panel's fp_green_circle (7A 21) self-display circle
- [x] Galaxy Companion 1.1.0: stock-firmware merged into gts7xl, release arch-1.1.0-1 (2026-12-27)
- [x] Galaxy Companion: PR #5 of the port-independent parts to agcarbajo/galaxy-companion (2026-12-27; pixel shift, sdcard, fingerprint.needs and the S Pen sleep fix came after it: add to the PR or a second one)
- [x] Fingerprint out of the box: gts7xl-fp-extract.service builds the HAL root at first boot from super; Companion's Fingerprint page points to Stock firmware when super has no Samsung vendor (fingerprint.needs); gts7xl-stock-blobs also redoes sensors (2026-12-27)

## Open bugs

- [ ] Tablet powered off at 2% battery (UPower action); Arch keeps the default, Alpine has it disabled

- [x] Trackpad drops after under a second, keyboard recovers (fixed, works since the sensor/PMIC interrupt fix). Same on the stock kernel in TWRP, fine on One UI. Not caused by BOB, bus speed or MCU pins. Open lead: sensor DSP stack needs `sns_registry` in `hexagonrpcd`; the MCU watches a second I2C bus towards it
- [x] Pen: side button, hover and tilt confirmed (2026-11-08); range is hand-calibrated
- [ ] `su -c` fails on the tablet
- [ ] Charging: input limit from CCIStat / BC1.2 without PD (PC port reads 1.4 A while CC says 500 mA)
- [ ] `reboot-recovery` failed once; emergency combo is the reliable path
- [ ] Clock has no saved time, needs Wi-Fi after boot
- [x] Real brightness through `kmod/gts7xl-panel-ctl`
- [ ] Fix tearing by swapping plane addresses during blank

## Next targets

- [x] Bluetooth: pairing and speaker audio work
- [x] Bluetooth: build RFCOMM, BNEP, HID modules (also BT_LE, which was off, and uhid; 2026-12-25)
- [x] Fast charging: 9V through the MAX77705 mailbox (`rootfs/gts7xl-charge-control`), stock limits; since 2026-11-07 the kernel driver (0053) negotiates it and charge-control only does thermal and charge current
- [x] Fast charging: service renegotiates 9V after a replug
- [ ] Fast charging: USB-C controller sometimes reads blank (`fe 00 00`), survived a reboot, cleared by a replug; cause unknown, charges at 5V while blank
- [x] A real USB-C driver to handle its interrupts: `max77705_usbc` (0053), autoloads
- [ ] Fast charging: other chargers, `current_now` scale
- [ ] Fast charging: at least 25W, user's goal
- [ ] Battery reads 27.1C from the fuel gauge, which is fake; `batt_thm` is the real value
- [ ] Sleep: s2idle at about 120 mA (was 210); real AOSS/CX/DDR sleep should reach single-digit mA. `cxsd` still 0; IPA + uC now run (2026-11-15), NPU/CVP/SPSS/Venus next
- [x] IRQ 156 (MAX77705) storm: wrong gpio11 pin config, fixed with stock bias-pull-up + power-source 1 (2026-11-07)
- [x] Use the RTC offset to keep time across reboots (`gts7xl-rtc-offset`, 2026-11-08)

## Later

- [ ] Minimal repo: strip what is no longer used, when the user decides it is time
- [ ] S Pen: test the built-in pen, reporting its charge toggle discovery; handle the Pro's `13` and `ff....` events
- [ ] S Pen rotation actions, as Samsung uses for camera zoom: check which pens report it, add to Galaxy Companion

## Next hardware

- [x] Flashlight, with a `Flashlight` app
- [x] Microphone: sub mic (DMIC3) through the VA macro, +24 dB, PulseAudio source `mic`; voice recording confirmed by the user. DMIC2 only mirrors it, no second mic there
- [ ] Main mic (DMIC1) reads zero: pins, clock and L5C on, cause unknown
- [ ] L5C mic rail is always on; tie it to capture
- [ ] Check UFS `ufshcd_query_attr` errors and `DSI PLL lock failed` warning seen at boot during mic work
- [x] Rear camera: raw frames through CAMSS, 4128x3096; `libcamera` lists it
- [x] Rear camera focus motor: dw9808 through `dw9807-vcm`, position set by hand gives a sharp image
- [x] Camera app with preview, tap to focus and full size photos
- [ ] Rear camera: colour tuning, GPU debayer fails
- [ ] Focus motor powers down when its device closes, so a manual position only holds while something keeps it open
- [x] Front (`s5k4ha`) and ultrawide (`s5k5e9`) cameras through `s5k-tab`, raw frames and chip IDs confirmed
- [x] Colour order and black level confirmed; low resolution sensor modes stop the zoomed preview
- [ ] Camera tuning in good light: auto exposure settles slowly, gain scale of `s5k-tab` unconfirmed, no colour matrix
- [x] `gts7xl-webcam`: front camera as `/dev/video42` for apps such as Telegram, runs only while read
- [ ] Webcam: choose which camera it uses; other apps through PipeWire

## Not started

- [ ] Sensors: motion, compass and light chips sit on the SLPI bus (`sm8250.dtsi` has no `qcom-ssc-block-bus` node; no route proven or ruled out). Goal is native, minimal Android parts; no direct route known
- [ ] Detect the keyboard cover closing: `gpio157`, `gpio110` and the MCU hall message do not change
- [x] USB host mode: automatic roles, OTG VBUS, hubs, sticks, USB-C headset (0051-0054)
- [x] USB-C: CCIC sends no detach interrupt while sourcing: same AICL loop (0111); the VBUS guard stays as a safety net
- [x] USB-C: charger input limit reads a sawtooth while the boost runs (same AICL loop, 0111)
- [ ] USB-C: tray app (`org.gts7xl.usbmode`) check in Plasma; manual role swap (op 0x37) not done
- [x] DP alt mode / HDMI: automatic, both orientations, 4K60, audio (0055-0059, 2026-11-07)
- [x] USB 3 next to DP through a dock (0110, 2026-12-25)
- [x] DP: tablet as power source (hub without charger): the charger's AICL handler looped forever without input and held up all MAX77705 interrupts (0111, 2026-12-25)
- [x] DP: hub needing a power cycle after a replug: not reproducible in the user's tests (2026-12-27)
- [ ] USB 3 on pin D: dwc3 built in, QMP a module, so dwc3 times out on deferred probe
- [ ] DP pin C (4 lanes): AUX fails after the QMP switches to DP-only
- [ ] Suspend: wakes, but the screen stays black until reboot on the firmware framebuffer; targets masked on Arch
- [ ] Retest GPU zap without the dynamic buffer hack, now that the memory map is right

## Installer in boot

Decision: Linux or Android, not both. An installer in the boot image starts when no distro is found on `userdata`.

- [x] Stage 1 shows a touch interface through the native display, built by `rootfs/stage1/assemble.sh`
- [x] Touch, Wi-Fi join and reboot from the installer
- [x] Download the Alpine installer into RAM, check its hash, switch to it
- [x] Wi-Fi: networks are listed from the initramfs
- [x] Format `userdata`, download and unpack Arch, create the user, extract firmware
- [x] Full wipe and install from the installer reaches GNOME, tested on the tablet with a locally served installer
- [ ] Options, region and device information
- [x] Desktop choice: GNOME, KDE and KDE Mobile run on the tablet
- [ ] KDE Mobile feels laggy; low priority
- [x] Wi-Fi uses the tablet's real address from `efs`, so the IP stays the same
- [ ] Phosh: shell exits with Wayland protocol error 71 after start, at 60Hz and 120Hz; not offered by the installer
- [x] Reinstall from the desktop
- [ ] ztOS (github.com/Zerone-Laboratories/ztOS, GPL-3.0): build its GSI in CI and write a device layer for this tablet; listed in the installer as not ready
- [x] Hold volume up at power on to open the installer
- [x] Installer progress bars and rounded UI
- [ ] Waydroid: enable binder in the kernel
- [ ] `f2fs` as root filesystem, optional

## Release

- [x] Run the full GitHub build
- [x] v1.0.0 published 2026-12-27 (installer-52151280319 build, tested end to end with a clean install; README disclaimer + screenshot; XDA post draft in ~/XDA-post.txt)
- [x] TWRP zip is installer-only now (34 MB: boot + dtbo header + param byte; refuses Android on data, encrypted data and the LTE model), tested on the tablet incl. the Android-data refusal
- [ ] Test the Odin package
- [ ] Test a LineageOS `vendor`
- [ ] Next release: the zip/firstboot/udev fixes after 1.0 (Wi-Fi MAC on first boot, microSD removable, LTE refusal)

## Storage (2026-12-27)

- [x] exFAT, NTFS3, XFS, F2FS, ISO 9660/UDF, HFS+, FAT, FUSE, overlayfs built in, NLS_UTF8; tools in gts7xl-device
- [x] Android partitions hidden from file managers (udev UDISKS_IGNORE on the UFS); microSD counts as removable
- [x] Companion: mount the memory card at login (Other > Storage); Plasma's own file dialog (QApplication) shows the card
- [ ] Overlay files (rootfs/overlay) only reach new installs: ship them in a package so updates bring them too

## Android 17 on 7.4 (2026-12-27, boots)

- [x] AOSP 17 r2 boots on the mainline 7.4 kernel, SystemUI stable (details in NOTES.md and android/COMPLIANCE.md)
- [ ] Check again on 7.4: Wi-Fi, Bluetooth, audio routes, sensors, charging, sleep, 120 Hz, touch, vibration
- [ ] Screen took long to come back on after the timeout once
- [ ] SELinux enforcing (own domains are permissive; property denials gone with the fs_struct fix)
- [ ] FBE + metadata encryption
- [ ] Fingerprint: LineageOS's Samsung AIDL service + blobs in proprietary/ + fplegacy
- [ ] GSI boot test, VTS/CTS subsets
- [ ] Long term (compliance): 6.18 LTS kernel instead of mainline; Android 17 officially supports LTS kernels only (netd patch is a deviation)
- [ ] Consider ANGLE on Turnip for GLES (would drop LineageOS's Mesa)

## Cleanup

- [ ] Remove `.noswitch`
- [ ] Remove or keep `gts7xl-early-log`, which writes the kernel log to `/var/lib/gts7xl/early`
- [ ] Decide `i2c9` speed (100kHz test value still set)
- [ ] Package the Krita `lcms2` link properly

## Restoring Android

Restore `boot`, `dtbo` and `cache` from `backup/partitions`, then format `userdata`.

## System and updates (user, 2026-11-14)

- [ ] btrfs as the default root filesystem (written, untested: subvolumes @ @home @snapshots @log @pkg, zstd:1)
- [ ] Snapshots (e.g. before each upgrade); rescue mode can roll back or boot another snapshot (written, untested: snapper + snap-pac, Vol Up rescue menu, rollback/undo, boot image follows the snapshot)
- [x] TWRP that reads btrfs + LUKS: `twrp-linux/` (lineage 4.19.325 kernel + btrfs, cryptsetup/btrfs from Alpine, `linux-data`), read-only
- [ ] Recovery on a new kernel (mainline 7.x + stage 1, or TWRP on 6.x): writable btrfs, log replay; 4.19 stays read-only
- [ ] Updates through a clean `pacman -Syu` (kernel and boot image as packages), no reinstalls
- [ ] Encryption: password plus hardware-backed key; the user's login password can unlock it; unlock from a login-style screen at boot (written, untested: LUKS2 aes-xts + argon2id, optional in the installer, stage 1 password screen, then autologin)
- [ ] Keep the LUKS password in step when the login password changes (PAM hook)
- [ ] Hardware-backed key: TrustZone keymaster through QSEECOM, as an extra LUKS2 keyslot (research; rate-limited guesses, key never leaves the TEE; no password-free unlock while the bootloader is unlocked)

## Missing internals (polish, not blocking)

> [!NOTE]
> **Nothing here blocks daily use.** Stuck items with details: [HELP.md](HELP.md). The tablet already boots, displays, charges, does Wi-Fi/BT/audio/pen/cameras and sleeps.
> These are the remaining internal pieces stock One UI runs and we don't yet, or that need reverse engineering to be *perfect*.
> Mostly battery life and polish; none of them is a big, life-changing feature.
>
> **Subsystems stock runs that we don't** (main suspect for sleep at ~130 mA vs stock 15–30 mA):
> - [ ] IPA (`ipa_fws` + `ipa_uc`): driver port for sm8250 in progress; TZ refuses the PAS load until the hardware is set up
> - [ ] NPU: no mainline driver; needs npucc/GDSC power-up before TZ accepts the firmware
> - [ ] CVP: firmware boots through a test loader, no driver yet
> - [ ] SPSS (secure processor) and Venus (video codec): not started
>
> **Sleep**
> - [ ] Display RSC mode 2 in runtime suspend: works, not committed yet
> - [ ] `deep` suspend like stock (we use s2idle); CX/AOSS collapse still never reached
> - [ ] Wi-Fi staying connected in sleep (stock keeps WoW)
>
> **Reverse engineering / tuning**
> - [ ] Main mic through the TX macro (stock routing captured: DMIC3→DEC0, DMIC1→DEC1)
> - [ ] PPS direct charging through the PCA9468 charge pump (stock sequence captured)
> - [ ] Fingerprint (TrustZone TA)
> - [ ] Ultrawide camera tuning (colours/geometry a little off)
> - [ ] HDMI on the second DP pin mapping
> - [ ] Magnetometer calibration
> - [ ] S Pen rotation actions and pairing flow

- [ ] Audio: 64-bit path like the Tab S4 port (user request 2026-12-27); check what the S4 did (sample format / PCM chain) and whether TDM + CS35L41 can carry it
- [ ] Galaxy Companion: once stock firmware (download + import + hooks: GPS, fingerprint HAL, Wi-Fi BDF) works 100% on the tablet, merge stock-firmware (worktree ~/Projects/galaxy-companion-stock) and gts7xl-fingerprint into the tablet branch and integration, open the PR upstream (agcarbajo/galaxy-companion), then publish the release (user: releases only after this)
- [ ] Galaxy Companion in KDE System Settings as real KCMs (page left, content right, like Bluetooth/Touchpad): Python D-Bus backend exposing what galaxy_companion_kde/bridge.py does, one C++ KCM shim per page (kcmutils, reuses the QML pages) in the matching categories (S Pen: input-devices, cover keyboard: keyboard, fingerprint: security-privacy, charge limit/stock firmware: hardware); the app keeps working on the same backend
