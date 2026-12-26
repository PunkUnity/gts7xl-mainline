# Tab S7+ port TODO

Last updated 2026-12-26. Open work only, most important first. What works is in the status tables of `README.md`, what was found and when in `NOTES.md`. Stuck items that need outside help: [HELP.md](HELP.md).

> [!NOTE]
> **Nothing here blocks daily use.** The tablet already boots, displays, charges, does Wi-Fi/BT/audio/pen/cameras and sleeps.
> Most of it is battery life and polish.

## 1. Check on v7.4

Steps for each: [docs/testing.md](docs/testing.md).

- [ ] The picture froze on 2026-12-24 with the system alive. Next time run `tools/freeze-report.sh user@tablet now` on the PC before a restart
- [ ] 7.4.0-gts7xl-4: the short list "Build 4" there. Double tap on the dark screen first
- [ ] The tablet resets while Metalstorm loads in Waydroid (twice, 2026-12-26), without a trace. Build 4 reserves Samsung's memory and keeps the log. If it happens again: `/var/lib/systemd/pstore` first, then the same game by touch with Bluetooth off. A test build without 0133 only after that
- [ ] 7.4.0-gts7xl-3 runs, sleep included. Still open is the rest of the list "Build 3" there: 50 times screen off and on, a night on battery, a screen over USB-C
- [ ] 7.4.0-gts7xl-2 runs. Still open is the list "Build 2" there: screens over USB-C, speakers, GPU memory vote, video decoder, cameras, keyboards at the password screen

- [ ] Screen off and on 50 times (HZ=1000, 0167)
- [ ] `systemctl poweroff` stays off (0107; the restart is confirmed)
- [ ] Suspend, direct charging and the HDMI picture: last seen working on 7.4-rc5 or before
- [ ] Sleep overnight: on one SM-T970 the tablet did not wake after a night on the charger (2026-12-22, on 7.4-rc5 without 0106 and with a crashing SLPI), and all sleep targets were masked there. Test with `tools/sleep-test.sh` (build 3) before unmasking
- [ ] Once: what survives a restart, a panic and a key reset in ramoops
- [ ] If long writes ever hang again: UFS VCC is next (2.960 V, stock 2.504 V). 0106 is the likely fix of the hang, not the proven one

## 2. Kernel upkeep

- [ ] 0075 and 0166 cancel each other: drop both at the next move to a new release, 0167 stays
- [ ] 0166 and 0167: what the tablet uses with the screen off and awake, 30 minutes on build 2 and on build 3 (docs/testing.md, "Build 3")
- [ ] 0162: 0 times "Atomic commit failed: EBUSY" in the first 17 hours, 2 to 22 per start before. If it stays at 0 for a week, offer the patch upstream
- [ ] 0161: take "drm/msm: Destroy the VM_BIND entity when its queue is closed" when it is in mainline
- [ ] MGLRU: turn it on again when 7.4.y has the fix for its cgroup livelock (9104a488e4d1)
- [ ] 0110-0128, 0135-0139, 0157, 0161, 0163-0165 and 0167-0169 leave with the 7.4.y or 7.5 that has them; drop 0102 and 0104 at 7.5
- [ ] Look at 7.4.1 or 7.5-rc1: the UFS, SCSI, ext4, clk, remoteproc and power supply pulls were not in yet
- [ ] taint 512 at every start: explained and harmless (NOTES.md, 2026-12-26). Ends with a fix of `disp_cc_mdss_pclk0_clk_src` together with upstream ad98aa1f1184, never with one of them alone
- [ ] 0183 and 0184 leave with the 7.4.y or 7.5 that has them. 0175 to 0182 and 0185 are ours
- [ ] GPU fence deadline boost (Perpetua 9e4938f392c4, 4ab495dc135d): only in a build of its own, after 0133 is measured
- [ ] Leftover DSC blocks with the panel off, runtime PM of the DP aux bridge (554794285b00): after the first tests with a screen
- [ ] Remove the unneeded link changes, then try sending the `msm` patch upstream
- [ ] Retest GPU zap without the dynamic buffer hack, now that the memory map is right

## 3. Sleep

- [ ] Double tap to wake (0173, 0175, `gts7xl-tapwake`) is on by default. How much it uses in sleep is not measured
- [ ] Double tap that nobody made (2026-12-25, 13:42): compare the bytes in the log, `dmesg | grep "double tap"`, with those of a real one
- [ ] Interconnect votes that may never go: `sudo dmesg | grep "pending due to"`. If 1700000.interconnect and 163d000.interconnect wait for the crypto engine, run `printf 1 | sudo tee /sys/bus/platform/devices/1700000.interconnect/state_synced` and the same for 163d000 (`echo` does not work, the kernel wants no line end), check Wi-Fi, SD card and sound, and measure a night. A restart undoes it
- [ ] Direct charging (pca9468) holds a wakeup source while it charges, so KDE cannot finish its way into sleep. Needs a change in the driver and in the sleep hook together
- [ ] The pen digitizer keeps its normal power mode in sleep
- [ ] 0171, 0172, 0174: test the cover, touch after a wake, and a sleep that starts during direct charging

