# Tests for this fork

What to check after a new kernel, and the open lists of our builds. JeyKul's own test pages are `PANEL-TEST.md`, `TESTING-rtc.md`, `TESTING-sensors.md` and `TESTING-thermal.md`.

All commands run on the tablet, in a terminal or over SSH, unless a step says otherwise. Every command is one line. Nothing here writes to a partition, except where the step says so.

## After a new kernel

Do these after every new kernel or device tree. Back up your data first: the write test has frozen this tablet before (fork-notes.md, 2026-12-22).

1. Look at the result of the installer. In the folder that `tools/build-kernel.sh` made on the tablet:

       sudo bash ~/gts7xl-kernel/install-kernel.sh after 

   You should see `oops 0`, three running DSPs, 12 sensors, 4 amps and no failed service. If not, this puts the previous boot image back. It writes to the `boot` partition. Restart afterwards:

       sudo bash ~/gts7xl-kernel/install-kernel.sh back 

2. Write 8 GB. This needs 8 GB of free space and this project's tools on the tablet ([TABLET-GUIDE.md](TABLET-GUIDE.md), 7.5). Best over SSH, so that the log leaves the tablet:

       sudo bash ~/gts7xl-tools/tools/ufs-watch.sh 600 8192 

   You should see `WRITE-TEST-PASSED`. If it stalls: leave it alone for 4 minutes, copy the text, hold Vol Down and Power until the tablet restarts, and look at the UFS entry in TODO.md.

3. Restart. It should take no extra half minute.

       sudo reboot 

4. Update the packages. The kernel is skipped, because `install-kernel.sh` locks it.

       sudo pacman -Syu 

Steps 1 to 4 passed on v7.4 (2026-12-23). Not run on v7.4 yet:

5. Turn the screen off and on about 50 times with the power key. Watch for a black or half picture. This checks the shorter panel waits (HZ=1000) and the DSI PHY clock (0075, from build 3 on 0567).
6. Power off with `systemctl poweroff`. The tablet must stay off.
7. Sleep and wake: close the cover, wait a minute, open it. Picture, touch, keyboard, Wi-Fi and sensors must come back. Save your work first: one tablet did not wake up on the kernel before (TODO.md). If the sleep targets were masked there, this turns sleep on again; the same line with `mask` turns it off:

       sudo systemctl unmask sleep.target suspend.target hibernate.target hybrid-sleep.target suspend-then-hibernate.target 

8. Direct charging: a PPS charger, battery below 80 %.
9. A picture and sound over HDMI, through a hub with its own charger.

## Build 7 (runs since 2026-12-30)

Made for the resets with Metalstorm. After the first start: `sudo bash gts7xl-kernel/install-kernel.sh after`. It must say "memory guard for devices: on, stopped so far: 0" and "2 of 2 parts fenced off". It did on the first start, with all three DSPs, 12 sensors, 4 speakers and Wi-Fi running and no failed service.

1. Everything that moves data by itself, because the guard is on for the first time: storage, Wi-Fi, Bluetooth, sound, USB, the video decoder, the camera.
2. Play Metalstorm. If the tablet restarts by itself, do not restart it again: `sudo bash gts7xl-kernel/crash-report.sh`.
3. The list of build 6.

## Build 6 (runs since 2026-12-30)

The first build on JeyKul's version of 2026-12-29. What is new on this tablet, most important first:

1. Screen off and on 20 times with the power key. The OLED's own supply is switched now (0120), together with our second try when the display does not start (0582). The picture must be there every time.
2. Sleep: the battery's percentage before and after a night. JeyKul measured about 39 mA with Wi-Fi off, about a tenth of the battery in a day.
3. Double tap on the dark screen, awake and asleep.
4. All four speakers, a controller over Bluetooth, and an Android app.
5. A stick or hub at the USB-C port: USB 3 is new (0110, 0113). `lsusb -t` shows 5000M or more for a USB 3 device.
6. The pen while a hand lies on the glass (0119).
7. Fingerprint: needs the packages from JeyKul's repository, see `docs/fingerprint.md`.

