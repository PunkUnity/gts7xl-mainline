# Notes on what this fork adds

Dated findings, newest first. JeyKul's notes are in [NOTES.md](../NOTES.md).

The patches named 0108 to 0200 here are 0508 to 0600 since 2026-12-30: add 400. 0107 kept its number. Before that day this fork stood on JeyKul's work of 2026-12-06, so some entries describe problems that JeyKul has solved since: sleep, the OLED supply, the fingerprint reader.

## 2026-12-30: two more resets with Metalstorm, and what build 7 does about it

Resets 6 and 7, both on build 5, both in DroidLoom: after 4 hours, 9 minutes after the GPU had hung in the game and was restarted (`hangcheck detected gpu lockup rb 0`), and after 64 minutes in the middle of a match, on battery, with no message at all. The power chip says the same every time: a warm reset by PS_HOLD, no undervoltage, no heat, no fault. It comes within seconds of the last log line. So the SoC's firmware resets the tablet. Waydroid is not the cause.

JeyKul's series has nothing for this. 0118 was the same kind of fault (memory that belongs to the ADSP was handed out), but v7.4 has that fix, so builds 1 to 6 had it too.

What was found wrong, and is different now:

- **The guard against stray device access was off.** `arm-smmu.disable_bypass=0` stands on the command line since the first bring-up commit (c40edf1), without a reason. A device that uses a stream nobody has set up then reaches memory directly, with its own addresses taken for physical ones. If that is memory of the firmware, the SoC resets. Samsung's kernel has the guard on (`static bool disable_bypass = true`), Linux has it on by default, and tarpediem's port runs this tablet with it on: storage, GPU, Wi-Fi, sound, Waydroid. It is on now. Such an access is stopped and named in the kernel log ("Blocked unknown Stream ID").
- **0586 did not work for the hypervisor's heap.** The boot loader adds its own node for it, `uh_heap_region`, 20 MB at 0xb0400000, without "no-map". It comes first, so our 24 MB were refused. The 20 MB were reserved but stayed mapped, the last 4 MB were ordinary memory. The 24 MB come from the running stock systems of two other tablets, so the 4 MB may well be free on this one. 0601 leaves the boot loader's region unmapped, whatever its size is, and stays away from the 4 MB.
- **Nobody asked the boot loader to write down the reason.** 0602 sets the mark that Samsung's kernel sets at its start. After the next reset `tools/crash-report.sh` shows the record in the partition "debug".

First start on the tablet on 2026-12-30: the guard is on and stopped nothing, both parts of the hypervisor's heap are unmapped. The only warnings are the known ones of the display clock and the boot protocol.

Not proven that one of them is the cause. What would show it: hours of the game without a reset, or a "Blocked unknown Stream" line where a reset would have been. If the tablet still resets, the record has to say who did it.

Still open: since build 6 the kernel drops the bus votes of the boot loader after 10 seconds (`fw_devlink.sync_state=timeout`), and 0533 asks for memory speed for the GPU. Another port saw resets when only the memory buses were fast. Not seen here: resets 1 to 7 happened with all buses at their maximum.

## 2026-12-30: onto JeyKul's newest version (build 6)