`cxsd` is still 0. 164 mA on 2026-12-06 with all three DSPs asleep, stock 15-30 mA. Findings: [docs/suspend-drain.md](docs/suspend-drain.md).

- [ ] What holds CX. Subsystems stock runs that we don't, to test again now that the DSPs sleep:
  - [ ] IPA (`ipa_fws` + `ipa_uc`): ran in tests on 7.3 (`linux-patches/wip/`), not in the series
  - [ ] NPU: no mainline driver; needs npucc/GDSC power-up before TZ accepts the firmware
  - [ ] CVP: firmware boots through a test loader, no driver yet
  - [ ] SPSS (secure processor): boots through the test loader. Venus: boots when the decoder is opened
- [ ] "drm/msm: Attach a driver to GMU" (5 patches), so that gcc and gpucc reach sync_state without help
- [ ] Rails in LPM like stock; needs the UFS supplies in the DT first (vcc L17A, vccq L6A, vccq2 S4A)
- [ ] Display RSC mode 2 in runtime suspend: works, but only half the panel came back on wake; reverted
- [ ] `deep` suspend like stock (we use s2idle); CX/AOSS collapse still never reached
- [ ] Wi-Fi staying connected in sleep (stock keeps WoW)

## 4. Charging and USB-C

- [ ] Fast charging: at least 25W, user's goal. ~17 W into the battery with the kernel driver, ~21 W once with the prototype at 3 A. More needs a 5 A cable, a stronger PPS charger and a higher `MAX77705_PPS_MAX_MA`
- [ ] Fast charging: other chargers, `current_now` scale
- [ ] Fast charging: USB-C controller sometimes reads blank (`fe 00 00`), survived a reboot, cleared by a replug; cause unknown, charges at 5V while blank
- [ ] Charging: input limit from CCIStat / BC1.2 without PD (PC port reads 1.4 A while CC says 500 mA)
- [ ] USB-C: CCIC sends no detach interrupt while sourcing; covered by the VBUS guard, cause unknown
- [ ] USB-C: charger input limit reads a sawtooth while the boost runs
- [ ] USB-C: tray app (`org.gts7xl.usbmode`) check in Plasma; manual role swap (op 0x37) not done
- [ ] USB 3 on pin D: dwc3 built in, QMP a module, so dwc3 times out on deferred probe
- [ ] DP: tablet as power source (hub without charger): firmware never discovers, Discover Identity jams the mailbox
- [ ] DP: hub sometimes needs a power cycle after a tablet-side replug (phone recovers on the same hub). 0135-0160 should end it, the cause is not proven
- [ ] DP pin C with 4 lanes: AUX fails after the QMP switches to DP-only. 0155 keeps pins C and E at 2 lanes, away from that

## 5. Sound

- [ ] PulseAudio crashes when bluetoothd stops (use after free in its Bluetooth module, still in upstream master): report it
- [ ] Plasma's "simultaneous output" may hang the desktop: switch it on again with the speakers present and an SSH shell open
- [ ] Two of four amps did not take PAUSE when a stream closed (`Failed to set mailbox cmd 1`): do they play again after logging out and in? 0134 should end the message
- [ ] `Failed to set mailbox cmd 2` after a sleep: 0185 should end it. If not, keep the lines around it
- [ ] 0019 writes the calibration to fixed addresses of the amplifier's DSP. Right for firmware 0.0.1 only: look the controls up by name before another firmware is used
- [ ] `CAL_AMBIENT` reads back 0, stored value 29; unexplained
- [ ] Root cause of the old distortion unknown. Now stock gain with the limiter in front, good by ear; S24 made audio barely audible, S16 kept
- [ ] L5C mic rail is always on; tie it to capture
- [ ] Bluetooth: test RFCOMM (headset microphone), BNEP and HID, built since the 7.4 configuration. HID over LE (UHID) works with an 8BitDo controller

## 6. Display and desktop