## Build 4 (runs)

What 7.4.0-gts7xl-4 changes: 0575-0587, `RTC_HCTOSYS` off, four settings that name a hang in the log, the package `gts7xl-tapwake`, and the sleep script writes what ended a sleep. Why: fork-notes.md, 2026-12-26.

1. Let the screen go dark or press the power key, wait 5 seconds, double tap the glass. The picture comes back. If not, this says what is missing:

       gts7xl-tapwake check 

   You should see `TAPWAKE-OK` in the last line. If it still counts 0 touch wakeups after several tries, the kernel's part is at fault, otherwise the service or PowerDevil.

2. The same after a sleep. This prints what ended each one:

       journalctl -b -t gts7xl-sleep --no-pager 

3. Everything else at once, after a day of use. It should print nothing:

       sudo dmesg | grep -E "mailbox cmd 2|dCurWriteBoosterBufferSize read failed|error turning SE resources|display on failed" 

4. The dates of the last starts. The new ones do not begin in 1970:

       journalctl --list-boots --no-pager | tail -n 3 

5. Only if the tablet restarts by itself: the last lines of the kernel before it.

       sudo sh -c 'tail -n 60 $(find /sys/fs/pstore /var/lib/systemd/pstore -name "console-ramoops*" | sort | tail -n 1)' 

Back to build 3, then restart. The service stays and does no harm there: it lights the screen only when the kernel reports a double tap.

    sudo bash install-kernel.sh back 

## Build 3 (runs, the rest of the list is open)

What 7.4.0-gts7xl-3 changes: 0561-0574, `PM_DEBUG`, and the script that runs before and after sleep. Sleep passed in daily use: 4 h 37 min, 33 min and 17 s (2026-12-26).

### Display

1. Screen off and on 50 times with the power key, and a few minutes with it off. 0567 replaces our own handling of the display clock. If the screen stays dark but ssh works, press the power key once and wait 5 seconds, then keep `sudo dmesg` and go back to the kernel before.

2. After a day of use, count this and compare with the count on build 2:

       journalctl -b | grep -c "Atomic commit failed" 

   0562 is right if it is 0 now. If some lines are left, look at the connectors first: drm_atomic_helper_setup_commit() has the same check for them, a few lines above, and 0562 leaves it alone. Only if that is not it either, the race was not the cause.

3. If the picture ever stands still again, do not restart the tablet. On the PC, in this project's folder:

       bash tools/freeze-report.sh user@<TABLET-ADDRESS> now 

   You should see `REPORT-DONE`. The report is `~/freeze-now.txt` on the PC.

4. Plug a screen in over USB-C and pull it out again, once. With 0562 a frame for the tablet's own screen can wait for the other screen, where it was dropped before. Watch if the tablet's picture stands still for longer than on build 2 while the other one starts.

5. What the tablet uses with the screen off and awake. 0567 may cost a little here, see [suspend-drain.md](suspend-drain.md). Unplug the charger, run this over ssh, turn the screen off and leave it alone for 30 minutes. Do the same on build 2, before the update or after going back to it.

       bash -c 'f=/sys/class/power_supply/max170xx_battery/charge_counter; a=$(cat $f); sleep 1800; b=$(cat $f); d=$((a-b)); echo "average ${d#-} uAh in 30 min = $((${d#-}/500)) mA"' 

6. Storage, once after the first start. 0569 changes what happens after a link error of the UFS. It should print nothing that you did not see on build 2:

       sudo sh -c 'dmesg | grep -iE "link recovery|ufshcd.*(err|fail)"' 

### Sleep, one step at a time

`tools/sleep-test.sh` is copied to the tablet's home folder with the kernel. Save your work, unplug the charger, battery above 50 % (below 30 % the script refuses). Run one command, over ssh, and wait for its end before the next. Every test sets an alarm that wakes the tablet. ssh can stop for a while.

