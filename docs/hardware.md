# Hardware

What works on the Galaxy Tab S7+ Wi-Fi (SM-T970) with mainline Linux. This list was written and tested by JeyKul for [gts7-mainline](https://github.com/JeyKul/gts7-mainline), state of 2026-12-29 (85df7df). The newest one is on [JeyKul's page](https://github.com/JeyKul/gts7-mainline#status).

## Status

Key: ✅ working, 🟡 partial, ❌ not working, ⬜ not started or not tested.

### Core

| Hardware | State | Notes |
|---|---|---|
| SoC: Snapdragon 865 (SM8250), CPU cores | ✅ | No CPU frequency work confirmed |
| RAM | ✅ | Reserved memory follows the stock map |
| Storage: UFS | ✅ | Booting and running from `userdata` |
| microSD slot | ✅ | UHS-I SDR104 (sdhc_2, card detect on gpio77) |
| Suspend | 🟡 | Full SoC sleep (AOSS/CX collapse, DDR self-refresh) since 2026-12-27 (`fw_devlink.sync_state=timeout`). OLED supply off with the screen (0120). Drain asleep about 38 mA with Wi-Fi off, the default (fuel gauge coulomb counter; stock 15-30 mA). Wi-Fi can stay connected while asleep (Galaxy Companion > Other > Sleep), at about 110 mA. Power key, timer and cover wake; the screen goes off at once when the cover closes. Details in `SLEEP.md` and `TODO.md` |
| Thermal sensors and throttling | ✅ | 24 SoC zones plus `batt-thermal`, `chg-thermal`, `blkt-thermal` (blkt through Samsung's table), `skin-msm-thermal` (next to the SoC, not the skin); the fuel gauge reports batt_thm (was a fixed 25 C), so the skin limiter works. CPU cooling engages at the 90 C trip (`gts7xl-thermal-check --emulate`); 10 min of all-core + GPU load levels off at 85.6 C, under the trip: the SoC's hardware limiter (LMh) holds the cores at about 85 C. The skin limiter stays on batt_thm, the only sensor at the back; blkt follows the charger |
| Real-time clock | ✅ | PMIC RTC is read-only, so `gts7xl-rtc-offset` keeps an offset on top of it like Android: saved after each NTP sync, applied 4.5 s into boot, before Wi-Fi |
| Hardware buttons: power, volume | ✅ | Emergency reboot combo works |
| Vibration motor | ✅ | `regulator-haptic`, buzz confirmed |

### Display and input

| Hardware | State | Notes |
|---|---|---|
| Display: 2800x1752 AMOLED, S6TUUM3 | ✅ | Native DSC command mode driver; GNOME runs it at 120Hz (Mutter: 2800x1752@120 current, 2026-12-25), 60Hz available. OLED pixel shift against burn-in (`gts7xl-display`, off by default: Galaxy Companion > Other > Display) |
| Backlight, brightness | ✅ | 0% kept readable (`min_brightness`), automatic brightness from the light sensor |
| Touchscreen | ✅ | Multitouch, 10 fingers (measured 2026-12-25) |
| S Pen digitizer | ✅ | Position, pressure, hover, tilt (±63, about degrees; Linux sign convention) and side button confirmed; range fitted with `gts7xl-pen-calibrate` (3x3 targets, writes a udev hwdb entry); a few px of non-linear error at the bottom edge |
| S Pen Bluetooth remote | ✅ | Built-in pen: charges on the rear (dock detection + charge commands, 0099), pairs by itself while docked (digitizer reset, pen-initiated pairing, as the Tab S9 Ultra mainline port does), button, air gestures and pointer mode through [Galaxy Companion](https://github.com/agcarbajo/galaxy-companion) (GNOME and KDE apps) |
| Fingerprint reader (under display) | ✅ | Through fprintd (2026-12-25): enroll in Galaxy Companion or GNOME Settings, GNOME and KDE Plasma (lock screen included), sudo and polkit by fingerprint. Samsung's stock HAL and TA (securefp, legacy QSEECOM from a pre-bridged region) behind `gts7xl-fpbridge`, libfprint driver `gts7xl`, GNOME Shell extension `fpspot@gts7xl` lights the sensor above the charging port. Shipped as kernel patches 0114-0117 and the [gts7xl] packages `gts7xl-fingerprint`, `libfprint-gts7xl`, `fprintd-gts7xl`; Samsung's HAL comes from the stock firmware (`gts7xl-fp-extract`), see `docs/fingerprint.md` |
| Pogo keyboard | ✅ | Recovers by itself after trackpad use; tablet mode switch on detach, see [docs/keyboard-cover.md](keyboard-cover.md) |
| Pogo trackpad | ✅ | Works without stalls as of 2026-11-07 (first seen after the PMIC interrupt pin fix, 0051; cause not confirmed) |

### Graphics and DSPs

| Hardware | State | Notes |
|---|---|---|
| GPU: Adreno 650 | ✅ | OpenGL and Vulkan (Turnip; `vkcube` runs well). `vulkaninfo` aborts in its VK_KHR_display check, apps are fine |
| Video decode and encode (Venus) | ✅ | `qcom_iris` driver, firmware copied from apnhlos at first boot. Decode H.264, HEVC, VP9; encode H.264, HEVC (GStreamer `v4l2h264dec` etc., mpv `--hwdec=v4l2m2m-copy`). 720p H.264 decodes at about 550 fps |
| Audio DSP (ADSP) | ✅ | |
| Compute DSP (CDSP) | ✅ | Boots with the tablet's own firmware; FastRPC sessions attach on `/dev/fastrpc-cdsp`. Nothing on the desktop uses it yet |
| Sensor DSP (SLPI) | ✅ | Booted with the tablet's own firmware, served by `gts7xl-sensord`, see [docs/sensors.md](sensors.md) |

### Audio

| Hardware | State | Notes |
|---|---|---|
| 4 speakers, CS35L41 amps | ✅ | 4.0, protection firmware and factory calibration loaded; stock gain, software limiter in front |
| Microphones | ✅ | Both mics as the stereo Pulse source `mic`: left main (DMIC1), right sub (DMIC3), VA macro (0098) |
| USB-C headphones | ✅ | Digital USB-C adapters and headsets (USB Audio class) play; PulseAudio switches to them on plug-in (tested with a CX31993 DAC, 2026-11-08). Passive analog adapters untested |

### Connectivity

| Hardware | State | Notes |
|---|---|---|
| Wi-Fi: QCA6390 | ✅ | Roams to the stronger access point of the same network, country from the AP; stays connected in suspend and wakes the tablet (WoWLAN) |
| Bluetooth: QCA6390 | ✅ | Audio to a speaker works; LE, RFCOMM, BNEP, HID (uhid for BLE input) built in 7.4 config; address set again whenever the controller registers |
| GPS | ✅ | BCM47531 through Broadcom's gpsd in a small Android root built from the tablet's own partitions (`gts7xl-gnss-extract`). `gts7xl-gnss` serves NMEA to GeoClue and powers the chip only while something reads it. First fix in 39 s by a window. Waits for an agent in KDE: the GeoClue demo agent autostarts |
| Power profiles | ✅ | KDE/GNOME switch through tuned-ppd. `gts7xl-power`: Power Save caps clocks; all profiles step big/prime cores and GPU down when the back (battery thermistor) passes 39/41/46 C; Performance throttles last. Kernel SoC limits unchanged |
| Charging thermal throttling | ✅ | `gts7xl-charge-control`: ramps down from 38 C battery / 60 C charger, stops at 50 / 80 C (Samsung's limits) |
| Waydroid | ✅ | binder via binderfs, PSI, nftables NAT, and what Android's netd needs (policy routing, legacy iptables tables): apps and internet at full speed |
| USB gadget (serial, network) | ✅ | |
| USB host | ✅ | USB 2.0, automatic roles through the MAX77705 Type-C driver (`max77705_usbc`): OTG VBUS for sticks, hubs and headsets, a charger on a hub charges and keeps host. Tray applet "USB-C" picks the gadget mode. See [usbc-dp-research.md](usbc-dp-research.md) |
| DisplayPort over USB-C | 🟡 | HDMI through a USB-C hub: picture up to 4K60 (2 lanes, pin D) and audio ("HDMI" output), automatic on plug-in, both plug orientations. USB 3 next to DP and as gadget to a PC at 5 Gbps (0110, 0113: hub at SuperSpeed Plus, USB 3 network adapter at 5 Gbps). Also without the hub's charger, the tablet powering it (0111). See [usbc-dp-research.md](usbc-dp-research.md) |
| USB gadget to a computer | ✅ | "USB Gadgets" app: serial, network, disk/ISO (CD-ROM), S Pen as pen tablet, Book Cover keyboard/touchpad, sound card (speakers + mics), MIDI, extra monitor for a Linux PC (GUD). 5 Gbit/s |

### Power

| Hardware | State | Notes |
|---|---|---|
| Battery, fuel gauge: MAX77705 | ✅ | |
| Charging: MAX77705 | ✅ | 900mA without USB-PD |
| Fast charging | ✅ | Direct charging (PCA9468 2:1 fed by USB PD PPS), kernel driver `pca9468_charger` (0096, 0097, 0101): starts by itself on a PPS charger below 4.20 V, ~4 A / ~17 W into the battery (UGREEN 100 W, 66 → 74 % in 10 min), holds 4.30 V by lowering the PPS voltage, then hands over to the MAX77705 at the top-off current. Without PPS: 9 V USB-PD; `gts7xl-charge-control` keeps the thermal limits |
| Charging while off | ✅ | A cable on the powered-off tablet starts charger mode (`androidboot.mode=charger`): stage 1 shows charge, current and temperature, keeps the thermal limits, screen off after 15 s; hold power 1.5 s to start the system, unplugging powers off |

### Sensors

| Hardware | State | Notes |
|---|---|---|
| Accelerometer, auto-rotate | ✅ | LSM6DSO on the sensor DSP, through iio-sensor-proxy |
| Gyroscope | ✅ | DSP stream into `ssc-motion-bridge` (IIO `ssc-gyro`, rad/s) through `gts7xl-sensord-motion@gyro` |
| Magnetometer | ✅ | AK0991x into `ssc-magn` (gauss), hard-iron bias from the DSP's `mag_cal` (`gts7xl-sensord --cal`): learns from a few figure-8s, persists in the registry; calibrated field ~0.53 G. Compass heading (DSP rotation vector) reaches iio-sensor-proxy |
| Ambient light, auto-brightness | ✅ | VEML3328 through `ssc-light-bridge` and iio-sensor-proxy; second light sensor and RGB missing |
| Hall sensor (cover) | ✅ | The Book Cover Keyboard reports closed/open over pogo: closing sleeps, opening wakes. `gpio157` (stock flip-cover hall) never reacts to it and is unused |

### Cameras

| Hardware | State | Notes |
|---|---|---|
| Rear: 13 MP wide | ✅ | Preview through libcamera with contrast autofocus; photos from raw frames (`gts7xl-still`): own exposure up to 1/4 s, 2x2 blocks to 2064x1548 PNG, grey-world white balance. Light button for the LED |
| Rear: 5 MP ultrawide | ✅ | Same path, 1288x966 PNG photos |
| Front: 8 MP | ✅ | Same path, 1632x1224 PNG photos, mirrored like a selfie camera; long exposures blur in dim light |
| Flash LED | ✅ | `Flashlight` app, up to 100mA |

## Firmware and legal notice

The installer downloads GPU, audio DSP and amplifier firmware from the `Installer` release of this repository, and first boot falls back to the tablet's own `apnhlos` and `vendor` partitions. Those firmware files belong to Samsung and Qualcomm, are not covered by this project's license, and are not relicensed by being hosted here. Speaker calibration and the Bluetooth address are specific to each tablet and always come from that tablet.

## Emergency reboot

Press Power + Vol Up + Vol Down together, release all: reboots to recovery.

## Findings

- Samsung's bootloader falls back to download mode when it rejects an image.
- `boot` must be zeroed before writing, and the first 4KB of `dtbo` blanked.
- Entering TWRP with the keys sets byte 0 of `param` to 02, and it must be cleared to boot normally.
- The framebuffer is 2800x1752.
- `max77705` routes the USB data lines; without command `0x06 0x09` the host needs a replug.

## Keyboard notes

The trackpad used to drop its connection line (gpio43) about once a second; it has worked without stalls since 2026-11-07, after the PMIC interrupt pin fix (0051). This project never writes firmware to the keyboard.
