# Notes

Short dated findings, newest first. Status lives in README.md.
Open work is in TODO.md, longer pages are listed in docs/README.md.

Patch numbers: entries before 2026-12-06 use the numbers of their day. The move to v7.4-rc5 (2d50e2e) renumbered `linux-patches/`: 0068-0075 are now one lower, 0077-0083 two lower, 0085-0102 three lower. 0076 (UFS lane clocks) and 0084 (drm fence) were dropped. An entry that needs it has a line with today's numbers.

## 2026-12-26: build 5: the graphics lock-up, and the zap shader out of the kernel's memory

7.4.0-gts7xl-5 is build 4 plus 0188 to 0191. It starts in the virtual machine, not yet run on the tablet: that machine has no Adreno, so 0188 and 0189 can only be tested there.

**The screen stood still, the tablet answered over ssh.** Denial with Google's sign-in page in DroidLoom. The stacks of the blocked tasks show a circle:

- The app's RenderThread imports a dma-buf. It holds `object_name_lock` and the buffer's resv lock, and waits for the fence of a VM_BIND job.
- That job runs on the scheduler's workqueue and drops the last reference of an imported object. Freeing it needs the same resv lock.
- Everybody else who wants a GPU buffer waits for `object_name_lock`, deniald too.
- It ended when the app was killed: its wait can be interrupted.
- 0114 most likely opened the door on 2026-12-23: since then the job's fence is on unmapped objects too. Not proven, there was no run without it. No fix in drm/msm (msm-fixes, msm-next) or Perpetua.
- 0188: the job keeps its references, a workqueue of its own drops them. Wrong if the same stacks show up again with build 5.

**The tablet resets with Metalstorm. Cause still open.** Five times now, among them twice while it loaded, once after 9 minutes of play, once in the menus with the GPU held at 441.6 MHz. No oops, no hang, no GPU fault, no heat, no lack of memory in the log. So it is not the GPU's speed.

- Suspect 1: the zap shader. TrustZone owns its two pages after the load, but they were a dma_alloc'd buffer (seen at 0x11b548000) and stayed in the kernel's cacheable linear map. A speculative access there can reset the SoC. 0189 reserves them as no-map at boot. The log says "zap region at ..., reserved". The old way is still there for device trees without the region.
- Suspect 2, not changed: Cortex-A77 r1p0 erratum 1508412 with write-combined GPU buffers.
- Wrong about suspect 1 if it resets with "reserved" in the log.

**From others:** 0190, UFS: a clock gating that backs out left the clocks marked as off. 0191, iris: wait for the NoC before power off. Not taken: Perpetua's fence deadline fix, its patch has no sign-off.

**Setup, all found on the tablet:**

- `NoExtract` alone is not enough for the speaker firmware. An update of linux-firmware-cirrus deleted the file. `NoUpgrade` for the same path keeps it.
- KDE switched Bluetooth off at every start. bluedevil's `launchState=enable` in /etc/xdg/bluedevilglobalrc. Not confirmed after a restart yet.
- Denial 0.7.12 in touch mode showed only the wallpaper. `export DENIAL_NO_VULKAN=1` in /etc/denial/session.conf fixed it. See TABLET-GUIDE 11.4.

## 2026-12-26: Hestia: a normal package, and why it ran badly

- `tools/hestia-setup.sh` makes a pacman package of Hestia's nightly build and puts it into a repo of its own, a folder on the tablet. Updates come with `pacman -Syu`. The old AppImages and their menu entries are gone.
- KDE's menu kept the old name: its cache only looks at the date of the `applications` folders. Touching the folder and restarting plasmashell fixed it.
- First Descendant was unplayable: the stream ran at 2800x1752@60 with 294 Mbit/s asked for. 34 ms per picture instead of 16.7, 3563 pictures dropped in 228 s, 37 per second shown. The number is exactly what Hestia uses for PyroWave, so it was left over from trying that codec.
- **Each PC has settings of its own in Hestia, and they win over the main ones.** The main settings said 1080p all the time. They are behind the gear on the PC's page.
- Hestia prefers the home network and falls back to Tailscale when the PC does not answer there. It has no switch against that.
- X and Y were swapped with the 8BitDo Ultimate 2C over Bluetooth. The kernel's generic driver reports them by name, Hestia read them by position. Fix: Open-Pantheon/hestia pull request 234. Not a kernel matter: a swap in the kernel or in udev would break the emulators, which have it right.

## 2026-12-26: a controller that is on before Android starts

Android makes the file of an input device when the kernel reports it as new. For devices that are there already it asks through /sys, which is read-only in Waydroid, so a controller that was on before did not exist for Android. `tools/waydroid-controller.sh` adds a script to Waydroid's overlay that makes the missing files after Android's start, for game controllers only. Installed on the tablet, not confirmed there yet.

## 2026-12-26: build 4: double tap with the screen off, and an audit of the whole kernel

7.4.0-gts7xl-4 is build 3 plus 13 patches (185 in all, numbers up to 0187), five settings, and the small package `gts7xl-tapwake`. What was tested, and where, is at the end of this entry.

**Build 3 on the tablet.** It runs since 2026-12-25. Measured on 2026-12-26 after 17 h 41 min:

- Sleep works: 4 h 37 min, 33 min 37 s and 17 s, never stuck, Wi-Fi back every time after 6 s at most. No oops, no storage error, 0 times "Atomic commit failed: EBUSY" (0162 is right so far).
- Awake it uses 671 mA on average over 1.9 h. Sleep was not measured.
- Wakeup sources, times one stopped a sleep and events in all: power key 2 of 10, battery 1 of 5, RTC 0 of 33, direct charging 0 of 3. After every sleep PowerDevil lights the screen, except when the RTC or the network ended it.

**Double tap on a dark screen, tablet awake.** Found with one test on the tablet: four rounds of double taps, the panel dark for 10 s each.

- The controller in normal mode, panel dark: about 66 interrupts, 0 touches. Also after its register for the scan mode was read, and after its power was cycled.
- The controller in Samsung's low power mode: 3 interrupts, and the double tap is reported. This is what stock Android does as soon as the panel is off. Our driver did it only for system sleep (0173).
- 0175: the driver follows the panel (`drm_panel_follower`) and is in low power mode while the panel is off. 0176 names the panel in the device tree. A double tap is `KEY_WAKEUP`.
- KWin ignores that key on purpose (`DpmsInputEventFilter`), so the key alone lights nothing. `gts7xl-tapwake`, a user service, reads it and asks PowerDevil with its D-Bus method `wakeup`. Plasma stays as KDE ships it. See [tapwake/README.md](tapwake/README.md).
- On 2026-12-25 at 13:42 the tablet woke up with "double tap" and nobody had tapped. The controller did send the event. Why is not known. 0175 writes the 16 bytes of the event to the log, so the next one can be compared with a real one.

**The other fixes, each from a cause found in the source.**

- 0177: a red line about the WriteBooster at every runtime suspend of the storage (23 in a day). The Samsung chip does not have that attribute. It was never an error.
- 0178: the pen digitizer had no sleep support at all. A pen docked during sleep was not noticed and not charged.
- 0179: the cover's keyboard read from its bus before the bus was awake, over and over until it was.
- 0180: a press of the power key right at the start of a sleep could lose its release, and the key stayed "down".
- 0181: Power + Vol Up + Vol Down restarted without writing out the file systems. It does that first now, for 5 s at most.
- 0182: a display-on command that failed once left the screen black until the next off and on, and a brightness set at that moment could get lost.
- 0183 and 0184, from mainline: GPU protect range, display snapshot when memory is short.
- 0185: "Failed to set mailbox cmd 2 (status 1)", four times after every sleep. ALSA powers up widgets of one type in the order of their register, so the amplifier's DSP was told to resume before the amplifier was on, and firmware 0.0.1 does not answer then. Not known: whether the speakers were silent because of it.
- `RTC_HCTOSYS` off: logs began in 1970. The PMIC's clock counts from its own zero, the kernel copied that into the system clock, and `gts7xl-rtc-offset restore` put it right only later. The option is on by default and was not in our file.
- gts7xl-sleep writes to the journal what ended a sleep: `journalctl -t gts7xl-sleep`.

**The tablet resets while Metalstorm loads. Cause open.** Twice on 2026-12-26 in Waydroid, seconds after the game was started.

- No panic, no oops, no line of a hang. ramoops works across such a reset: it held the first 8 s of the run that died. Later messages were missing because `gts7xl-hw` sets the console level to 1.
- The power chip saw no undervoltage, no overheating and no watchdog of its own (PM8150, PON registers 0x8c0 to 0x8ca). The SoC asked for the reset itself.
- The controller had been switched on just before, both times. It is what a player does before a game, so that says little.
- 0186: Samsung's system keeps Linux away from 38 MB that were ordinary memory here: the start of XBL/AOP, the boot loader's debug and log areas, HDM, KASLR, TIMA, RKP and the hypervisor's heap. An access that the firmware does not allow can reset the SoC, and a big game uses every free page. That is a gap we can prove, not a proven cause: two writes of 8 GB filled the memory without a reset.
- 0187: ramoops gets every kernel message, also with console level 1. The screen stays quiet.
- `HARDLOCKUP_DETECTOR`, `ARM_SMMU_QCOM_DEBUG`, `WATCHDOG_SYSFS` and `WATCHDOG_PRETIMEOUT_GOV` are on. They name a stuck processor, a stuck memory unit of the GPU, and the last second before the hardware watchdog acts. All panic switches stay off.
- Looked at and not changed: the GPU's memory vote (0133) is the same as Samsung's. The secure GPU firmware lies in ordinary memory (0005), but a wrong change there can end in a restart loop.

**Explained, and harmless.**

- taint 512 and "DSI PLL(0) lock failed" at every start are one thing. `disp_cc_mdss_pclk0_clk_src` has CLK_OPS_PARENT_ENABLE and no parent until the DSI PHY registers its PLL. The clock framework then starts that PLL to move the clock, before the PHY has power. That fails, the failure is ignored, and the PLL is switched off once too often (clk.c:1259 and 1118). Nothing uses the display clock at that time.
- plasmashell ended with SIGABRT on 2026-12-25 at 14:40:39, inside Qt's event handling. Not a kernel fault, cause open.

**Looked at and left out.**

- Upstream ad98aa1f1184 (DSI PLL muxes) and a fix for taint 512: they belong together, one without the other can leave the panel dark, and there is nothing to gain today. Both come with 7.4.y or later.
- Upstream da435413e6 (display clocks at start): the problem does not exist here. Upstream 7026f9d394 (DSI command buffer): right, but it touches every command to the panel for a small leak. It comes with 7.4.y.
- A supply for the panel that only Samsung's kernel switches (TLMM 135): it would mean a cold start of the panel that has never been tried.
- Three upstream patches for the PLL of the amplifiers: not the cause of the mailbox line.
- Two interconnect providers (1700000 and 163d000) probably never reach sync_state, because the disabled crypto engine counts as a consumer that is still to come. Their votes from the bootloader may be part of the 164 mA in sleep. Not tried on the tablet, so not in this build. TODO.md, part 3.

**Tested.**

On a pretend tablet in QEMU, with this kernel and Arch Linux ARM:

- Installed over build 3, installed a second time, started, and taken back to build 3 with `install-kernel.sh back`. No oops, taint 0.
- A sudden reset with the console level at 1: afterwards `console-ramoops-0` held the kernel log to the end, also the two lines written just before the reset. On build 3 the tablet's log ended after its first 8 s.
- Three pretend double taps gave three calls of PowerDevil's `wakeup`, with a stand-in for PowerDevil.
- The hang detectors are on, and the panic switches of the kernel for hangs are 0.
- The device tree: no two reserved areas overlap.