Every test ends with `RESULT: good`, `RESULT: FAILED` (the line with `NOT GOOD` says why) or `RESULT: none` (it did not finish). Go on only after `good`. To read the last result again after a new connection:

    bash sleep-test.sh result 

1. The state. It changes nothing. The line `pm_test` must not say "not in this kernel".

       bash sleep-test.sh 

2. Stop all programs for 5 seconds, then also the drivers, then also their last stage:

       sudo bash sleep-test.sh freezer 

       sudo bash sleep-test.sh devices 

       sudo bash sleep-test.sh platform 

3. Real sleep: 20 seconds, ten times 20 seconds, 30 minutes.

       sudo bash sleep-test.sh sleep 

       sudo bash sleep-test.sh repeat 10 

       sudo bash sleep-test.sh sleep 1800 

4. Wake it by hand, three times: with the power key, by opening the Book Cover, by plugging in USB. Wait 30 seconds after the screen is dark.

       sudo bash sleep-test.sh wake 

5. The way through systemd and KDE:

       sudo bash sleep-test.sh system 

6. A night on battery (8 hours), then with the charger plugged in two hours and a night. `--charger` must be the last word. ssh ends in the meantime; read the result in the morning.

       sudo bash sleep-test.sh sleep 28800 

       sudo bash sleep-test.sh sleep 7200 --charger 

       sudo bash sleep-test.sh sleep 28800 --charger 

7. Only after all of that is good, turn sleep on for good. The same line with `mask` turns it off again.

       sudo systemctl unmask sleep.target suspend.target 

If ssh does not come back: wait for the alarm plus 4 minutes, then press the power key twice, 3 seconds apart, and only then hold Volume Down and Power. Sleep is masked again after the restart. If a test says that an earlier one did not finish:

    sudo bash sleep-test.sh restore 

### Double tap to wake

From build 4 on it is on, because the package `gts7xl-tapwake` brings the rule for it. On build 3 alone it is off. With it off, the touchscreen has no power in sleep. It is the usual switch `power/wakeup` of the touchscreen (I2C address 0x49). By hand it holds until the next restart:

    sudo bash sleep-test.sh doubletap on 

You should see `double tap to wake: enabled`. Then run the `wake` test and double tap the dark screen, and `sleep 600` without touching it: it must not wake early. To switch it off:

    sudo bash sleep-test.sh doubletap off 

It does nothing with the Book Cover closed, because the touchscreen is off then. On build 3 it does nothing on a dark screen of a tablet that is awake; build 4 has that. Look once if the on-screen keyboard still opens in KDE: the driver now has a second input device with one key, `STM FTS Double Tap`. If that device is missing, `dmesg` has the line "no double tap to wake"; touch works without it. If the touchscreen does not answer at all, opening it takes about twice as long as before, because 0572 tries a second time.

### Back

This puts 7.4.0-gts7xl-2 back into the boot partition. Restart afterwards.

    sudo bash install-kernel.sh back 

The new sleep script stays. It should also work with build 2: it did on the pretend tablet, on the real one it is not tested. The one before is `/boot/gts7xl/gts7xl-sleep.before`.

## Build 2 (runs, the list is open)

What 7.4.0-gts7xl-2 changes, on top of the list above. Before you install it, note two things on the old kernel, or there is nothing to compare with: the frame rate of one game scene after 15 minutes, and this count after a day of use:

    sudo dmesg | grep -c "Failed to set mailbox cmd" 

1. Screen. Hub with its charger and the screen, plugged in while the tablet runs. Get `tools/screen-report.sh` of this version onto the tablet (docs/TABLET-GUIDE.md, chapter 18), then:

       bash ~/screen-report.sh 

   You should see `connected`, a trained link with 2 lanes, and `DP active` under "USB-C steps". The last line is `SCREEN-REPORT-DONE`. The report is saved as `screen-report.txt` in the home folder.

2. Unplug and plug the hub in 20 times, and wait for the picture each time. Then 10 times quickly: pull it when the picture appears, back within a second. If one stays dark, do not restart; run the report first.

