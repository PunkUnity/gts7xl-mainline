# Pages

What works today is in the status tables of the main [README](../README.md). These pages explain how and why.

## Start here

- [TABLET-GUIDE.md](TABLET-GUIDE.md): the guide for users. From the stock tablet to daily use, step by step, and back.
- [NOTES.md](../NOTES.md): dated findings, newest first. If a page and a newer note disagree, the note is right.
- [TODO.md](../TODO.md): open work, most important first.
- [HELP.md](../HELP.md): what we can't solve without outside help.
- [testing.md](testing.md): tests. After a new kernel, clock, sensors, heat, panel, crash log.

## Hardware

- [display.md](display.md): the native display, brightness, the start without a glitch.
- [sensors.md](sensors.md): sensor DSP, power rails, rotation and light, troubleshooting.
- [keyboard-cover.md](keyboard-cover.md): keyboard, closing the cover, tablet mode, the old trackpad stalls.
- [usbc-dp-research.md](usbc-dp-research.md): USB-C host and HDMI. Plan, protocol, safety rules, results.
- [waydroid-droidloom.md](waydroid-droidloom.md): Android apps with Waydroid and DroidLoom, step by step. Not run on the tablet yet.
- [suspend-drain.md](suspend-drain.md): why sleep uses too much power. Where it stands, then the record.
- [fingerprint.md](fingerprint.md): what Android does for the fingerprint reader and what Linux needs. Not working.
- [android-frame-timing.md](android-frame-timing.md): frame times of the Android build.

## Next to the code

- [android/README.md](../android/README.md): AOSP 17 on this kernel, install and build.
- [sensord/README.md](../sensord/README.md): the sensor service. [TEST-PLAN.md](../sensord/TEST-PLAN.md) and [RESEARCH.md](../sensord/docs/RESEARCH.md) belong to it.
- [tools/sleep-debug/README.md](../tools/sleep-debug/README.md): tools to find what keeps the chip awake.
- [linux-patches/optional/README.md](../linux-patches/optional/README.md): patches no build applies.

`drawbacks.txt` is one line for the progress page. `tools/status-site.py` reads it.