Not tested, because only the tablet can show it: the start with the new memory map, everything about the touchscreen, the display, the pen, the cover, the GPU and the amplifiers, sleep, and if the resets with Metalstorm end. The way back is `sudo bash install-kernel.sh back`, or OrangeFox and `/data/boot/gts7xl/boot-prev.img`.

## 2026-12-25: build 3 put together: two display fixes, sleep, double tap to wake

(Runs on the tablet since the evening of this day, see 2026-12-26.) Nothing of 7.4.0-gts7xl-3 has run on the tablet. It was built, and installed and started on a pretend tablet in QEMU. It is build 2 plus 14 patches (172 in all, numbers up to 0174) and one setting. Still on v7.4: kernel.org has no v7.4.1 yet.

- 0161 (upstream) and 0162 (ours): see "what the desktop audit found" below. Whether 0162 ends KWin's EBUSY lines has to be counted.
- 0163, 0164, 0170: the PCIe port of the Wi-Fi. A resume without a link left the controller off but marked as on for the next sleep, and a config access to it can reset the SoC.
- 0165: the power key counts as a wakeup event. PowerDevil uses that to light the screen after a wake.
- 0166 and 0167: our 0075 goes and the upstream fix for the same clock comes. 0075 could deadlock: the PHY is a clock provider, and the clock framework resumes it with its prepare lock held. The price: with the screen off and the tablet awake the display clock keeps its votes, as in mainline. How much that uses is not measured (docs/suspend-drain.md).
- 0168 (iris, from mainline) and 0169 (UFS): for a failed resume and a failed link. 0169 also acts while the tablet is awake, but only after a link error.
- 0165 and 0169 were in linux-next on this day and not in mainline yet. The other five upstream patches are in mainline.
- 0161: a program that closes waits without a limit for its queued VM_BIND jobs. Its text names a second patch, "Destroy the VM_BIND entity when its queue is closed". That one is not in mainline, so a killed program is as open as in build 2.
- 0171 (cover), 0172 (touch after a failed power on), 0174 (direct charging stops before sleep, the tablet does not sleep if the chip does not confirm it): ours.
- 0173, ours: double tap to wake from system sleep, with the commands of Samsung's fts1ba90a driver. Off by default, and touch works without it. The switch is power/wakeup of the touchscreen, or `sleep-test.sh doubletap on`. Steps in docs/testing.md, "Build 3".
- `PM_DEBUG` gives /sys/power/pm_test. The hung task detector was already on in build 2, with its limit of 120 s, so a stuck screen should have left a line if a thread really hung in the kernel. None is on record from 2026-12-24.
- gts7xl-sleep (runs before and after sleep): the PCI rescan runs in the background, and the charge current goes to its safe value for the sleep. The kernel's installer brings this file along now, no package holds it. It goes in before the kernel, and `install-kernel.sh after` says if it is the right one. The old one is kept as /boot/gts7xl/gts7xl-sleep.before.
- Tools: sleep-test.sh (one step at a time, always with an alarm), and `freeze-report.sh user@tablet now` for a frozen picture. It replaces the long command of the entry of 2026-12-24.
- Built from a clean v7.4: 172 patches apply, no setting lost, no compiler warning, the same 1814 modules as build 2, boot image 32899072 bytes, device tree the same as in build 2.
- Pretend tablet: install over build 2, start, `install-kernel.sh after`: passed. Back to build 2 from the running build 3, and also right after the installation without a restart in between: passed. With the connection cut while the package was being written, the kernel and the new gts7xl-sleep were both in place.
- Sleep there: pm_test freezer, devices and platform, s2idle with the clock alarm (20 s, 3 times 15 s) and systemd's own suspend (120 s): 8 of 8 good, no kernel warning. The new gts7xl-sleep also ran on build 2 there, once with s2idle and once through systemd. sleep-test.sh had a made-up battery level, QEMU has no battery. All 1813 modules tried: 6 need hardware, tcrypt never stays loaded by design, no oops.
- QEMU has none of the tablet's chips. So not tested: every driver the 14 patches change, on its hardware. The logic of 0171 to 0174 ran on a PC against made up chips.
- Sleep stays masked until the tests in docs/testing.md have passed. The way back after installing is 7.4.0-gts7xl-2.

## 2026-12-25: our Waydroid 1.6.3-1.1 stopped Android from starting

- Seen: a black Waydroid window. Container and session RUNNING, no IP address, sys.boot_completed and init.svc.bootanim empty. After about 100 s the system server's watchdog killed it, waiting in SystemProperties.set (ctl.start of idmap2d).
- Cause, from the stack of Android's init on the host: openat() of a FIFO, waiting in wait_for_partner. Our patch mounted a tmpfs on /dev/input before Android started. Init looks for key devices early (init/keychords.cpp): if /dev/input is there, it watches it with inotify and opens every new node with a blocking open(). Waydroid's hwcomposer puts its input FIFOs there, so init waited on wl_tablet_events for good.
- Without the patch the folder does not exist at that moment, init gives up watching, and all is well. The init file in the overlay makes the folder in `on post-fs`, which is after init has looked. That is why it is fine.
- The official 1.6.3-1 is back. Android starts; touch, screen keyboard, controller together with touch, Play Store and a 3D game work, all after the systemd 263 update.
- Lesson: "the service starts" says nothing about Android. A Waydroid or DroidLoom package is tested when Android reports sys.boot_completed = 1. To find such a hang: /proc/<init>/stack and wchan on the host.
- DroidLoom 0.1.0-73.1 was checked again for the same trap in a virtual machine and in its source: it always mounts an empty read-only /dev/input, and init reached its normal idle wait. Without a GPU the machine did not get to the home screen.

## 2026-12-25: what the desktop audit found, read from source

Nothing in this entry ran on the tablet. Versions read: KWin, Plasma Mobile and plasma-keyboard 6.8.4 and KDE's branch Plasma/6.8 of 2026-12-23, our 7.4 kernel tree, the start script of Denial.

- "Atomic commit failed: EBUSY" of KWin (entry of 2026-11-04): there is a race in the kernel that can cause it. KWin puts its unused planes into every commit. The kernel tracks a plane without a CRTC with a fake commit, whose flip_done is only completed in drm_atomic_helper_commit_hw_done() (drm_atomic_helper.c:2764). msm sends the page flip event before that, in complete_commit(), and calls disable_commit() in between (msm_atomic.c:316-320). A next commit in that gap gets -EBUSY (drm_atomic_helper.c:2606-2612), and KWin drops the frame. Proven: the gap is in the code. Likely: it is our message. Only the tablet can show if the message goes away.
- Two patches for build 3: 0161 (upstream a2c546e13376, closing a GPU VM waits for its VM_BIND jobs) and 0162 (ours, no -EBUSY for a plane without a CRTC).
- Fixes in KDE's branch for 6.8.5, not in 6.8.4. KWin: transactions that get stuck with nested subsurfaces (bug 529709), colour test with all outputs (written for msm), full-screen primary plane at a modeset (528906), a deleted surface that is still used (529643), two quick resizes around the screen keyboard (459136). Plasma Mobile: the lock screen's notifications took touches meant for the PIN keypad, and the task switcher below.
- Only in KDE's master, not in the 6.8 branch: the screen keyboard that does not show at the first tap (a01586336e88), the keyboard at the wrong place after a rotation (4461ce9a3732), a second finger that turns a PIN digit into a swipe (f156027dd561).
- Decision: Plasma stays as KDE ships it. KDE's fixes come with its releases. A patch of our own only together with an offer to KDE. Two small ones for Plasma Mobile are prepared and not sent: a leak of every touch event over a SwipeArea, and the TypeErrors of the task switcher's left corner button.
- Denial starts its desktop shell unless `DENIAL_SHELL_PROFILE=mobile` is set, in /etc/denial/session.conf. The touch shell opens the screen keyboard by itself. Without a mode line for DSI-1 in its outputs.conf it takes 120 Hz; for first tests: `mode=DSI-1,2800,1752,60000`.

## 2026-12-24: the display froze, the system lived on

- The picture stood still while the rest of the system went on. Cause unknown. No capture of it is on record, so neither the kernel, KWin nor an app is shown to be at fault. No patch of ours is known to fix it.
- (Replaced on 2026-12-25 by `tools/freeze-report.sh user@tablet now`, use that.) If it comes back, do not restart. Run this over ssh first and touch the screen when it says so. It only reads. It prints the last log lines, so look through the output before you publish it.

```
sudo sh -c "date; uname -r; uptime; free -m; cat /proc/swaps /proc/pressure/memory /proc/pressure/io /proc/pressure/cpu; for p in \$(pgrep -x kwin_wayland) \$(pgrep -x plasma-keyboard) \$(pgrep -x plasmashell) \$(pgrep droidloom); do echo \"== \$p \$(cat /proc/\$p/comm)\"; grep -E \"State|VmRSS|VmSwap|Threads\" /proc/\$p/status; for t in /proc/\$p/task/*; do echo \"-- \$(cat \$t/comm) \$(cat \$t/wchan)\"; grep State \$t/status; cat \$t/stack; done; done; journalctl -b --no-pager -o short-precise -n 200; dmesg | tail -n 80; echo TOUCH THE SCREEN NOW; for i in 1 2; do echo \"== round \$i\"; date; grep -iE \"fts|touch|msm|dpu|gpu|dsi\" /proc/interrupts; cat /proc/pressure/memory; for f in /sys/kernel/debug/dri/[0-9]/debug/core_irq /sys/kernel/debug/dri/[0-9]/encoder*/status; do echo \"-- \$f\"; cat \$f; done; sleep 5; done; for i in 1 2; do for f in /sys/kernel/debug/dri/[0-9]/state; do echo \"== \$f \$i\"; cat \$f; done; sleep 3; done; echo END" 
```

- What it is for: which thread of KWin or the shell waits for what, whether memory or storage is short, whether touch, display and GPU interrupts still count, and whether the display state changes between two looks.

## 2026-12-24: Android runs on build 2, our own packages are installed

- Waydroid 1.6.3 with LineageOS 20 works on 7.4.0-gts7xl-2, with touch and a controller. So the Rust binder works with a real Android.
- Touch and controller together needed a file of our own. With `persist.waydroid.uevent true` and a controller that is already connected, Android's ueventd makes /dev/input as root. Waydroid's hwcomposer then cannot put its input pipes there, and touch is dead for the session. An init file in Waydroid's overlay folder (/var/lib/waydroid/overlay) gives the folder the right owner. Keep that file. (1.6.3-1.1 did the same from the host, and that broke the start: see 2026-12-25.)
- DroidLoom release 71 ran. Its screen keyboard never opened on KWin. Since version 2 of the text-input protocol, enabling a text field is not enough: KWin waits for a show_input_panel request, and DroidLoom never sent one. Found in the source of both (KWin's inputmethod.cpp:437 and 1024, DroidLoom's droidloom-wayland/src/text_input.rs); our fix sends it.
- Installed at 23:54: droidloom-runtime 0.1.0-73.1 (our 16 patches; image and gui stay the official 0.1.0-73) and waydroid 1.6.3-1.1 (our 6 patches). After it: no failed service, and waydroid-container starts, with "Session: STOPPED". No Android was started with either package, so touch, keyboard, memory and even the start of Android are untested with them.
- What the patches do, from their source and tests on a PC. DroidLoom: the keyboard request, Android apps in the background end when memory is short, a stop no longer waits behind a hung Android, a backup needs the administrator password. Waydroid: the owner of /dev/input, checks of who may start, stop and mount what, clean-up after a failed start.
- Waydroid's open issue 2438, read by title only: Android's shutdown can shut down a host file system. From the source it should matter only with f2fs. Do not use Waydroid with home on f2fs.