3. Start the tablet with hub, charger and screen plugged in, 5 times. Once, on an older kernel, the tablet's own panel was green after such a start. If that happens, unplug the hub and start again.

4. Only if test 2 fails: leave the clearing of the firmware's queue out, and do test 2 again. A restart undoes this.

       echo N | sudo tee /sys/module/max77705_usbc/parameters/clear_on_detach 

5. A USB stick, a controller and a headset at a hub without a charger, each alone. They must work as before.

6. Speakers: play something, stop, play again, 10 times, also after logging out and in. All four must play each time, and the count from above should stay 0. If they misbehave, 0534 is the patch to drop.

7. GPU memory vote, during a game:

       sudo grep -A 12 "^ebi" /sys/kernel/debug/interconnect/interconnect_summary 

   You should see a line `3d00000.gpu` with 1761718, 6074218 or 10687500 that follows the GPU's clock. The same scene after 15 minutes must not be slower than before; else drop 0133.

8. Video: play a clip, wait two seconds, play the next, many times. No stall, and no `Unbalanced enable for IRQ` in `sudo dmesg`.

9. Cameras: open and close each of the three 20 times.

10. A USB keyboard at the password screen, if the installation is encrypted: it must type as before.

11. Android apps: binder is there if this prints a line. Waydroid and DroidLoom themselves were never run with this kernel.

        grep binder /proc/filesystems 

## Gyroscope, magnetometer and compass

Kernel: `ssc-motion-bridge` (0071, 0072). User side: `gts7xl-sensord-motion@gyro`, `@mag` and `@compass`. How it works: [sensors.md](sensors.md).

1. Look for the three devices. You should see `ssc-gyro`, `ssc-magn` and `ssc-compass`.

       grep . /sys/bus/iio/devices/*/name 

2. Gyroscope. Turn the tablet while this runs. Ctrl+C ends it.

       watch -n0.2 cat /sys/bus/iio/devices/*/in_anglvel_?_input 

   You should see values near 0 at rest and up to a few rad/s while turning. A small constant offset is normal. Turning it flat on a table moves mostly z.

3. Magnetometer. Move the tablet in a few figure-8s first, without the cover.

       watch -n0.5 cat /sys/bus/iio/devices/*/in_magn_?_input 

   You should see values that change when you turn the tablet, together about 0.5 gauss (the calibrated field was 0.53 G on 2026-12-05).

4. Compass:

       sudo monitor-sensor --compass 

   You should see `Has compass` and a heading that follows the tablet, flat on a table. It is the direction the camera edge points. Compare with a phone. A fixed error of 90 or 180 degrees is a bug: report it. A random error: more figure-8s.

5. Nothing else changed: this must still report orientation and light.

       sudo monitor-sensor --accel --light 

If the compass is missing, read why iio-sensor-proxy refused it:

    journalctl -b -u iio-sensor-proxy 

"did not have data within 0.5s" means the first heading came too late. Restarting the service should help; report it.

    sudo systemctl restart iio-sensor-proxy 

Gyroscope and magnetometer stream all the time, at 10 Hz. To turn one off:

    sudo systemctl mask --now gts7xl-sensord-motion@gyro 

## What survives a crash (not run yet)

Known since 2026-12-26: the log survives a reset that the SoC makes by itself. Still open for a key reset. Before build 4 only the first seconds of a run were in it, because `gts7xl-hw` sets the console level to 1.

Save your work first: step 3 crashes the tablet on purpose.

1. Let all messages through. From build 4 on this is not needed (0587):

       sudo dmesg -n 8 

2. Write a line you will recognise:

       echo ramoops-test-1 | sudo tee /dev/kmsg 

3. End this boot in one of three ways, and do the whole test once for each: a normal restart, a key reset (hold Vol Down and Power), or this panic. The panic restarts by itself after 30 s.

       echo c | sudo tee /proc/sysrq-trigger 

4. After the start, look for the line:

       sudo grep -rl ramoops-test-1 /sys/fs/pstore /var/lib/systemd/pstore 

   A file name means the log survived. No output means it did not.