- [ ] Confirm 120Hz on the Linux desktop: the last live check still showed 60Hz in use. It works in Android (0087, 0088)
- [ ] Screen off when idle: noted before the native driver (the overlay only drew black). Check it again
- [ ] Hestia: read the video clock (mvs0) during a stream with `tools/stream-report.sh` before patching iris. 22 ms per picture at 2800x1752, 16.7 ms needed
- [ ] GNOME 51.1: the brightness fix for panels without EDID is an overlay here; send it upstream
- [ ] GNOME auto-brightness drives the panel to full at 4-6 lux, so it is off; check the light sensor's scale
- [ ] UPower reports a keyboard backlight that does not exist: gsd-power asserts
- [ ] Tablet powered off at 2% battery (UPower action); Arch keeps the default
- [ ] KDE Mobile feels laggy; low priority
- [ ] Phosh: shell exits with Wayland protocol error 71 after start, at 60Hz and 120Hz; not offered by the installer
- [ ] Waydroid with our patches (1.6.3-1.2, not built): only without the /dev/input tmpfs of 1.6.3-1.1, which hangs Android's init. It counts as tested when sys.boot_completed is 1 on the tablet. The init file in the overlay stays
- [ ] DroidLoom 0.1.0-73.1: does Android start, does the screen keyboard open on KWin, do background apps end when memory is short. Then speed, sound, rotation. Steps: `docs/waydroid-droidloom.md`
- [ ] Update to Plasma 6.8.5 when Arch Linux ARM has it. Then check task switcher, PIN keypad and screen keyboard without fixes by hand
- [ ] Offer the two small Plasma Mobile patches (SwipeArea leak, left corner of the task switcher) to KDE. Plasma on the tablet stays unpatched
- [ ] Denial: set `DENIAL_SHELL_PROFILE=mobile` in /etc/denial/session.conf and check that the screen keyboard opens

## 7. Cameras

- [ ] Rear camera: colour tuning, GPU debayer fails
- [ ] Camera tuning in good light: auto exposure settles slowly, gain scale of `s5k-tab` unconfirmed, no colour matrix
- [ ] Ultrawide camera tuning (colours/geometry a little off)
- [ ] Focus motor powers down when its device closes, so a manual position only holds while something keeps it open
- [ ] Webcam: choose which camera it uses; other apps through PipeWire

## 8. Sensors, pen, keyboard, GPS

- [ ] Second light sensor, RGB and `bridge_driver_0` never probe on the sensor DSP; probably a missing rail. Read [docs/sensors.md](docs/sensors.md), "Power rails", before touching one
- [ ] S Pen: no garage reply (orientation) seen from the rear dock yet (check with `dump=1` while docked, 0097)
- [ ] S Pen Pro: handle its `13` and `ff....` events
- [ ] S Pen rotation actions, as Samsung uses for camera zoom: check which pens report it, add to Galaxy Companion
- [ ] Folding the keyboard behind the tablet is not seen as tablet mode
- [ ] GPS on a tablet that ran the AOSP build: its `vendor` has no `gpsd`, so `gts7xl-gnss` restarts every 5 s. The stock one is needed
- [ ] Fingerprint (TrustZone TA): stuck, see [HELP.md](HELP.md)

## 9. Installer, updates and release

- [ ] Updates through a clean `pacman -Syu` (kernel and boot image as packages), no reinstalls. Worked once, to 7.4-rc5; a source for this kernel is in progress, see `NOTES.md`
- [ ] Run the full GitHub build for v7.4
- [ ] Test the TWRP zip end to end on a wiped tablet
- [ ] Test the Odin package
- [ ] Test a LineageOS `vendor`
- [ ] btrfs as the default root filesystem (written, untested: subvolumes @ @home @snapshots @log @pkg, zstd:1)
- [ ] Snapshots (e.g. before each upgrade); rescue mode can roll back or boot another snapshot (written, untested: snapper + snap-pac, Vol Up rescue menu, rollback/undo, boot image follows the snapshot)
- [ ] Encryption: password plus hardware-backed key; the user's login password can unlock it; unlock from a login-style screen at boot (written, untested: LUKS2 aes-xts + argon2id, optional in the installer, stage 1 password screen, then autologin)
- [ ] Keep the LUKS password in step when the login password changes (PAM hook)
- [ ] Hardware-backed key: TrustZone keymaster through QSEECOM, as an extra LUKS2 keyslot (research; rate-limited guesses, key never leaves the TEE; no password-free unlock while the bootloader is unlocked)
- [ ] Recovery on a new kernel (mainline 7.x + stage 1, or TWRP on 6.x): writable btrfs, log replay; 4.19 stays read-only
- [ ] Options, region and device information in the installer
- [ ] ztOS (github.com/Zerone-Laboratories/ztOS, GPL-3.0): build its GSI in CI and write a device layer for this tablet; listed in the installer as not ready
- [ ] `f2fs` as root filesystem, optional

## 10. Small things

- [ ] `su -c` fails on the tablet
- [ ] `reboot-recovery` failed once; emergency combo is the reliable path
- [ ] plasmashell ends with SIGABRT once in a while (2026-12-22, 23 and 25), inside Qt's event handling
- [ ] The installer sets up sddm or gdm. Our own tablet uses plasma-login-manager: change `rootfs/arch-setup.sh` when Arch Linux ARM ships it for good
- [ ] Green panel once with the HDMI hub attached at boot; not looked at since the clean handoff (0078)
- [ ] Remove `.noswitch`
- [ ] Remove or keep `gts7xl-early-log`, which writes the kernel log to `/var/lib/gts7xl/early`
- [ ] Decide `i2c9` speed (100kHz test value still set)
- [ ] Package the Krita `lcms2` link properly
- [ ] Minimal repo: strip what is no longer used, when the user decides it is time