## 2026-12-24: small things on the running tablet

- 7.4.0-gts7xl-2 is the running kernel. The tests of "Build 2" in docs/testing.md are still open, among them screens over USB-C.
- Plasma Mobile's task switcher did not load with Qt 6.12. It is KDE's bug 529958, fixed for 6.8.5 (8e8ad172b10c). Fixed by hand here with the same one word: in TaskList.qml of kwin/mobiletaskswitcher, `setTaskOffsetValue(value: int, ...` became `setTaskOffsetValue(value, ...`. An update of plasma-mobile overwrites it: before 6.8.5 it has to be done again, from 6.8.5 on it is not needed.
- Update to systemd 263: systemd-userdbd failed while the update ran. After a restart it was fine, and no service failed.
- A 1 TB microSD card passed f3probe (real size, no fake), has ext4, and is mounted at /mnt/games with `nofail`, so the tablet starts without it too.
- Memory at the login screen: 1.67 GB used of 5.4 GiB.

## 2026-12-23: build 2 put together: binder, 10 fixes, screens over USB-C, controllers

Nothing of 7.4.0-gts7xl-2 has run on the tablet. It was built, and installed and started on a pretend tablet in QEMU. It is build 1 plus 40 patches (158 in all, numbers up to 0160) and 55 settings.