Until now this fork stood on JeyKul's work of 2026-12-06. Now it stands on 85df7df of 2026-12-29. Of our 93 patches two needed hands: 0580 (pwrkey: without JeyKul's `report_wake_press`, which is only in `linux-patches/android/` now) and 0582 (panel: our lock now also covers JeyKul's high brightness mode).

What JeyKul solved better, so ours is gone:

- Sleep. `fw_devlink.sync_state=timeout` was what kept the SoC awake. We had looked for it in the DSPs and in Wi-Fi. With 0106 to 0122: about 39 mA asleep with Wi-Fi off, measured by JeyKul. Our script that took Wi-Fi's PCIe link down and up again is no longer needed.
- The OLED's own supply stayed on with the screen dark, about 100 mA (0120).
- The dead USB-C mailbox while the tablet feeds a hub: the cause was the charger's current limit loop (0111). Our 0545 to 0559 treat other situations and stay.
- Fingerprint reader, USB 3, palm rejection for the pen.

What needs our settings: JeyKul's file still asks for the C binder, which v7.4 does not have, so Android apps need `config/gaming.config`.

Checked: all 210 patches apply in order, kernel and modules compile without a warning, the reserved memory in the device tree does not overlap. The sleep script and the search for the vendor partition ran against stand-ins. In QEMU, on a pretend tablet with this package manager and boot partition: installed over an older build, started without an error, binder there, and back again. QEMU has none of the tablet's own hardware, so screen, touch, sound, sleep and USB-C are open. Not run on a tablet yet.

## 2026-12-30: what is new in mainline, Perpetua and on the lists, for build 6

Looked at mainline after v7.4 (f69035c), msm-next, Perpetua's perpetua/v7.4 (bdc940b), and the linux-arm-msm, freedreno and linux-arm-kernel lists since about 2026-12-15. linux-next itself was not read. Nothing names the resets with Metalstorm. 0192 to 0200 are compiled, no kernel with them has run yet.

- 0192, mainline: memory reclaim gave pages away before the other cores had dropped their old view of them. With swap in zram an app could read old data.
- 0193, 0198, 0199: ioctls and mappings of drm/msm that must be refused. 0194: the pin count of the display's command buffer grew with every command.
- 0195, mainline: use after free when a Bluetooth LE connection times out. 0196: HID. 0197: FUSE readahead under load.
- **0200, ours, a gap in 0188.** A VM_BIND job that is killed before it ran dropped its references without the unmap, so pages could be freed while the GPU still had them mapped. Before 0188 they leaked instead. Found by comparing with Rob Clark's series 181721.

Not taken:

- 181721 patch 7 (map_fence): makes a VM unusable when an unmap overtakes its map. Still in review, and it could end apps that work today.
- The preemption fixes of a6xx: the A650 has no preemption in this driver.
- "Reset per-ring cur_ctx_seqno": a6xx_gpu.c does that already. "smp_mb() in set_preempt_state()": the same instructions on arm64.
- UART wake-up fixes: the Bluetooth UART has no wake-up interrupt in our device tree.
- Perpetua's GPU clock series (9e4938f, 4ab495d, b0028b1, cd24a30, 9139279) has no sign-offs. The first one describes a real bug in mainline: after 256 fences of a ring no deadline raises the GPU's clock any more. Worth a patch of our own, but only after the resets are solved, as it raises clocks.
- The iris series for SM8250 (end of a video, Alexandre Rapaille, v3): wait until it is merged.

## 2026-12-30: full memory looks like a freeze, and a game in DroidLoom that plays

**Memory.** Metalstorm in DroidLoom 75 (Denial) stopped the tablet for more than 17 minutes while it loaded. ssh did not answer. The log has no kernel or GPU error, only hundreds of "Under memory pressure" lines, and Denial's picture clock stood still for 103 s at a time.

- Cause, repeated in a virtual machine: Linux ends a program only when nothing can be freed any more. Until then everything waits. DroidLoom's `lmkd` never closes background apps, and the swap was half as large as the memory.
- Fix: the package `gts7xl-memory`, see [memory-guard](../memory-guard/README.md).
- On the tablet the same day: 28 Android programs are known to the kernel as background, 2.2 GB were available after Metalstorm had loaded, the tutorial and a full match ran with the controller. Nothing had to be closed. One afternoon, not a long test.
- MGLRU stays off. In 7.4 taking a control group away can hang with it (fixed after 7.4 by 9104a488e4d1).
- After a restart with the keys no crash log is left in pstore.

**A dead picture that is no freeze.** The controller's Start button in Metalstorm's hangar seemed to freeze the game. In Android's log the button is a normal `KEYCODE_BUTTON_START`, and in the same moment comes `moveTaskToBack` for the game: it was in the background and paused. Who asked for that is not in the log. DroidLoom does not tell its window that the app is gone, so the last picture stays and touches do nothing. `droidloomctl launch PACKAGE` brings the same game back.

**Still open:** the five resets with Metalstorm in Waydroid (seven since 2026-12-30, see there). They had no lack of memory. No reset in DroidLoom so far.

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
- KWin ignores that key on purpose (`DpmsInputEventFilter`), so the key alone lights nothing. `gts7xl-tapwake`, a user service, reads it and asks PowerDevil with its D-Bus method `wakeup`. Plasma stays as KDE ships it. See [tapwake/README.md](../tapwake/README.md).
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