- 0121-0124 and Rust: binder, see the entry "binder is back" below.
- 0125-0128, from mainline: a clock that fails to start in the LPASS is an error now (0125; after that the microphone can stay off until a restart, before it could reset the tablet), false "ready" and "handover" signals of the three DSPs (0126, only if their firmware uses the restart acknowledge; nobody checked), two in the camera driver.
- 0129-0132, from denialwm/linux-perpetua: vblank counter frozen after screen off (0129), a hang when iris powers down (0130), 24-bit formats of the q6asm sound card that only give noise or near silence (0131, 0132; our sound uses 16 bit).
- 0133, ours: the GPU votes for memory speed. May gain nothing, because memory possibly runs at its boot speed all the time. Compare the same game scene for 15 minutes before and after; if it is slower afterwards, drop it.
- 0134, ours, after Perpetua: the bit clock of the four amps stays on until they are paused. It builds on 0103, which turns that clock off at shutdown. Probably ends the "Failed to set mailbox cmd 1" lines. Do not switch the mixer `PRIMARY_TDM_RX_0 Audio Mixer MultiMedia1` off while something plays: the clock then stays on and the ADSP awake until the speakers were used and closed once more. Nothing here does that.
- 0135-0137 (mainline) and 0140-0144 (ours): DisplayPort. A weak cable falls back to a lower rate, modes are checked against the link that was really trained, and AUX, controller and PHY start clean at each plug. A screen after a failed one no longer stays dark until a restart, in the simulation.
- 0145-0156, 0158-0160 (ours): USB-C. Lost and crossed requests are repeated, the firmware's queue is cleared on detach as stock does (opcode 0x70), a quick replug is noticed, a hub that is still in DP mode is used as it is, a screen found before the display driver listens is reported again. Details and switches: docs/usbc-dp-research.md, "Build 2".
- 0138, 0139 and 0157, from mainline: two for controllers and USB input devices, one for the Bluetooth driver.
- Settings: 51 in config/gaming.config (more controllers, wheels, headsets, keyboards, disc drives, MIDI, internet over a phone's cable) and 4 in gts7xl_defconfig (RUST, ANDROID_BINDER_IPC_RUST, USERFAULTFD, CPUSETS_V1). Eight keyboard drivers and SG are built in; the password screen and the installer cannot load modules. INPUT_FF_MEMLESS went from module to built in with them. Nothing that was on in build 1 is off now.
- Overlaps: the three sets touch no file in common, and no patch is there twice (no subject and no upstream commit appears two times in 0001-0160). Nine files are also touched by older patches, and each new patch was written on top of those: 0157 and 0119 are two different fixes in hci_qca, 0129 and 0118 two in dpu_crtc, 0133 adds the GPU's vote next to the CPUs' of 0104, 0135-0137 and 0141-0143 build on 0116 and 0117. 0142 changes the test that 0116 put into msm_dp_display_unprepare(): the link clocks decide now, not power_on. When a 7.4.y brings 0116 itself, 0142 has to go on top of it again.
- Proof of the series: all 158 patches apply in order with `git am` to a clean v7.4 (87b69755cfd3), by tools/build-kernel.sh itself. The tree is the same as a three-way merge of the branches the sets come from (git tree 5327d4835e37), and author, date and text of the 40 new commits are the same as on those branches.
- Left out: GPU deadline boost (heat, no gain measured), USB 3 and 4 lanes, HBR3 as default (`dp_max_link_rate` lets it be tried), Discover Identity while the tablet feeds the hub (jams the mailbox).
- Built with tools/build-kernel.sh on a PC, without a tablet: BUILD-PASSED, kernel 7.4.0-gts7xl-2. Image 64354816 -> 65419776 bytes, boot image 32555008 -> 32888832 of 71303168 (46 %), kernel package 53470664 -> 53997228 bytes. 1812 modules in the package, 44 new ones; ff-memless is built in now. 25 more built-in drivers: binder, sg, ff-memless and 22 HID ones. tools/check-boot-img.py passed. The log has the same 7 warnings as build 1 (6 double lines in gts7xl_defconfig, one blank line in a patch) and none from a compiler. No folder name of the PC is in the Image.
- Not a build from zero: 7 min 50 s on 4 cores, on top of the files of the binder kernel, which stood on those of build 1. All files the 36 newest patches change were compiled anew. A second run of the same source linked the kernel anew and gave a boot image 2048 bytes smaller; the numbers above are of that run, the modules were the same.
- Every line of config/gaming.config is in the final .config (the script checks that), and so is every line of gts7xl_defconfig but one: `CONFIG_HID_MAGICMOUSE=y`, which a later line of the same file sets to m. That was so in build 1.
- The bindgen step of build-kernel.sh was run with a home folder whose `.cargo/config.toml` names a compiler wrapper and a linker that do not exist, and with RUSTC_WRAPPER, RUSTFLAGS and CARGO_BUILD_* set to nonsense: bindgen 0.73.2 was made, nothing stayed in /var/tmp. The same settings stop a build below the home folder at once.
- Pretend tablet (QEMU with the tablet's partition numbers, an Arch Linux ARM root and ssh, started with whatever kernel is on its boot partition): the one command `build-kernel.sh <folder> user@tablet` built, copied and installed, INSTALL-PASSED. After the restart: 7.4.0-gts7xl-2, `install-kernel.sh after` ends with DONE, oops 0, taint 0, no failed service. `nodev binder` is in /proc/filesystems, binderfs mounts, and the binder test of the entry below passed for 40 s (78383 calls, 1516 programs killed in the middle, taint 0). Nine of the new modules load, /dev/sg0 is there. `install-kernel.sh back` said BACK-PASSED, and the next start ran the kernel from before.
- QEMU has none of the tablet's chips. So not tested: display, touch, sound, Wi-Fi, Bluetooth, GPU, USB-C, the DSPs, and with them almost everything the 36 newest patches change. Also not tested: a build from zero, a build on CachyOS, the GitHub workflow.
- On the tablet the way back after installing is 7.4.0-gts7xl-1 (`install-kernel.sh back`, or boot-prev.img in the recovery).
- Tests for the tablet: docs/testing.md, "Build 2". Android apps: docs/waydroid-droidloom.md, written from source and a virtual machine, not run.

## 2026-12-23: corrections to these notes

Read against this repository at 793486c. Nothing new was run on the tablet. The corrections are now where they belong: patch numbers in the entries below, README.md and docs/, old lines in docs/display.md, docs/sensors.md, docs/suspend-drain.md and TODO.md. The test for ramoops is in docs/testing.md. Left over:

- The working instructions in the repository root still describe v7.3, its module folder and the old build path. Right: v7.4, `config/linux.version` and tools/build-kernel.sh. Corrected on 2026-12-25.

## 2026-12-23: gaps found while rereading

- Long writes: run the 8 GB test (tools/ufs-watch.sh, steps in docs/testing.md) before a large install on a new kernel or device tree. The hang of 2026-12-22 looked like a storage fault. Clock scaling and dirty limits were the wrong track; it was gone with 0106. The cause is likely, not proven, see that entry. UFS VCC (2.960 V, stock 2.504 V) is the next thing to check if it comes back.
- A pacman run that was cut off can leave `db.lck` and half package entries. The lock stops every later install. A half entry stops every install of that package. tools/install-kernel.sh cleans them up for its own run. By hand: docs/TABLET-GUIDE.md, "pacman was cut off". In short: remove the lock only if no pacman runs. `pacman -Dk` names the broken entries ("description file is missing"). Reinstalling over such an entry fails. Move its folder out of /var/lib/pacman/local first, then install the package again with `--overwrite` for its files. Repaired this way on the tablet on 2026-12-22 (perf, ppsspp), there with the folder deleted; `pacman -Dk` was clean after. Moving it away was tried only on the PC, with a test package and an empty database.
- `DETECT_HUNG_TASK`, the softlockup detector and `WQ_WATCHDOG` are only in config/gaming.config. CI and tools/build-kernel.sh both merge it. gts7xl_defconfig alone sets none of them.
- rootfs/arch-setup.sh adds [gts7xl] with `SigLevel = Optional TrustAll` and sets no IgnorePkg. The kernel is locked only after tools/install-kernel.sh ran.
- gts7xl-firstboot looks for a logical partition by its plain name or with `_a`. Fine here. Do not reuse it on a device that can run from slot B.
- `CONFIG_CMDLINE` has no list of reasons. Known: panic=30 restarts 30 s after a panic, keep_bootcon keeps the early console, firmware_class.path avoids the -ELOOP of iris (see the Venus entry).

## 2026-12-23: in progress, no results yet

- A pacman source for our kernel builds is being prepared. The v7.4 kernel now on the tablet came from tools/build-kernel.sh.

## 2026-12-23: binder is back, in Rust (build 2)

- v7.4 has no C binder any more. gts7xl_defconfig now sets RUST, ANDROID_BINDER_IPC_RUST and ANDROID_BINDER_DEVICES="" (devices only through binderfs, as on v7.3). Nothing else was missing for Waydroid 1.6.3 or DroidLoom release 70. Added for speed: USERFAULTFD (the memory cleanup of Android 17 is compiled for it) and CPUSETS_V1 (DroidLoom keeps background apps on the small cores with it). Left out: NETFILTER_XT_TARGET_CHECKSUM (only Waydroid's iptables way needs it; Arch's package uses nftables).
- Tools, pinned in config/linux.version: kernel.org's LLVM 23.1.8 + Rust 1.100.1 file, the one it names for 7.4 (rustc, rust-src and libclang belong together there), and bindgen 0.73.2 from crates.io, made with that Rust. bindgen's own ready-made files stop at 0.71.1, which is broken with libclang 22 and newer. A PC needs no new package. About 1.4 GB more in the work folder.
- C stays with Arm GCC 14.2. The kernel's documentation calls GCC with Rust "very experimental" and recommends LLVM; it built without a compiler warning here. Not a build from zero: the C files that did not change came from the build of 7.4.0-gts7xl-1.
- 0121-0124 are fixes from char-misc-next, not in mainline yet (none of the 12146 commits up to 204d9a62039b fixes the driver): binder files may not be sent through binder (a leak that never ends), two leaks when memory is short, a check in the memory reclaim. They leave with the 7.4.y or 7.5 that has them. Not taken: d511f32baeb1 and 8ec3e496f047 (only when starting the driver fails), eae9eae240c6 (an error number), 2a61666d6d8a and 5813810278a1 (speed).
- Cost: Image 64354816 -> 65141248 bytes, boot image 32555008 -> 32786432 of 71303168.
- Tested in QEMU with this very Image: binderfs, six devices, protocol version 8, context manager, calls and answers up to 60000 bytes with checked contents, a file descriptor passed on, death notice, then 60 s with 6 callers, programs killed in the middle of a call, private binderfs mounts and memory taken back all the time. No warning, taint 0. The same for 180 s on a small kernel of the same source with lock checking, poisoned memory and a leak detector: nothing found.
- Not tested: anything on the tablet, Waydroid and DroidLoom themselves.
- Rust writes the source folder of its library into panic messages, so build-kernel.sh maps it to /rust; otherwise the PC's user name is in the kernel. build.yml got the same tools; its new step was run by itself, the whole workflow was not.
- The kernel's command line is fixed (CMDLINE_FORCE): for QEMU, replace that text in a copy of Image.

## 2026-12-23: v7.4 runs on the tablet

- 7.4.0-gts7xl-1 with 118 patches, built on the PC in 6.5 minutes, installed with tools/build-kernel.sh over a phone hotspot, started at the first try. install-kernel.sh after: oops 0, CmaTotal 32768 kB, slpi, cdsp and adsp running, 12 sensors, 4 amps with firmware, Wi-Fi up, Bluetooth active with uhid, no failed service. Way back: 7.4.0-rc5-gts7xl.
- 8 GB write test passed on it (tools/ufs-watch.sh, no stall, lowest free memory 72 MB, oops 0).
- taint 512 has a source now: clk.c:1259 and clk.c:1118 at 1.8 s, once per start. Trace: dsi_phy_driver_probe -> of_clk_add_hw_provider -> clk_core_reparent_orphans_nolock -> __clk_set_parent_after -> clk_core_disable. When the DSI PHY registers its PLL clocks, a display clock that waited for this parent is moved over and turned off once more than it was turned on. The picture works, so it is only a wrong count as far as we can see. Not the runtime suspend of 0075. Open: which clock, and why the count is 0.
- 0107 confirmed: the restart no longer hangs for half a minute.
- `pacman -Syu` passed (35 packages, mesa 26.3.3), kernel skipped by IgnorePkg. DisableSandbox is out of pacman.conf: downloads work with the sandbox, so Landlock does its job here too.
- tools/gaming-setup.sh passed: 2.7 GB compressed swap (lz4), ntsync, RetroArch and PPSSPP start with the Performance profile on battery.
- Not done yet: screen off and on 50 times.

## 2026-12-23: audit before building v7.4

- No v7.4.1 yet, and nothing for 7.4 in the stable queue. All 12146 commits between v7.4 and 204d9a62039b (2026-12-22) were filtered for fixes in code we compile, plus our 107 patches, the settings and the build scripts. Nothing blocks the build.
- Taken from mainline, authors kept, `[ Upstream commit ... ]` on top: 0110-0112 memory (a lockup in MGLRU, an endless loop and a needless wait when RAM is short), 0113 thermal (state 0 minus 1 became full throttling), 0114-0115 GPU VM_BIND, 0116-0117 DisplayPort with clocks off, 0118 display frame counter, 0119-0120 Bluetooth. They leave again with the 7.4.y or 7.5 that has them. None was seen failing on this tablet.
- MGLRU is built in but off. Its cgroup removal can livelock under cgroup_mutex while the parent is being reclaimed (9104a488e4d1); the fix needs 7.5's rework. Turning it off afterwards needs the same lock, so it is no rescue. Turn it on again when 7.4.y has the fix.
- 0075 enables a clock inside the DSI PHY's runtime callbacks, which upstream calls unsafe (5d803e181196 replaces it). No path that deadlocks was found here, and the replacement never ran on this tablet: swap it once 7.4 runs, then screen off and on 50 times.
- 0102 and 0104 are in mainline: drop them at 7.5. The merge window is open and the UFS, SCSI, ext4, clk, remoteproc and power supply pulls were not in yet: look again at 7.4.1 or 7.5-rc1.
- Not in this kernel: the iris patches for Hestia. The video clock during a stream has to be measured first (tools/stream-report.sh).

## 2026-12-23: Hestia streams, but stutters

- First stream from the PC over the home network: paired, picture up, the controller is connected. Wukong's benchmark ran for two minutes with visible stutter.
- Hestia's log: "decoder 317 ms behind: dropping 19 frames for a keyframe", 32 more lines like it, 57 keyframe requests, audio buffer dry 4 times. Frames were assembled within milliseconds, so the holdup is in decoding on the tablet, not in the network.
- Not known yet: which decoder was in use (iris through v4l2h264dec, or software), picture size and rate, clocks under load. Hestia feeds one frame and waits for its picture (100 ms limit), so every slow or missing picture delays the next ones.
- Report of that stream: v4l2h264dec, 2800x1752@60, 22.2 ms per picture against a budget of 16.7 ms, 61 pipeline reopens, no packet loss. Hestia reopens its pipeline after each dropped backlog and backs off its keyframe requests (to be fixed in the Hestia project).
- iris: the clock follows how fast input is queued, so a client that waits for each picture can hold it at 240 MHz; the bandwidth vote is fixed at 30 fps and drops when no input is pending. Same code in mainline and linux-next (2026-12-22). Not proven to be the cause of the 22 ms: each new pipeline runs its first second at 444 MHz, and the vendor driver counts four VPP pipes, which gives about 11 ms at 240 MHz. Read the mvs0 clock during a stream before patching.
- Next: tools/stream-report.sh on the tablet during a stream. The first stream's report is kept on the tablet: ~/.local/share/hestia-rs/reports/stream-20261223-050923.txt.

## 2026-12-23: no sound in Plasma Mobile, and a hang in its sound settings

- Two ways to lose the speakers, both seen in one tablet's journal. audio-up loaded the sinks into the first PulseAudio it found; with a login screen that is the greeter's, which ended at login. And PulseAudio crashed and came back without them. Only "Dummy Output" was left. gts7xl-sound (user service, bound to pulseaudio.service) replaces that part; tools/sound-fix.sh installs it on a running tablet. Confirmed by ear on an SM-T970: speaker-test left and right, and the volume sounds.
- The crash is a use after free in PulseAudio 17.0+r134: when bluetoothd stops (add-uhid.sh had restarted it), bluez5-util.c frees the native backend, and `pa_upower_backend_free()` in upower.c frees its data without `dbus_connection_remove_filter()`. The next battery percentage from UPower then runs filter_cb on freed memory. Backtrace and disassembly end in `pa_bluetooth_discovery_hook()` called from there; still so in upstream master. Every restart of bluetooth.service can do it until that is fixed.
- The hang: at 16:37:35 the output list changed from the dummy sink to `combined` (KDE's "simultaneous output", module-combine-sink with no real output behind it), at 16:37:51 kwin logged "The main thread was hanging temporarily!", the last line is from 16:38:01. No kernel error, and plasmashell still reacted at 16:37:58, so the desktop hung, not the kernel. That the combined sink is the cause is a guess from the order of events; to test: switch it on again with the speakers present and an SSH shell open.
- `cs35l41 11-0040/0043: Failed to set mailbox cmd 1 (status 0)` when the first stream closed: two of four amps did not take PAUSE. Open: do they play again after a reopen (log out and in)?

## 2026-12-23: move to Linux v7.4

- Rehearsed in QEMU with the real boot image, package and partition numbers (22 boot, 36 data): install, lost connection during the install, second run, restart, `back`, power cut while pacman was unpacking, repair by the next run, restart. tools/gaming-setup.sh: setup, undo, setup, restart. QEMU has none of the tablet's hardware: screen, touch, Wi-Fi, sound and sensors are still untested with this kernel.
- Landlock is on: without it pacman -Sy only works with DisableSandbox, which our installer sets. Sync and download in the sandbox work in QEMU.
- `config/linux.version` names the release, its commit and our build number; build.yml and tools/build-kernel.sh read it. 0081 is upstream (9fb0037607f8, 4fed2dfd842a), so is 0106 (c5e78d1c30a5). The other 104 patches apply unchanged; numbers keep their gaps.
- All changes from v7.4-rc5 to v7.4 were read against this tablet: nothing found that would stop it from starting or touch storage. Useful here: the fastrpc fixes for interrupted sensor calls, Bluetooth off/on, a lockup when a thread calls exec while another gets a signal.
- 0107: pca9468 dereferenced NULL in its shutdown callback at every restart and power-off (client data never set). From the code, not caught in a log: check that `systemctl poweroff` stays off and that a restart is about 30 s quicker.
- 0108: touch gives up at the first failed read after its reset, which HZ=1000 makes a little more likely. 0109: joydev made the sensor daemon's accelerometer js0. Neither seen on hardware.
- gaming.config leaves UCLAMP_TASK out: with it on, rt.c sends every realtime thread to the one core with full capacity, also when nobody uses uclamp.
- Bluetooth can fail after off and quickly on because the in-band sleep state survives power off (upstream 7e01671593, not in 7.4). Taken as 0119.
- After installing: 8 GB write test (MGLRU is built in but off, see the audit above), then screen off and on about 50 times (HZ=1000 shortens the short panel waits by up to 4 ms).

## 2026-12-22: Bluetooth LE controllers need UHID

- An 8BitDo Ultimate 2C pairs and connects over Bluetooth, but RetroArch and PPSSPP do not see it. CONFIG_UHID was never set. BlueZ 5.88 hands LE input devices to the kernel only through /dev/uhid (hog_accept fails without it); classic ones fall back to hidp. The S Pen is not an input-hog device, so it was not affected.
- tools/add-uhid.sh builds uhid.ko on the PC with the running kernel's own /proc/config.gz and loads it: no new boot image. In QEMU, with a small kernel of this tree: the module is byte-identical to one from a full build with UHID on, and a pretend LE pad (2dc8:301b) shows up as a gamepad with the button numbers of RetroArch's map. On the tablet (2026-12-23): the module loads, the controller appears as 2dc8:301b with its map and sends events, without pairing again.
- gts7xl_defconfig: UHID, HIDRAW, battery level, joydev, xpad and the PlayStation, Nintendo, Xbox, Steam and Logitech drivers, as in Arch Linux ARM's own kernel, plus RFCOMM and BNEP (open in TODO.md). HIDRAW is built in, so these come with the next kernel.
- RetroArch: touch in the menus is off by default on Linux (`menu_pointer_enable`) and Arch has no package with its controller maps. tools/retroarch-setup.sh sets both up.

## 2026-12-22: split vendor broke firmware, sensors and GPS copies

- On an SM-T970 whose stock super holds vendor in 8 extents, gts7xl-firstboot failed ("vendor is split into 8 pieces, not supported yet"), so no cs35l41 amp firmware; gts7xl-sensord-extract failed the same way, so no /vendor/etc/sensors. The SLPI also crash-loops on SNS_REG_INIT 0x62 there (220+ recoveries per boot); with the files in place it runs: 0 crashes, 12 sensors, monitor-sensor reports all 4 orientations. With the fix the amp firmware (4 loads, 0 errors), 51 vendor and 201 persist sensor files are in place on that tablet, and gnss-extract builds its root (32 files).
- Fix: `Part` in gts7xl-firstboot maps a logical partition read-only: one extent as a loop device as before, several as a read-only dm-linear table over super (dmsetup, CONFIG_BLK_DEV_DM=y). sensord-extract and gnss-extract use it. Nothing is copied or written to super.
- Same tablet: 4 GB writes hung for good after 1.2, 1.8 and 1.5 GB (3 of 3; 1 GB with fsync passed at ~620 MB/s); network stayed up. Nothing in `dmesg -w` for about a minute, but this kernel has no hung-task detector and ramoops had no record after the key reset. That does not show the RAM was lost: gts7xl-hw turns `ignore_loglevel` off and sets the console level to 1, which keeps later messages out of ramoops. Test: docs/testing.md. Clock scaling off and lower dirty limits made no difference. Gone with 0106, see below.

## 2026-12-22: ADSP remote heap was reusable CMA (0106)

- sm8250.dtsi in v7.4-rc5 declares adsp-rpc-remote-heap (8 MB) as `reusable`, and 7.4's fastrpc assigns all of it to the ADSP at probe. Page cache can land there once RAM fills, and the CPU then aborts on it. Fixed upstream in v7.4-rc7 (c5e78d1c30a5, `no-map`), backported as 0106. The DTB differs in that one property; Image and modules are unchanged.
- Tested on the SM-T970, boot image with only the DTB changed: two 8 GB writes passed (tools/ufs-watch.sh), free memory down to 69 and 77 MB, oops 0. CmaTotal 40960 -> 32768 kB. ADSP, CDSP and SLPI run, /dev/fastrpc-adsp is there.
- Not shown: the abort itself was never seen in a log, and the files from the split vendor fix also came in between the hangs and the passes. Going back to boot-before-0106.img and repeating the 4 GB write would settle it.
- The heap is handed over at probe since 9e47ad9c562e (in v7.4-rc5, not in v7.3), so the 7.3 builds did not have this.
- v7.4 (2026-12-20) has the fix, and 9fb0037607f8 there replaces 0081 (it keeps userspace_init_fs for Android's init). The other 104 patches apply to v7.4 with `git am`, unchanged. The device tree and the 39 patched files in our config compile. Not built in full, not booted.
- If it ever comes back: UFS VCC is next. KLUDG4UHDB-B2D1 (UFS 3.1) runs at 2.960 V, stock lowers 3.x devices to 2.504 V after detection.
- Taint 512 (a WARN) is set on every boot, before and after 0106; source: see 2026-12-23.

## 2026-12-06 later: suspend, apps side cleaned up, CX still not collapsing

- SLPI crash on resume fixed: the SLPI calls the sensor file service (`gts7xl-sensord-fs`, FastRPC reverse calls) during suspend; frozen, sensor_process crashed. gts7xl-sleep now stops it with the sensor streams. 60 s suspend: ADSP 62 s, SLPI 59.7 s, CDSP asleep, no crash; sensors come back.
- 10 min suspend with all three DSPs asleep the whole time: 27.5 mAh = 164 mA, aosd/cxsd/ddr 0. Stock One UI sleeps at 15-30 mA.
- Measuring: dmesg time and `sleep` stop in s2idle (sleeptest.sh now waits on suspend_stats/success).
- What Linux really asks for in s2idle (print inside rpmh_flush, tools/sleep-debug/rpmh-sus-debug.diff): cx.lvl=2, mx.lvl=2 left. Snapshots from notifiers ran before suspend_noirq and showed stale xo/cx/mmcx votes.
  * genpd keeps performance states through system suspend: UFS (runtime active) and camcc/dispcc (required-opps, no runtime PM) held CX/MMCX at 64. Patch 0105 drops/restores them in genpd_finish_suspend/resume.
  * rpmhpd votes CX at its enable corner (index 2, first level >= MIN_SVS) while the CX genpd is on, and CX stays on because gcc GDSCs (ufs_card, hlos1_vote_mmnoc_*) are pinned: gcc and gpucc never reach sync_state, blocked by `3d6a000.gmu` (msm uses the node without binding a driver). Same bug as portareos #505 (SM8550), fixed there with Akhil P Oommen's RFT "drm/msm: Attach a driver to GMU" (5 patches); with that plus PCIe/LPASS fixes they reached cxsd/aosd/ddr at 23 mA. Forcing genpd sync (tools/sleep-debug/gsync) here: sleep set fully empty (no xo/cx/mx/mmcx/BCM), but aosd/cxsd still 0. Next: real `printf 1 > .../state_synced` for gcc+gpucc (also releases bootloader clocks), then the GMU driver series.
- 0104 (from armada 0568): CPU DDR votes active-only. No change in counters on its own.
- Ruled out this round: QDSS clock off via QMP, volt_flr zero_temp off (cx/mx/ebi), XO clock buffers (lnbclk/rfclk/divclk) off in sleep (stock never votes them either), regulator sleep modes like stock (LPM): no drain change at 164 mA. ddr.lvl/qphy.lvl sleep 0 crashed in suspend (stock doesn't vote them).
- Stock regulators: most LDOs `qcom,init-mode LPM`, S8C retention; our DT has every rail HPM/PWM forever. Worth porting later (needs UFS supplies in DT first: vcc L17A, vccq L6A, vccq2 S4A).
- Rerun with the apps side clean (genpd fix + real `printf 1 > state_synced` for gcc and gpucc): aosd/cxsd/ddr still 0, drain unchanged (164 mA). Display RSC mode 2 on top (ported into msm_mdss runtime PM): entry/exit work, still 0, and on wake only half the panel came back: reverted. So the remaining holder is not the apps DRV and not the display RSC. Left: subsystems stock boots and we don't (IPA, SPSS, NPU, CVP, Venus), now testable since all three DSPs sleep.

## 2026-12-06: suspend, ADSP held awake by speaker playback

Numbers: 0075 and 0077 are now 0074 and 0075. 0101-0103 are right.

- Kernel 7.4.0-rc5-gts7xl-1. Sleep helpers (gts7xl-sleep hook, gts7xl-audio-sleep) were missing on this rootfs (image predates them): installed by hand, still aosd/cxsd/ddr 0. SLPI crashes on resume when the hook stops sensord (sensor_process fatal, auto-recovers).
- Bisected with audio-up disabled at boot (drop-in, removed again), qcom_stats adsp after each step, 10 s windows:
  * DSPs only, q6/apr modules, card, mixer routes: ADSP sleeps 100 %.
  * 1 s capture (hw:0,1, VA macro): ADSP sleeps again afterwards.
  * 1 s speaker playback (hw:0,0, MultiMedia1 -> PRIMARY_TDM_RX_0 -> cs35l41 x4): ADSP never sleeps again, until reboot. Same with the amps runtime-suspended, and with the card and q6 modules unloaded.
  * No IPC traffic to the ADSP afterwards (held, not woken). No LPASS clock in the clk tree held; VA macro/LPI votes drop correctly (clk_summary read earlier was stale).
- Tried: BE .shutdown that sets PRI_TDM_IBIT to 0 (same as Val Packett's "ASoC: qcom: sm8250: shut down MI2S/TDM AFE port clocks", v2 5/6, which fixes the same symptom on SM8350 MI2S). On our TDM path: no change. q6afe vote-handle fix (v2 1/6) is already in 7.4. Shutdown order is port stop -> clock off; command accepted.
- Kona firmware has no DSPPM (624) or sysmon (634) SMEM items, only 606/613 sleep stats (scratchpad dspstats.ko), so the SM8550 method (retroforge #46: sysmon sleep latency -> QSH BLE hub) doesn't apply; no qsh_ble in our ADSP/SLPI firmware.
- Stopping the ADSP via remoteproc with LPASS clients loaded hard-resets the tablet (same as retroforge's report).
- Others: pocknix (Retroid Pocket 5, SM8250) gets bi_tcxo to 0 with camcc + dsi_phy fixes (we have both as 0075/0077), still cxsd 0; their maintainer: "ADSP is the last thing keeping CX up on sm8250", nobody has full collapse on SM8250 yet. SM8550 needed LPI pinctrl pm_runtime_force_suspend across system sleep (lore 2026-11-12) for CX; port that too.
- Next: what stays on in the ADSP after TDM playback (LPAIF/TDM HW state, port slot-mapping/custom header params, cs35l41 TDM TX return lane); try playback through a different BE (MI2S) to tell TDM from RX in general; LPI force-suspend patch; SLPI (sensord streams keep it awake).
- 2026-12-06 kernel gts7xl-18 (CI run 47583986328, 0101-0103): ADSP now sleeps in suspend (~63 s of 60 s test, was 0). aosd/cxsd/ddr still 0. Next blocker: SLPI only 3.5 s asleep + sensor_process crash on resume (hook kills sensord). Fix: stop sensor streams cleanly before sleep, retest.

## 2026-12-05 night: Linux 7.4-rc5 through `pacman -Syu`

Numbers: this entry counts differently again. Its 0075 and 0083 are the dropped 0076 and 0084.

- Kernel branch `gts7xl-7.4` (src/linux, worktree src/linux-74): v7.4-rc5 + our series, 99 of 101 applied (0075 UFS lane clocks and 0083 drm fence BUG dropped: upstream fixed both), max77705 PASS2 conflict resolved to upstream, misc/Makefile context, plus one fix: s5k-tab pad ops take `struct v4l2_subdev_client_info` (v7.4 API). Built with the tablet's config + olddefconfig, LOCALVERSION -1 -> 7.4.0-rc5-gts7xl-1; initramfs = the flashed one with mods/ swapped for 7.4 Wi-Fi modules (scratch swapmods.sh, same selection as stage1/assemble.sh).
- module-repo.py: version_of handles rc (7.4.0-rc5-gts7xl-1 -> 7.4.0rc5.1-1; vercmp: 7.3.0-0 < 7.4.0rc5.1-1 < 7.4.0rc6.x < 7.4.0.x).
- Flow: the running 7.3 kernel packaged as linux-gts7xl 7.3.0-0 (dc3.img) and installed once with `pacman -S --overwrite` (hook: "already holds this kernel"); 7.4 package published to [gts7xl]; on the tablet `pacman -Syu` -> one package, hook wrote boot (read-back OK, previous in /boot/gts7xl/boot-prev.img = dc3), kept 7.3 modules; reboot -> 7.4.0-rc5-gts7xl-1.
- On 7.4: no failed units, no new kernel errors; DSI + DP, GPU, touch, pen, pogo keyboard/touchpad, Wi-Fi, BT + S Pen (docked, charging), speakers + stereo mic, sensord (accel/light/mag/gyro), 3 cameras capture, fuel gauge, Galaxy Companion. Not tested yet: direct charging (unplugged), suspend, HDMI picture.
- /usr/lib/modules/7.3.0-gts7xl.nov8 moved to /boot/gts7xl/modules-7.3.0-gts7xl.nov8 (the hook removes unowned module trees).
- Open: module-repo.py + linux-gts7xl.install + build.yml (CI) are still uncommitted; the CI path is not run. Decide whether the project base moves to 7.4 (then regenerate linux-patches from gts7xl-7.4).

## 2026-12-05 night: Galaxy Companion in the [gts7xl] repo

- galaxy-companion 1.0.1-2 (built from JeyKul/galaxy-companion `integration` with packaging/arch/PKGBUILD) added to the `modules` release by hand: repo-add on the downloaded gts7xl.db, package + db uploaded with --clobber. Tablet: `pacman -Si gts7xl/galaxy-companion` works; arch-setup installs it.
- CI regenerates gts7xl.db from scratch (tools/module-repo.py) and will drop it on the next run. The uncommitted module-repo.py/build.yml rework (kernel as linux-gts7xl package, per-run LOCALVERSION) is not mine to finish here: when it lands, have it repo-add the latest galaxy-companion package from github.com/JeyKul/galaxy-companion/releases.
- Device image: Samsung's public store resources.samsungosp.com/v1/products/<code>.json (no account/token) replaces the SCPM flow in PR #3.

## 2026-12-05 evening: automatic direct charging run, CV phase, Galaxy Companion

Numbers: 0100 is now 0097, 0101 is 0098, 0102 is 0099. Today's 0101 (2026-12-06) lowers the PPS voltage in CV, as suspected here, and passed on a real charge.

- First automatic run (UGREEN 100 W, APDO 6 3.3-11 V 3 A): started at 84 % on its own, PPS at the 10.48 V ceiling, charger in current limit at the 2.55 A target, ~4.0 A into the battery at 4.28 V (~17 W, was ~9 W), die 46 C, batt 29.5 C. PCA9468 IIN ADC under-reads (0.8 A shown, ~2 A real): the fuel-gauge cross-check regulates. Handed over at 4.30 V after 75 s (85 %): IR drop under 4 A.
- 0101: CV phase (target -100 mA/s while VBAT > 4.30 V, top-off 500 mA, hard stop 4.33 V). Run: CV from 4.30 V at 86 %, 85 -> 87 % in ~90 s at ~3 A, then "charge pump not active" without fault bits at target 2.15 A (MAX77705 took over, safe). Suspect: PPS kept at 10.48 V while its current limit drops (stock lowers the voltage in CV). 0102 logs STS_A-D and ta/vin/vbat at that stop: read it on the next run.
- 0100: GARAGE_STATUS (0xee) every 30 s, reply packet (0x0e, 0x06) -> pen_charging / pen_orientation (S9U names). Flashed out/dc3.img; pen_charging works from the dock state; no garage reply seen yet (orientation unknown, pen was undocked; check with dump=1 while docked).
- Galaxy Companion replaces gts7xl-spen and Pen Actions: profile gts7xlwifi with spen-dock + spen-remote (pen_docked, pen_ble_reset), its pairing service paired/connected the pen (battery 100, button actions, gestures). KDE front end (Kirigami, galaxy-companion-kde) and an Arch PKGBUILD in our fork (branches kde, gts7xl = upstream + PRs #2 #3 + kde); package installed on the tablet. Upstream CI (podman) passes on main, PR #2 and #3.

## 2026-12-05: built-in S Pen pairs (BLE)

Numbers: 0099 is now 0096.

- The 0xe8/0xe9 charge toggle never made the built-in pen advertise. Digitizer RESET (0xea, `ble_charge` 2) does: "SPEN NA", service 0xfd6c, Wacom address. Calling Pair() from the tablet times out and loops.
- Fix from the Tab S9 Ultra mainline port (agcarbajo/ubuntu-galaxy-tab-s9-ultra, scripts/probe-spen-pairing.py, samsung_wacom_w90xx.c): only Connect(); the pen starts pairing itself, a DisplayYesNo agent accepts. Paired as "SPEN 02 (A1DC)", button and air gestures work, battery 40.
- gts7xl-spen: RESET + KEEP_ON (0xec) only while no pen is bonded (RESET destroys a bond), adapter Pairable, agent accepts S Pens only. Clean test: no bond -> connected in 12 s.
- 0099 (flashed, out/dc2.img + out/dc2.dtb): pdct IRQ -> SW_PEN_INSERTED + pen_docked, charge work ENABLE+START, KEEP_ON after 1 s, KEEP_OFF on undock, pen_ble_reset (RESET only while docked); gts7xl-spen resets through it. Pen battery 40 -> 70 % on the rear. Was planned as: pdct = TLMM 7 (stock `wacom,pdct-gpio`, high when docked, verified), ENABLE+START, KEEP_ON after 1 s, GARAGE_STATUS (0xee) every 30 s, KEEP_OFF on undock; reset only when docked.

## 2026-12-05: magnetometer calibration

- No Samsung mag data in efs/sec_efs (FactoryApp/sensors empty). Persist registry: ak0991x fac_cal corr_mat (soft iron, applied in the DSP), fac_cal bias 0, sns_mag_cal_persist_s0c0 (gauss) from stock: accuracy 0.
- Raw field ~375 uT (hard iron). `mag_cal` (on-change, sns_cal_event msg 1022: packed bias field 1, status field 4) converged after ~16 s of figure-8s without the cover: bias (-123.5, 22.9, 329.4) uT, status 2, and the DSP wrote it back to the registry (accuracy 2).
- sensord: decodes msg 1022 (`--stream mag_cal` prints `cal ...`), new `--cal TYPE` enables the cal sensor on the same client (on-change enable, continuous answers error event 130) and subtracts its bias once status >= 1; accuracy = cal status. gts7xl-sensord-motion mag uses `--cal mag_cal`. ssc-magn now ~0.53 G.

## 2026-12-05: main mic (DMIC1) works

Numbers: 0098 is now 0095.

- VA DMIC MUX0 = DMIC0/1/2/3 all carry signal (mono, hw:0,1, Pulse source suspended). 700 Hz tone from the speakers (Goertzel): silence ~0-2, tone ~1000 on DMIC0, 1, 2 and 3. DMIC0 = DMIC1 and DMIC2 = DMIC3 nearly sample-identical: two mics on the two data lines (gpio7, gpio9). DMIC4/5 read 0 (gpio12/13 not muxed; stock gives DMIC5 MIC BIAS External2).
- 0098 drops the 1-channel VA fixup; audio-up routes DEC0 = DMIC1 (main, left), DEC1 = DMIC3 (sub, right), Pulse `mic` 2ch. Through Pulse with the tone: 3088 / 2962, silence 0 / 0. Module swapped live (no reboot).
- "Main mic reads zero" is outdated (likely fixed by input-enable on dmic01 data). Stereo needs the VA_CODEC_DMA_TX_0 1-channel fixup in sm8250.c lifted. Test script: scratch mictest.sh.

## 2026-12-05: direct charging in the kernel (0096, 0097)

Numbers: 0096 is now 0093, 0097 is 0094.

- 0096: max77705_usbc exports a PPS API (get/pps_apdo/pps_set/pps_stop/pps_active); debugfs `pps` uses it. 0097: `pca9468_charger` (module), DT node charger@57 with `samsung,usbc` and `samsung,fuel-gauge`. Loop = gts7xl-dc in the kernel: starts by itself on a PPS source when VBAT 3.5-4.20 V and batt 15-38 C, stops at 4.30 V (restart below 4.10 V), throttles at batt 38 C / die 85 C, stops at 42 C / 110 C, 3 faults per attach max, wakelock while running. IIN = max(ADC, fuel-gauge power / 95 %).
- sysfs: /sys/class/power_supply/pca9468-charger/{enable,state}.
- Built in a clean worktree src/linux-dc (HEAD + the two patches) with the tablet's /proc/config.gz and the initramfs extracted from the flashed boot (out/initramfs-20261205.cpio); DTB = running DTB (has a linux,cma node not in HEAD) + charger node (out/dc.dtb). Flashed out/dc.img; previous boot in backup/boot-history/boot-20261205-running.img. Boots, driver idle at 95 %. Loop not yet run (needs < ~80 %).
- 100 W charger: all PDOs at 3 A (60 W); 5 A needs an e-marked cable, tablet max 45 W anyway.

## 2026-12-02: direct charging (PCA9468 + PPS)

Numbers: 0094 is now 0091.

- Stock DT: `pca9468@57` on i2c-0 (same bus as the MAX77705), iin 2.55 A, ta-max-vol 10.5 V, ichg 6 A, 2:1 mode, fsw 3; `sec-direct-charger` with max77705 as main charger. Device ID 0x18 answers. Enable is the STANDBY_EN bit (the gpio173 in DT is parsed but unused by Samsung's driver).
- PPS in max77705_usbc (patch 0094): debugfs `pdos` and `pps`. Stock order: SET_PPS (0x3c) on at 5 V first, then APDO request (0x3a: pos, mV/20, mA/50); result 1 without it means "invalid APDO position". The 100 W charger offers APDO 6: 3.3-21 V 3 A.
- `rootfs/overlay/usr/local/sbin/gts7xl-dc` (userspace prototype, by hand): Samsung's preset (max(8.0 V, 2*VBAT+0.6 V), PPS current = input target) then raises the PPS voltage until the PCA9468 input current reaches the target; temperature throttles the target (batt 38 C, die 85 C), hard stop only on faults or 50/110 C; stops at VBAT 4.30 V for the MAX77705 to finish. Register access needs SMBus transfers (repeated start).
- Results: target 1.5 A held at 1.09 A input (charger current limit below the request); target 2.5 A: 2.06 A in, 4.1 A into the battery at 4.2 V (~17 W, was ~9 W on 9 V), die 45 C, limited by the then 9.78 V ceiling (about 1.2 V drop to the chip). Ceiling now 10.5 V like stock: not yet run, the charger dropped its APDO at the next renegotiation (multi-port charger?).
- Next: kernel PCA9468 driver + the loop in the kernel or charge-control, CV handover, automatic start on PPS chargers. gts7xl-gnss crash-loops every 5 s on the AOSP vendor (loop mounts in dmesg).

- 10.5 V ceiling, target 3 A, 61 % (VBAT 4.14-4.29 V): ~4.9 A into the battery (~21 W), die 48 C, batt 28.7 C, charger in current limit at its 3 A. The PCA9468 IIN ADC under-reads at this level (1.25 A shown, ~2.5 A real from battery power); in the 2.5 A run it matched. The controller must cross-check with the fuel gauge before this runs unattended.
- 45 W (stock max_charging_charge_power 0xafc8, dc_step_chg_val_iout 8 A at the battery) needs a PPS source of ~4.5 A: a 5 A e-marked cable and a charger whose APDO goes that high. This charger/cable offer 3 A on every PDO, so ~25 W is the ceiling here; MAX77705_PPS_MAX_MA (3 A) would need raising for more.
- Device image for the companion app (user's idea, agreed with its owner): Samsung Settings' DeviceImageManager (com.samsung.android.settings.deviceinfo.aboutphone.deviceimage) receives it from another app; SCPMAgent (com.samsung.android.scpm, user's pointer) is the source: SecSettings registers with it (app id s5d189ajvs, broadcast com.samsung.android.scpm.product.UPDATE.s5d189ajvs, ProductDataSet: modelName, image_url per resolution, saved as DeviceImage.png). SCPM's ProductApi calls the ODM/DOS endpoint /pki/v2/products/fetch-by-model-names-and-colors on a host from https://ers.samsungcloud.com/ers/v1/endpoints, which answers 400 'Invalid format - x-sc-app-id' without Samsung's client headers. Next: decompile SCPMAgent (jadx) for the headers and body.

## 2026-12-02 early: fingerprint, legacy load vs QTEE (continued)

- Stock libQSEEComAPI recorded in the chroot (`fingerprint/qsee-record.c`: fake /dev/qseecom + fake ION): version query (ioctl 10), loaded query (15), image from ION heap 19 (qseecom_ta_mem), LOAD_APP (7) with mdt_len 7464 / img_len 17994526 = .mdt + .b00-.b07 back to back (same as ours), sb 4198400 from heap 27 + SET_MEM_PARAM (8). No fallback when the load fails.
- qseecomd listener table: fs 0xa, time 0xb, gpcancel 0x1100, rpmb 0x2000, ssd 0x3000, secureui 0x4000, gpfs 0x7000, qisl 0x9000, spl 0xb000, ops 0xc000. Register = QSEE_OS svc 2 cmd 6 (fallback 1), args (id, BUF_RW sb, len); all ten register.
- Legacy APP_START: needs cmnlib64 first for 64-bit apps. With listeners registered, fingerpr (8.4 MB) reaches INCOMPLETE asking listener 0x2000 (RPMB). securefp (18 MB, VA span 0x112b000) always fails: SMC a0=-2, a1=-47; also with sensor power + SE7 clock, without QCOMTEE, with 13 MB of other apps loaded (space is not it). App region notify answers -8 (bootloader already did it).
- QTEE route: securefp loads; inline buffer cap is about 4 KB per direction (-95 above). Trimmed control commands pass, Prepare (cmd 1) answers 51 (size check), then the TA is defunct (-90). So it needs the full 2 MB buffers.
- securefp metadata `p=8:cc7528cf3f4089,82:6`, fingerpr `p=8:cc7528cf3e4089,82:6`: one extra privilege bit, likely what -47 is about. Strings: Goodix optics engine, OTP/calibration in RPMB, `sec_tzspi_open`.
Open: what TZ state makes the extra privilege grantable on Android (SPSS? another TA such as skeymast/tz_iccc loaded first?), or QTEE memory objects as the 2 MB request/response.

- (later) -47 on legacy APP_START is not about: listeners (all 10 registered), sensor power/SE7 clock, QUP wrapper 0 core clocks + qup ICC + CX (now held by samsung-gw9558-tz, wrapper 0 is disabled in the base dtsi so mainline never votes them), GPI mask (same 0x7ff as stock), load order (skeymast/authhat first), app region (notify answers -8: already set), physical address (0xe03.. and 0xb53..). esecomm (eSE, also secure SPI) fails the same way; sec_fr also gets -47 once cmnlib/cmnlib64 were loaded twice in one boot, so -47 is a generic load-stage failure. QSEE log buffer (APP_MGR cmd 6) registers but stays empty.
- Next idea: capture a stock boot (One UI / NERV on the downstream kernel) with /proc/tzdbg/qsee_log and qseecom debug to see securefp's load and any SMC we do not issue.

## 2026-12-01 night: fingerprint with Samsung's stock stack (in progress)

Goal: the stock T970 HAL (`fingerprint.default.so` -> `libbauthserver` -> `libbauthtzcommon`) unchanged, on Linux.
Done and working:
- Kernel `samsung-gw9558-tz` (drivers/misc): `/dev/goodix_fp` with Samsung's ioctls (power gpio117, reset gpio127, SE7 clock), `/sys/class/fingerprint/fingerprint/*`. DT node in the board dts. Tested power/reset/clock.
- QCOMTEE on SM8250 works: AppLoader UID 122 (QSEEComCompat) loads `securefp` (18 MB) and `sec_fr` from apnhlos with loadFromRegion (memory object must stay alive). Needs S9U's `qcomtee-use-tzmem-pool` + `qcomtee-bridge-large-objects` and CMA 256 MB (DT `linux,cma`, was 32 MB).
- Bionic chroot (`~/fp/root` on the tablet): linker/bionic from the NERV GSI runtime APEX, VNDK 30 from system_ext, stock vendor/lib64 from backup/super/vfs, `libc++` from system (drop VNDK's). apnhlos at `/vendor/firmware_mnt`, sec_efs (calibration `biometrics/meta`) ro at `/efs`.
- `repo/fingerprint`: `qseecom-shim.c` (bionic libQSEEComAPI.so, the 5 calls libbauthtzcommon imports), `fpqsee.c` (daemon, libqcomtee), `fp-hal.c` (drives the HAL from stdin). The stock HAL opens, loads securefp and sends commands 0x10, 0x0c, 0x01...
Blocker:
- The TA's commands are 2 MB request + 2 MB response (sb 4194624). QTEE answers -95 MAXDATA for inline buffers above a few KB, so the compat object path cannot carry them.
- Legacy SCM path (what Android used, physical addresses, no size limit): added `qcom_scm_qseecom_app_load()`/`_shutdown()` (QSEE_OS/APP_MGR cmd 1/2/7) and `/dev/gts7xl-qsee` (lookup, load, send, shutdown). cmnlib + cmnlib64 then sec_fr (5 MB), skeymast, authhat load and get app ids; 64-bit apps need cmnlib64 first. fingerpr (8.4 MB) and securefp (18 MB) fail with SMC -EINVAL at the same address where 5 MB loads work. QTEE-loaded apps are invisible to legacy lookup.
Next: why TZ refuses >5 MB legacy images (Android loads them from the qseecom_ta_mem ION heap, one SHM bridge over the whole region; try that exact setup), or QTEE memory objects for the 2 MB buffers.
Test build lives in src/linux-clean (not committed): qcomtee patches, MAX_INBOUND 16M, TZMEM min 64K, qcom_scm app load, gts7xl-qsee, gw9558 driver, CMA, debug WARN in i2c-qcom-geni.

## 2026-12-01: fresh Arch install, kernel to 0093, GNOME fixes

Numbers: 0093 is now 0090.

- Tablet had the CI kernel of 2026-11-08 (no CI kernel since). Built HEAD (0001-0093) locally like build.yml (`LOCALVERSION=` or the release gets a `+`), flashed with boot backup `/boot/gts7xl/boot-nov8.img`, old modules in `/usr/lib/modules/7.3.0-gts7xl.nov8`.
- Copying new modules over the old tree left 35 stale `.ko` for code now built in (`mdt_loader.ko`): modprobe Exec format error, no ADSP/SLPI/CDSP. Replace the tree, never merge.
- `vendor` is now the AOSP 17 build: firstboot only knew stock `firmware/cs35l40-*`, amps ran without protection firmware. Firstboot falls back to `firmware/cirrus/cs35l41-*` (fixed). GNSS still needs stock `bin/hw/gpsd`, missing on AOSP vendor: ship it via the AOSP proprietary dir or take it from `backup/` super.img.
- GNOME 51.1 brightness: `brightnessManager.js` keys monitors by EDID vendor/product/serial; the DSI panel has none, null breaks the GVariant, brightness never saved. Overlay with `?? ''` through `G_RESOURCE_OVERLAYS` (user drop-in, 51.1 only). Send upstream.
- GNOME auto-brightness drives the panel to 2047/2047 at 4-6 lux: turned off; light sensor scale/calibration to check.
- UPower reports a keyboard backlight with max 0 (none exists): gsd-power asserts.
- Suspend: old kernel showed `geni_i2c ... -13` floods on i2c-5 (touch) and i2c-9 (pogo) and pogo `header read failed: -6` after cover close; new kernel clean on rtcwake, cover close still to test. Debug WARN_ONCE in geni_i2c_xfer in the test build (src/linux-clean, not committed).

List: GNOME cover sleep, keyboard/touchpad after sleep, brightness, mics, magnetometer, DP over USB-C, fast charging (25 W PPS), Galaxy Companion profile + KDE frontend, fingerprint (stock TA and libs), GNSS on AOSP vendor.

## 2026-11-15: findings that stood only in TODO.md

Copied from the done items of TODO.md, last updated on this date. Most are older.

- Amps: four, on i2c11 at 0x40-0x43, 1.0 uH, 4100 mA, TDM slots FL0 FR1 RL2 RR3, positions confirmed by ear. Stock gain is Analog 17, Digital 817. Their firmware and tuning are in `/lib/firmware/cirrus`, the factory calibration comes from `sec_efs:/cirrus`.
- The amps fail to wake from hibernate with this firmware (`-ENOMSG`, then `-110`). That is why runtime PM and PulseAudio's idle suspend were turned off (rootfs/arch-setup.sh comments out module-suspend-on-idle).
- `alsa-restore` wrote saved values over the amp DSP controls at boot, which sounded bitcrushed. That is why rootfs/arch-setup.sh masks it. This, not the limiter, was the earlier bad sound.
- `linux-firmware-cirrus` overwrote the Samsung amp firmware: restored, and excluded with `NoExtract`.
- Limiter in front of the speakers: ZaMaximX2 at -6 dB first. It is not packaged for Arch ARM, so `swh-plugins` there, minimal distortion at full volume at -15 dB by ear. gts7xl-sound uses the swh limiter at -6 dB today.
- An S24 sink together with the equalizer sink made audio barely audible: S16 kept, equalizer sink removed.
- Cameras: front `s5k4ha`, ultrawide `s5k5e9`, both through `s5k-tab`. The low resolution sensor modes stop the zoomed preview. `gts7xl-webcam` gives the front camera as `/dev/video42` and runs only while something reads it.
- Closing the keyboard cover does not change `gpio157` or `gpio110`. (TODO.md said the same of the MCU's hall message. That is out of date: the driver reads the closing from it since 0062, see docs/keyboard-cover.md.)
- The fuel gauge's battery temperature of 27.1 C is fake. `batt_thm` is the real value.
- kmod ignores a hand-made `modules.dep`: run `depmod` after copying modules.
- Wi-Fi uses the tablet's real address from `efs`, so the IP stays the same.

## 2026-11-08: cover sleep and wake
- The Book Cover Keyboard sends POGO_ID_HALL packets: 3 = closed over the screen, 2 = open (folded behind also reads 2), 1 appears briefly while closing. The pogo driver reports SW_LID from them (patch 0062).
- gpio157 (stock flip-cover hall) never toggled with this cover. Its SW_LID node is gone (0063) because UPower follows only the first lid switch and so ignored the keyboard.
- Suspend aborted on dw9807 VCM (-ENXIO from writes to a runtime-suspended, unpowered lens). Fixed with pm_runtime_force_suspend/resume (0061).
- The pogo IRQ (gpio31, PDC 69) is a wakeup source while the keyboard is attached: opening the cover wakes the tablet.

## 2026-11-08: GNSS as a service, Waydroid kernel bits
- gnss/ builds gnss-hal and the libhardware_legacy stand-in for bionic with clang + lld, linked against generated stubs, so CI needs no Android files. Tested on the tablet: identical behaviour.
- gts7xl-gnss-extract builds /var/lib/gts7xl-gnss/root from super (vendor + system, runtime APEX payload) following DT_NEEDED from gpsd and the HAL: 33 files, 18 MB, 0.4 s. It refuses to rebuild while anything is mounted inside.
- gts7xl-gnss: Unix socket /run/gts7xl-gnss/nmea.sock (GeoClue `[network-nmea] nmea-socket`, conf.d drop-in). Starts gpsd + HAL on the first client, stops 15 s after the last; mirrors gpsd's power file onto TLMM 91 with gpioset. Verified: GeoClue connects, chip on/off. Indoors no fix in 45 s, so GeoClue used Wi-Fi/IP.
- GeoClue needs an agent for desktop apps: geoclue-demo-agent autostarts but needs libnotify (now installed).
- Kernel: ANDROID_BINDER_IPC + BINDERFS (devices via binderfs), PSI, nftables NAT/masq/compat as modules. binderfs mounts on #83.
- Overlay copies left /usr, /etc and others at 775 (checkout umask 002), hence pacman's "directory permissions differ" warnings; installers now clear go-w on overlay dirs.
- One-off boot hang on 2026-11-08 (kernel #82 + GNSS DT): no "Run /init", stalled after 1.9 s; the same image booted fine next time. Watch for repeats.

## 2026-11-08: video codec, power profiles, Waydroid network
- Venus: mainline drops qcom,sm8250-venus from venus when CONFIG_VIDEO_QCOM_IRIS is set, so qcom_iris drives it (venus bind gave a silent -ENODEV from driver matching). Firmware venus.mdt + .b00-.b10, .b19 from apnhlos (firstboot video()). First iris load gave -ELOOP for venus.b19 on every firmware path, and later loads were fine; seen right after swapping a debug venus module, so not reproduced. Watch after a clean boot.
- Waydroid had no internet: netd needs IP_MULTIPLE_TABLES, legacy xtables (NETFILTER_XTABLES_LEGACY + IP(6)_NF_IPTABLES_LEGACY for filter/mangle/raw), owner/mark/quota/... matches, NFLOG, XFRM_USER. Then it works at full speed.
- KDE's power profile switch: tuned-ppd + gts7xl-power. PowerDevil only looks for a PPD service at startup.
- The iris -ELOOP was real, also on a clean boot: iris loads its firmware inside open() of the video node, so the firmware lookups nest in the open's path walk and share its symlink budget (MAXSYMLINKS 40). Each of up to 4 search paths per segment crosses /lib -> usr/lib, so by venus.b19 the budget is gone. Fix: firmware_class.path=/usr/lib/firmware on the kernel command line, a direct path without a symlink. 1080p round trip clean afterwards, no -40.
- CDSP: patch 0066, firmware cdsp.* from apnhlos (firstboot video()); FASTRPC_IOCTL_INIT_ATTACH succeeds on /dev/fastrpc-cdsp.

## 2026-11-07: installer black screen, speakers, slow KDE start
- Installer black screen since the DP patches: msm waits for the DP controller, whose chain (QMP combo PHY, PS5169, gpio-sbu-mux, max77705_usbc, aux bridges) was missing from the installer's /mods. assemble.sh now ships it.
- Speakers missing on a fresh install: audio-up raced PulseAudio's start. It now retries each load.
- KDE splash 32 s: PulseAudio's bluez5 module starts GStreamer, and libgstvulkan's init hangs ~30 s early in boot (it's fast later). A pulseaudio drop-in whitelists core/base/good plugins with its own registry. Splash is now 5 s.
- gts7xl-spen retries Pair/Connect every 5 s and keeps LE discovery running while the pen isn't connected; a stale bond after a reinstall makes this loop forever. To do: pair only on dock or on request.

## 2026-11-04
- SLPI sensor bisect (configs and registry entries removed, 60-70 s per run): crash at t+10 s with every set except bridge_driver_0 + pah_8011 + veml3328 all removed (no crash, twice). Any two of those still crash. With all three gone: no crash but `--list` shows 0 sensors. Backup of the original registry and configs on the tablet: /var/lib/gts7xl-sensord-backup; restored afterwards.
- SLPI crash: not unused regulators (regulator_ignore_unused, crash unchanged). Coredump text: `sns_thread_manager.c:437: SEE Sensor exceeded processing time limit`, the thread watchdog; no sensor named in readable strings. Non-verbose --serve: crash unchanged. --list at t+4 s: SSC up (node 9 port 13), only `registry` listed, crash before t+8 s. Dump: research/sensord/slpi.core (local, 21 MB).
- sensord step 5: stock soc0 values read in TWRP (platform_subtype `strange`, subtype_id 2; served guesses were wrong, fixed in the serve dir). With writes allowed, temp.json renames succeed (49) and sns_reg_version is written, no sns_registry call seen. Same crash ~41 s in: EF:sensor_process UTMR_CLNT_1 0x107c sns_thread_ma; remoteproc recovered the SLPI.
- Panel mode 1 default, msm loads first: boot clean in log. sensord steps 1-4: tests pass, SLPI boots with the `&slpi` node (local commit, becomes 0043), trace: 59 vendor configs, 193 registry entries, soc0 and ssc_hw_rev read; denied writes to temp.json and sns_reg_version retried; sensor_process crashed about 41 s after start (EF:sensor_process UTMR_CLNT_1 sns_thread_ma). Trace in research/sensord (local).
- Panel handoff test, 5 boots (modes 1,1,2,2,0): all reach desktop, no DSI errors. Only boot 2 (mode 1) clean by eye; the others showed one glitch line at the start. Log: research/display/handoff-test.txt (local).
- Reviewed branches. `panel-handoff`: patches apply and build, installed for testing (backups in /var/lib/*.before-handoff), boot test pending. `sensord`: reads stock partitions read-only, implements the `sns_registry` interface hexagonrpcd lacked; untested. Both add a patch 0040: renumber on merge.
- CLAUDE.md added. Optional modules come from the `gts7xl` pacman repo (`modules-repo/`).

## 2026-11-04: SLPI crash fixed by sensor rail L8C
- Stock SSC has `sensor_vdd-supply = <&pm8150a_l8>` (1.8 V). Mainline had no ldo8 on pmic c.
- Added `vreg_l8c_1p8` always-on. Full registry + config set: no watchdog crash, SLPI stays running.
- `--list`: accel/gyro lsm6dso, mag ak0991x, gravity, rotv, game_rv, gyro_cal, mag_cal, amd, tilt. Light (veml3328) still missing.

## 2026-11-04: regulator_ignore_unused dropped
- Removed from CONFIG_CMDLINE. Wi-Fi, display, audio, 15 video nodes and 11 SLPI sensors still OK.

## 2026-11-04: rails L4C/L10A/L16A test
- Samsung overlay sets all three always-on. Added them; user saw something break, went to TWRP. Kernel log clean (irq 156 "nobody cared" is old). Reverted; DT kept at research/sensord/dts-rails-l4c-l10a-l16a.dts.
- gpio67 (stock proxy_int, no pull): no effect on veml3328. Reverted.
- Cause of the blank panel: the forced voltages. Readback (rpmh_read) of the bootloader's votes: L10A 2.96 V, L16A 2.704 V, L4C 1.808 V. Forcing 2.9 V/2.8 V blanks the panel. Without min/max the rails read "unknown" and regulator-output can't probe.
- Fix (0045): all three always-on at the bootloader voltages, HPM. Panel OK, no deferred probes, L8C on, SLPI stable, 12 sensors including ambient_light (veml3328_0). Still missing: the second veml3328 (bus 5), rgb, bridge_driver_0 (bus 7, 0x2a), device_orient.

## 2026-11-04: shutdown hang, auto-rotate, rail readback
- iio-sensor-proxy hung 90 s on stop: its own libssc driver (udev sets IIO_SENSOR_PROXY_TYPE=ssc-* on fastrpc-sdsp) waits for hexagonrpcd. 81-gts7xl-sensord-no-libssc.rules clears it; stop takes 28 ms.
- 71-gts7xl-sensord-start.rules was never installed on the tablet, so sensord never autostarted. Installed; fs + accel services start at boot.
- Auto-rotate: sensord --uinput -> iio-sensor-proxy input-accel; monitor-sensor reports all 4 orientations.
- kwin "Atomic commit failed: EBUSY" 2-22 per boot, only during startup/use, 0 when idle. Not the rails. Open.
- Readback of undefined rails (name-only nodes for L1/3/7/11/15/18A, L1/2/3/6/9/10/11C, +/- BOB): both boots had a dark panel, and SSH didn't answer on the second. Defining these nodes is not side-effect free. Dropped. DT kept at research/sensord/dts-readback-allrails.dts.

## 2026-11-04: trackpad test C (live SLPI vs stopped)
- 60 s each, finger moving, /dev/input/event5 SYN_REPORT gaps >150 ms (research/../gaps.py logic).
- Run 1: serving 2854 frames, 12 gaps, 8 s stalled (max 2.7 s) | stopped 721 frames, 43 gaps, 47 s stalled (max 5.4 s).
- Run 2 (reversed): stopped 1076 frames, 49 gaps, 42 s (max 5.7 s) | serving 2242 frames, 23 gaps, 31 s, but one gap was 22 s (~9 s without it).
- Supports cause 1 (MCU blocks on a silent SLPI) in both orders. Trackpad still stalls with the SLPI serving: bridge_driver_0 (bus 7, 0x2a, the likely lid-angle link) never probes. Next: get bridge_driver_0 up.

## 2026-11-04: light, rotation, tablet mode, trackpad axes
- Trackpad: raw x/y are already right (0046). The old rotation was wrong.
- Light: veml3328 reacts (8 to 3200 lux). kwin 6.8 uses iio-sensor-proxy ClaimLight. New ssc-light-bridge IIO device (0047) plus gts7xl-sensord-light service (stream -> in_illuminance_input every 0.5 s). monitor-sensor --light shows real values. Restart=always: at boot the SSC registers light late.
- Rotation: landscape with the camera on top reads +g on sensor X. ACCEL_MOUNT_MATRIX "0, 1, 0; -1, 0, 0; 0, 0, 1" gives normal.
- Tablet mode: SW_TABLET_MODE switch on the pogo driver (0048), = !conn, 2 s debounce. Detach -> 1, attach -> 0, tested.

## 2026-11-04: brightness floor, installer, docs
- 0% brightness nearly blanked the panel: 0049 maps 0..2047 onto min_brightness (64)..2047. User: 0% now fine.
- KWin learned autoBrightnessCurve [[0,1]] (0 lux -> 100%) and stuck at 100%. Fixed by editing it with sddm stopped (KWin rewrites on exit).
- Installer now builds and installs sensord (gcc only during the build), adds iio-sensor-proxy, enables gts7xl-sensord-setup (extract once + start the SLPI). Extractor defaults set to the tested strange/2/65536/r06.
- Docs: docs/sensors.md, docs/keyboard-cover.md, display.md brightness; README status rows updated.

## 2026-11-04: S Pen Pro reconnect loop
- Not Bluetooth instability. The pen's bond went stale: the pen answers its button characteristic (9ee7ba08-...) with ATT Insufficient Authorization, and the daemon retried Connect every 5 s ("Operation Not Authorized").
- SMP re-pairing alone isn't enough: the pen only authorizes the button service for a bond made in pairing mode (Pro: hold the button; built-in pen: charge toggle).
- gts7xl-spen now drops the bond after 3 auth failures, toggles the charger before pairing, and re-claims the default agent. User held the button: connected, battery 20%.

## 2026-11-04: pen calibration
- gts7xl-pen-calibrate (GTK4, 4 targets) fitted x -16..26732, y -5..16703 (was 0..26750 x 0..16700). Applied as /etc/udev/hwdb.d/61-gts7xl-pen.hwdb; needs python-cairo.
- 3x3 recalibration: x 4..26754, y 10..16705. Edge residuals up to ~9-13 px with mixed signs (bottom corners opposite in y, right edge mid -13 x): non-linear, an affine matrix does not help. Hover fixed (0050): 0x80 in range, 0x10 tip, 0x01 leave.

## 2026-11-04: bad DT in 0046 (fixed)
- My `git commit -a` for 0046 swept in the uncommitted readback rail nodes (rb_*), which leave the panel dark/green and stop regulators-0 probing (ldo14/ldo9 suppliers missing). Every DTB built from the tree since had them; my test images used a saved DTB, so it showed only when the usbc-dp test rebuilt the DTB. 0046 regenerated without the DT part.

## 2026-11-04: USB-C (branch usbc-dp)
- Plan, protocol and full results: docs/usbc-dp-research.md. Patches 0051-0053 on the usbc-dp branch only.
- Works: forced host DTB + OTG VBUS by hand: unpowered hubs, sticks, mouse at 480M.
- Type-C driver: first attach works (host + sink, charges through the hub); replug fails because IRQ 156 storms and gets disabled (pre-existing, every boot). Edge trigger loses mailbox replies (-110).
- Next: find the re-asserting CCIC source, base on the S8+ driver, add a mailbox lock with charge-control.
- Green panel once with the HDMI hub attached at boot; plug hubs in after boot until known.
