# Tablet guide: Galaxy Tab S7+ Wi-Fi (SM-T970) from stock to daily use

This guide takes a stock tablet to Arch Linux with a desktop, then to apps, games and updates. The last chapter goes back to Android.

It is only for the SM-T970, the Wi-Fi model, also called gts7xlwifi. Not for the SM-T975, SM-T976, SM-T978 or the smaller Tab S7.

**Read this before anything else**

- Chapter 4 erases the tablet. Twice. Everything on it is gone.
- The unlock in chapter 4 is the point of no return. It burns Samsung's Knox fuse. Samsung Pay, Samsung Pass and Secure Folder stop working for good, also if you go back to Samsung's software later. Samsung may refuse a repair under warranty.
- It is Linux or Android, not both.
- This is an experiment, not a finished product. You need a PC with Linux next to it.

**How to read it**

- Every command stands alone in its own block. Above it you see where to type it: on the PC, or on the tablet.
- Every command ends with a space. If copying drops the last character, nothing is lost.
- Run one command, compare it with "You should see", then go on. If it looks different, stop and read "If not".
- Commands for the PC work in bash and in fish.
- Words in <POINTED BRACKETS> are yours to replace, brackets included.
- "Tested" means it ran on our tablet. "Tested before v7.4" means it ran with an older kernel and nobody repeated it since. "Not tested" means exactly that.

Date of this guide: 23 December 2026. Kernel: Linux v7.4. What is tested here ran with 7.4.0-gts7xl-1. Newer kernels came since then. [testing.md](testing.md) says what was tested with which one, and the [front page](../README.md) has the short way to build and install the newest.

**Chapters**

1. What works and what doesn't
2. What you need
3. Get the files and prepare the tablet
4. Unlock (erases everything, no way back)
5. OrangeFox and the backup
6. Install Arch Linux
7. First start: password, Wi-Fi, sleep
8. ssh and Tailscale, from a PC or a phone
9. Build and install the kernel
10. Updates with pacman, and what is locked
11. Desktops: GNOME, Plasma Mobile, Denial
12. AUR with trizen
13. Apps
14. Games: settings, RetroArch, other emulators
15. Hestia: play your PC's games
16. SD card
17. Keyboard and docked mode
18. HDMI through a hub
19. Sound
20. When something goes wrong
21. Coming
22. Back to Android: LineageOS or Samsung
23. Credits and licences

## 1. What works and what doesn't

The full list with details is in [hardware.md](hardware.md). If this chapter and that list disagree, the list is right.

Works:

- Screen at 60 Hz, brightness, automatic brightness, touch
- S Pen: pressure, tilt, side button, Bluetooth button
- Book Cover Keyboard with trackpad
- Graphics: OpenGL and Vulkan. Video chip: H.264, HEVC, VP9
- 4 speakers, both microphones, digital USB-C headphones
- Wi-Fi, Bluetooth, GPS
- USB devices such as keyboards and sticks, at USB 2.0 speed
- Charging, and fast charging with a PPS charger (about 17 W)
- Rotation, light sensor, compass, cover open and close
- All 3 cameras for photos, and the flashlight
- microSD slot

Works in part:

- Sleep. It uses too much power, and our tablet locked up while asleep. Chapter 7 switches sleep off.
- HDMI. Only through a hub that has its own charger. See chapter 18.
- 120 Hz. The setting is there, but nobody confirmed it. Use 60 Hz.

Doesn't work:

- Fingerprint reader
- 45 W charging
- Android apps. 7.4.0-gts7xl-1 lacks the part they need. See chapter 21.

## 2. What you need

- The tablet, charged to at least 60 percent.
- A PC with Linux on an Intel or AMD processor. The package names here are for Arch Linux and its relatives.
- About 10 GB of free space on the PC. More if you also keep Samsung's own software.
- A good USB-C data cable, straight into the PC, not through a hub.
- A USB-C hub with a keyboard, or the keyboard cover. Not required, but it saves you if the on-screen keyboard is missing.
- 2 to 3 hours.

## 3. Get the files and prepare the tablet

Nothing is erased in this chapter.

### 3.1 The programs on the PC

On the PC:

```
sudo pacman -S --needed android-tools curl unzip 
```

You should see: the packages install, or "there is nothing to do".

If not: on another Linux, install the packages that contain adb, curl and unzip.

### 3.2 One folder for everything

On the PC:

```
mkdir -p ~/gts7xl-install 
```

You should see: nothing.

On the PC:

```
cd ~/gts7xl-install 
```

You should see: the folder name in your prompt. Stay in this folder until chapter 7. After you open a new terminal, run this command again.

### 3.3 samloader, the program that writes to the tablet

On the PC:

```
curl -fL -o samloader.zip https://github.com/topjohnwu/samloader-rs/releases/download/3.0.0/samloader-v3.0.0-linux-x86_64.zip 
```

You should see: a progress line that ends at 100.

On the PC:

```
unzip samloader.zip 
```

You should see: "inflating: samloader".

On the PC:

```
chmod +x samloader 
```

You should see: nothing.

On the PC:

```
./samloader --version 
```

You should see: samloader 3.0.0

### 3.4 vbmeta.img, from LineageOS

This small file tells the tablet to stop refusing software that isn't Samsung's.

On the PC:

```
curl -fL -o vbmeta.img https://mirrorbits.lineageos.org/full/gts7xlwifi/20261217/vbmeta.img 
```

On the PC:

```
sha256sum vbmeta.img 
```

You should see this number:

97457df630fc407e206093d06303c0371be05f7f858e840d514652e6ecc3fdec

If the download says 404: LineageOS deletes old builds. Open https://download.lineageos.org/devices/gts7xlwifi and take vbmeta.img from the newest build. Its number is different. Compare it with the number shown on that page.

### 3.5 OrangeFox, the recovery

A recovery is a small system for installing and repairing.

On the PC:

```
curl -fL -o orangefox.img https://github.com/Gursu-Bilisim/gts7xlwifi-orangefox/releases/download/v2026.11.09/OrangeFox-gts7xlwifi-v2026.11.09-los24.img 
```

On the PC:

```
sha256sum orangefox.img 
```

You should see this number:

01bcb8018be7eccf9a44f2552e94416139af002dafec36a66137a3d63445c67d

If not: delete the file and download it again.

### 3.6 Arch Linux for the tablet

This is JeyKul's public package, 1.6 GB. It contains GNOME.

On the PC:

```
curl -fL -C - -o arch.zip https://github.com/JeyKul/gts7xl-mainline/releases/download/installer-47583986328/gts7xlwifi-arch-twrp.zip 
```

You should see: a progress line. If the download stops, run the same command again. It goes on where it stopped.

On the PC:

```
sha256sum arch.zip 
```

You should see this number:

90e63ef8cb553205cfb36787bc4db4ad53c45ab265572178a84ddb84ad8bb414

Two honest notes about this package:

- Its maker says this published build was not tested from start to end. Our tablet was installed with a package we built ourselves from the same scripts. So the steps are tested, this exact file is not.
- It holds an older kernel, 7.4.0-rc5. On our tablet a kernel of that version could hang during large writes, above about 1.2 GB. So don't download or copy anything big until chapter 9 is done.

There may be a newer package at https://github.com/JeyKul/gts7xl-mainline/releases. The numbers in this guide are only right for this one.

### 3.7 Prepare the tablet

On the tablet, in Samsung's Android:

1. Copy everything you want to keep to another device.
2. Open Settings, Software update. Install what it offers, until nothing is left. The last official version is Android 13.
3. Open Settings, Accounts and backup, Manage accounts. Remove every Google account and the Samsung account. If you skip this, the tablet can lock you out after the wipe.
4. Open Settings, About tablet, Software information. Tap "Build number" 7 times. Now there is a menu "Developer options" at the end of Settings.
5. Connect to Wi-Fi.
6. In Developer options, switch on "OEM unlocking".
7. In Developer options, switch on "USB debugging".

If "OEM unlocking" is missing: check Wi-Fi and the automatic date, wait a while, and look again. Without it you can't go on.

Plug the tablet into the PC. The tablet asks if it may trust this computer. Tap Allow.

On the PC:

```
adb -d shell getprop ro.product.model 
```

You should see: SM-T970

If you see anything else, stop. This guide is not for that tablet. If you see "unauthorized", look at the tablet and tap Allow.

### 3.8 Samsung's own software, for the way back

Not required, but wise. It is about 6 GB.

On the PC:

```
adb -d shell getprop ro.csc.sales_code 
```

You should see: 3 letters. That is your region.

On the PC, with your 3 letters:

```
./samloader download -m SM-T970 -r <REGION> -d stock 
```

You should see: a progress line, then a folder named stock. In it are files that start with BL_, AP_, CSC_ and HOME_CSC_, perhaps also CP_. Keep the folder.

## 4. Unlock (erases everything, no way back)

This is the point of no return. After step 4.1 the Knox fuse is burned for good.

### 4.1 Unlock the bootloader. First wipe

On the tablet:

1. Switch it off. Wait until the screen is black.
2. Plug it into the PC.
3. Hold Volume Up, Volume Down and Power together until a teal screen with a warning appears. Let go.
4. If that doesn't work: unplug the cable. Hold only Volume Up and Volume Down, and plug the cable in while you hold them.
5. The screen says which button does what. Hold Volume Up long for "Device unlock mode".
6. Read the question. Confirm with Volume Up.

You should see: the tablet erases itself and restarts. This takes a few minutes. It ends at Samsung's welcome screen.

From now on every start shows a warning that the bootloader is unlocked. That is normal and stays.

Then, on the tablet:

1. Go through the set-up. Skip everything you can. Add no account. Do connect to Wi-Fi.
2. Switch Developer options on again: tap "Build number" 7 times.
3. Look at "OEM unlocking". It must still be on. It may be grey.

If it is off or missing, stop. Wait with Wi-Fi on until it is back.

**Remember for later:** on the teal screen, a long press of Volume Up now offers to lock the tablet again. Never do that with Linux on it. It may not start any more. A short press means "Continue".

### 4.2 Write vbmeta.img. Second wipe

On the tablet:

1. Switch it off.
2. Open the teal screen as in 4.1.
3. Press Volume Up short, for "Continue".

You should see: "Downloading... Do not turn off target". This is download mode.

On the PC:

```
./samloader detect 
```

You should see: "Device detected (Download mode)".

If you see an error about permission, run this once on the PC, then try again:

```
sudo ./samloader fix-usb 
```

If the PC sees nothing: replug the cable, or use another port.

On the PC:

```
./samloader flash --partition VBMETA vbmeta.img 
```

You should see: progress, then the tablet restarts.

If the tablet says "Only official released binaries are allowed to be flashed": the unlock didn't work. Go back to 4.1.

This is the only time in this guide that you write to vbmeta yourself, and only with this official file. See the list of forbidden partitions in chapter 20.

Now the tablet asks for a factory reset. That is expected. On the tablet:

1. Do the factory reset it asks for. If touch doesn't work there, Volume Up and Down move, Power chooses.
2. Go through the set-up again. Skip everything, connect to Wi-Fi.
3. Switch on Developer options and "USB debugging" again.
4. Plug it into the PC and tap Allow.

## 5. OrangeFox and the backup

### 5.1 Write OrangeFox

Read all of 5.1 first. The buttons need good timing.

On the tablet: switch it off, open the teal screen, press Volume Up short. You are in download mode again.

On the PC:

```
./samloader flash --partition RECOVERY orangefox.img --no-reboot 
```

You should see: progress on the PC and a bar on the tablet. Afterwards the tablet still says "Downloading". That is right, it is done.

On the tablet, with the cable still in:

1. Hold Volume Down and Power until the screen turns black, about 8 to 10 seconds. Let go.
2. At once hold Volume Up and Power, until you see the OrangeFox logo.

If Android starts instead: that happened to us too, and OrangeFox was still there. Wait until Android is up, then on the PC:

```
adb -d reboot recovery 
```

If you then see a recovery without the fox, Samsung put its own back. Do 5.1 again.

If OrangeFox asks for a password: tap Cancel. If the screen stays dark: press Power once. Red lines about /data are fine for now.

On the PC:

```
adb -d shell getprop ro.product.device 
```

You should see: gts7xlwifi

If the PC finds no device: replug the cable, turn the plug around, or use another port. We needed that after a restart of OrangeFox.

### 5.2 Back up the parts nobody can replace

These partitions hold the calibration of your own tablet: Wi-Fi, speakers, sensors. No download brings them back. Do this now, before Linux is on the tablet.

On the PC:

```
mkdir -p ~/gts7xl-backup 
```

Then these seven commands on the PC, one after the other:

```
adb -d pull /dev/block/by-name/efs ~/gts7xl-backup/efs.img 
```

```
adb -d pull /dev/block/by-name/sec_efs ~/gts7xl-backup/sec_efs.img 
```

```
adb -d pull /dev/block/by-name/persist ~/gts7xl-backup/persist.img 
```

```
adb -d pull /dev/block/by-name/boot ~/gts7xl-backup/boot.img 
```

```
adb -d pull /dev/block/by-name/dtbo ~/gts7xl-backup/dtbo.img 
```

```
adb -d pull /dev/block/by-name/param ~/gts7xl-backup/param.img 
```

```
adb -d pull /dev/block/by-name/cache ~/gts7xl-backup/cache.img 
```

You should see after each: "1 file pulled". The first six are tested. cache is only needed for the way back to Android, and that command is not tested.

On the PC:

```
ls -l ~/gts7xl-backup 
```

You should see these sizes. efs and sec_efs: 20971520. persist: 33554432. boot: 71303168. dtbo and param: 10485760. No file may have the size 0.

Copy the folder to a second place, such as a USB stick. Never share these files. They contain the identity of your tablet.

## 6. Install Arch Linux

This erases Android's data area. Samsung's other partitions stay.

### 6.1 Format the data area

On the PC, with the tablet in OrangeFox:

```
adb -d shell twrp format data 
```

You should see on the tablet: it formats Data and finishes.

If not: on the tablet, find Wipe, Format Data, type yes.

On the tablet: open OrangeFox's reboot menu and choose Recovery. OrangeFox starts again. Replug the cable if the PC doesn't see it.

### 6.2 Change it to ext4

OrangeFox makes a kind of storage that this Linux may not open. ext4 is the tested kind.

On the tablet, in OrangeFox:

1. Tap Menu, then Partition Editor.
2. Tick Data, and only Data. The list also shows other partitions. Leave them alone.
3. Tap Change FS.
4. Tap EXT4.
5. Swipe to confirm, and wait until it is done.
6. Restart into Recovery once more.

On the PC:

```
adb -d shell grep /data /proc/mounts 
```

You should see: a line with "/data ext4".

If it says f2fs: do 6.2 again. If there is no line: restart OrangeFox once more.

On the PC:

```
adb -d shell df -h /data 
```

You should see: a size of a bit over 100G on a tablet with 128 GB.

On the PC:

```
adb -d shell ls /data/media 
```

You should see: "No such file", or a list without a folder named 0. "Fox" is fine.

If there is a folder named 0: do 6.1 and 6.2 again. The installer refuses to run while it exists.

### 6.3 Copy the package

On the PC:

```
adb -d push arch.zip /data/arch.zip 
```

You should see: "1 file pushed", and 1583391550 bytes.

On the PC:

```
adb -d shell sha256sum /data/arch.zip 
```

You should see the same number as in 3.6. If not, copy it again.

### 6.4 Install

On the PC:

```
adb -d shell twrp install /data/arch.zip 
```

You should see on the tablet, over several minutes:

- "Installing Arch Linux, this takes a few minutes"
- "Writing boot image"
- "Done. Reboot to system."

Don't touch the cable while it runs. Don't restart yet.

If it says ERROR:

- "this is for the Tab S7+ Wi-Fi": wrong tablet. Stop.
- "/data is not mounted" or "/data still holds Android data": do 6.1 and 6.2 again.
- "need 12 GB free": do 6.1 and 6.2 again.
- "could not unpack" or "could not write": don't restart. Copy the package again (6.3), then install again.

### 6.5 Check before you restart

The installer doesn't check its own work. These commands do.

On the PC:

```
adb -d shell "head -c 31369216 /dev/block/by-name/boot | sha256sum" && echo CHECKED 
```

You should see this number, then CHECKED:

e1212786c00aa33088589f5c12fecc2f8d585ece8e0e228ed6f07b53541fdad0

On the PC:

```
adb -d shell "head -c 4096 /dev/block/by-name/dtbo | sha256sum" && echo CHECKED 
```

You should see this number, then CHECKED:

ad7facb2586fc6e966c004d7d1d16b024f5805ff7cb47c7a85dabd8b48892ca7

On the PC:

```
adb -d shell "head -c 1 /dev/block/by-name/param | od -An -tx1" && echo CHECKED 
```

You should see: 00, then CHECKED.

If the first or second number is different, don't restart. Install again (6.4).

If the third one is not 00, don't restart. Clear it with the first command in chapter 20, "It always starts OrangeFox". Then check again.

Remove the package. On the PC:

```
adb -d shell rm /data/arch.zip 
```

Start Linux. On the PC:

```
adb -d reboot 
```

## 7. First start: password, Wi-Fi, sleep

### 7.1 The first start

You should see: Samsung's logo and the unlock warning. Then the screen may stay black for a while. The first start copies firmware from your tablet's own partitions, so it is slower than later ones. Give it 10 minutes.

Then the GNOME desktop opens by itself. If you see a login screen: the user is user, the password is user.

If you see no keyboard on the login screen: tap the accessibility button at the top and switch on "Screen Keyboard".

If the tablet goes back to OrangeFox, or stays black for more than 10 minutes: see chapter 20.

The clock is wrong until Wi-Fi is connected.

**Never tap "Reinstall system" in the app list.** It erases this installation.

### 7.2 Wi-Fi

On the tablet: tap the top right corner, then the arrow next to Wi-Fi. Choose your network and type its password.

If the menu doesn't help, open the app Console on the tablet and type:

```
nmtui 
```

Choose "Activate a connection", then your network.

### 7.3 Your own password

Everybody knows the first password. Change it before you do anything else.

On the tablet, in Console:

```
passwd 
```

It asks for the current password, which is user. Then it asks twice for a new one. You don't see what you type.

You should see: "password updated successfully".

This package logs in by itself at every start. To be asked for the password instead, type on the tablet (not tested with this package):

```
sudo sed -i 's/^AutomaticLoginEnable=.*/AutomaticLoginEnable=False/' /etc/gdm/custom.conf 
```

You should see: nothing. It counts from the next start. You then also get to choose the desktop at the login screen.

### 7.4 Switch sleep off

Our tablet locked up while it was asleep. So sleep is off there. It has not been tried again with v7.4. The screen still turns off, only the deep sleep stays away. Switch the tablet off when you don't use it for long.

On the tablet:

```
sudo systemctl mask sleep.target suspend.target hibernate.target hybrid-sleep.target suspend-then-hibernate.target 
```

You should see: five lines with "Created symlink".

To allow sleep again later, on the tablet:

```
sudo systemctl unmask sleep.target suspend.target hibernate.target hybrid-sleep.target suspend-then-hibernate.target 
```

### 7.5 The tools of this project, on the tablet

Later chapters use them. It is a small download.

On the tablet:

```
mkdir -p ~/gts7xl-tools 
```

On the tablet:

```
curl -fL -o ~/gts7xl-tools.tar.gz https://github.com/PunkUnity/gts7xl-mainline/archive/4182e47.tar.gz 
```

On the tablet:

```
tar -xzf ~/gts7xl-tools.tar.gz -C ~/gts7xl-tools --strip-components=1 
```

You should see: nothing.

On the tablet:

```
ls ~/gts7xl-tools/tools 
```

You should see: a list with gaming-setup.sh, retroarch-setup.sh and others.

4182e47 is the version this guide was checked with. The project's main branch did not have these tools yet on the date above.

### 7.6 Speaker and sensor firmware

On some tablets Samsung's vendor partition is stored in several pieces. The scripts in the package of 3.6 can't read that. Then the speakers and the rotation don't work well. The scripts of 7.5 can. They only read Samsung's partitions, they don't write to them. Tested before v7.4.

Put the three scripts in place. On the tablet:

```
sudo install -m 755 ~/gts7xl-tools/rootfs/overlay/usr/local/sbin/gts7xl-firstboot ~/gts7xl-tools/rootfs/overlay/usr/local/sbin/gts7xl-gnss-extract ~/gts7xl-tools/sensord/tools/gts7xl-sensord-extract /usr/local/sbin/ 
```

You should see: nothing.

On the tablet:

```
sudo /usr/local/sbin/gts7xl-firstboot 
```

You should see: seven lines that start with "ok:". One is "ok: amp firmware, vendor".

On the tablet:

```
sudo /usr/local/sbin/gts7xl-sensord-extract --refresh-registry 
```

You should see: a line with vendor files and a line with persist files. No line may say FAILED.

On the tablet:

```
sudo reboot 
```

If a line said FAILED: copy the text and see chapter 20, "Ask for help".

## 8. ssh and Tailscale, from a PC or a phone

With ssh you type commands on the PC or phone and they run on the tablet. Chapter 9 needs it. ssh is in the package already, only switched off. Do 7.3 first.

### 8.1 Switch ssh on

On the tablet:

```
sudo systemctl enable --now sshd 
```

You should see: a line with "Created symlink", or nothing.

### 8.2 Find the tablet's address

On the tablet:

```
ip -4 -br addr 
```

You should see: a few lines. Look at the one that starts with wl. The number before the slash is <TABLET-ADDRESS>. It only works in your own Wi-Fi, and it can change.

### 8.3 Connect from the PC

On the PC:

```
ssh user@<TABLET-ADDRESS> 
```

The first time it asks if you trust it. Type yes. Then type the tablet's password.

You should see: the tablet's prompt, "[user@gts7xl ~]$". To leave, type exit.

If it hangs: the tablet is asleep, or not in the same Wi-Fi. If it says "refused": do 8.1 again.

### 8.4 Tailscale: from anywhere

Tailscale connects your own devices with each other, also when you are not at home. You need a free account. **Do chapters 9 and 10 first**, because this installs packages.

On the tablet:

```
sudo pacman -S --needed tailscale 
```

On the tablet:

```
sudo systemctl enable --now tailscaled 
```

On the tablet:

```
sudo tailscale up 
```

You should see: a link. Open it in a browser and log in. Then the command says "Success".

On the tablet:

```
tailscale ip -4 
```

You should see: the address that works from everywhere. Use this one as <TABLET-ADDRESS> from now on. It doesn't change.

### 8.5 From an Android phone

1. Install the apps Tailscale and Termux on the phone.
2. Log in to Tailscale with the same account and switch it on.
3. Open Termux.

In Termux on the phone:

```
pkg install openssh 
```

In Termux on the phone:

```
ssh user@<TABLET-ADDRESS> 
```

You should see: the tablet's prompt after the password.

### 8.6 Without typing the password every time

In Termux on the phone, or on the PC:

```
ssh-keygen -t ed25519 
```

Press Enter at the questions. If it asks "Overwrite", type n. You have a key already.

Then, at the same place:

```
ssh-copy-id -i ~/.ssh/id_ed25519.pub user@<TABLET-ADDRESS> 
```

You should see: "Number of key(s) added: 1". The next ssh doesn't ask for the password.

### 8.7 Long jobs over ssh

If the phone loses the connection, the running command stops. tmux prevents that. After chapter 10, on the tablet:

```
sudo pacman -S --needed tmux 
```

Start it over ssh, before the long job:

```
tmux new -s work 
```

If the connection breaks, connect again and type:

```
tmux attach -t work 
```

### 8.8 Copy and paste trouble in Termux

If the phone doesn't paste, try in this order:

1. Hold your finger on the black area and tap Paste.
2. Use the clipboard of your phone's keyboard.
3. Tap CTRL, then ALT, then v.
4. Force stop Termux in the phone's app settings and open it again.
5. Restart the phone. This was the only thing that helped us once.

If a command waits with a lone > sign, the paste was cut off. Press CTRL and c, and paste again.

## 9. Build and install the kernel

The kernel of the package in 3.6 is old. Build the current one on the PC. This is Linux v7.4 with the patches of this project. On our tablet it passed a write test of 8 GB without a hang. The way back is kept.

Tested: building, installing, starting v7.4, and the write test, all with 7.4.0-gts7xl-1. That is the kernel 9.1 to 9.5 give you. Not tested: installing it on top of the exact package from 3.6. The next kernel, 7.4.0-gts7xl-2, is in 9.6. Nothing of it has run on a tablet.

### 9.1 Prepare the PC

On the PC:

```
sudo pacman -S --needed base-devel bc git curl python perl kmod openssh xz 
```

On the PC:

```
mkdir -p ~/gts7xl 
```

On the PC:

```
curl -fL -o ~/gts7xl.tar.gz https://github.com/PunkUnity/gts7xl-mainline/archive/4182e47.tar.gz 
```

On the PC:

```
tar -xzf ~/gts7xl.tar.gz -C ~/gts7xl --strip-components=1 
```

You should see: nothing.

### 9.2 Build and install

The tablet must be on, in the Wi-Fi, and charged to at least 30 percent. ssh must work (8.3).

On the PC:

```
bash ~/gts7xl/tools/build-kernel.sh ~/tabkernel user@<TABLET-ADDRESS> 
```

What happens:

1. It asks for the tablet's password, to look at the tablet.
2. It downloads the compiler and Linux, together about 410 MB. Only the first time.
3. It builds, in steps 1/6 to 6/6. A fast PC needs about 7 minutes. A slow one much longer.
4. It says "The kernel is ready. Wake the tablet up and unlock it, then press Enter here."
5. It copies about 51 MB and asks for the tablet's password once more.
6. It installs.

You should see at the end: INSTALL-PASSED and "Now restart the tablet".

If the connection or the password fails at the end: run the same command again. It is quick then.

After you typed the password for the installation, don't press CTRL and c, and don't switch the tablet off.

If you see "STOPPED" and "The tablet was not changed": read the reason. Fix it and run the same command again. It goes on quickly.

If you see "DO NOT RESTART OR TURN OFF": do exactly that. Leave the tablet on and ask for help (chapter 20).

To build without installing, on the PC:

```
bash ~/gts7xl/tools/build-kernel.sh ~/tabkernel 
```

You should see at the end: BUILD-PASSED.

### 9.3 Restart and look

On the tablet:

```
sudo reboot 
```

The screen may stay frozen for half a minute this once. Wait for it.

After the start, on the tablet:

```
sudo bash ~/gts7xl-kernel/install-kernel.sh after 
```

You should see: the running kernel, 7.4.0-gts7xl-1, the state of the chips, and DONE at the end. "taint 512" is normal. "failed services" should be empty.

### 9.4 The write test

This writes 8 GB, reads the state of the storage, and deletes the 8 GB again. Do it once after a new kernel, before a big installation. Best over ssh, so you still see the text if the tablet hangs.

On the tablet, over ssh:

```
sudo bash ~/gts7xl-tools/tools/ufs-watch.sh 600 8192 
```

You should see at the end: "WRITE-TEST-PASSED, 8192 MB, no stall".

If you see STALL: leave it alone for 4 minutes, so it can write down what it finds. Copy the text. Then go back to the previous kernel (9.5).

### 9.5 The way back

If the new kernel starts, but you don't like it. On the tablet:

```
sudo bash ~/gts7xl-kernel/install-kernel.sh back 
```

You should see: "BACK-PASSED", and which kernel starts next. Then restart.

If the new kernel doesn't start at all (not tested, we never needed it):

1. Start OrangeFox. The buttons are in chapter 20.
2. In OrangeFox, open Files and go to /data/boot/gts7xl
3. Tap boot-prev.img and choose to flash it as an image.
4. Choose Boot, and only Boot. Swipe.
5. You came in with the buttons, so do "It always starts OrangeFox" in chapter 20.
6. Restart.

If you hold Volume Up at power on, a rescue mode opens. It can roll back installations made with btrfs. Yours is ext4, so there are no saved states. Rescue mode is not tested.

**That screen can erase the tablet.** If you see a screen named "Rescue" or "Galaxy Tab S7+ Linux installer", tap Reboot. Never tap "Install again (erases everything)" or "Erase and install". They lead to a new installation, and that erases Linux and all your files.

If you see no Reboot button, hold Volume Down and Power for about 10 seconds.

### 9.6 The next kernel: 7.4.0-gts7xl-2

Not tested: nothing of this kernel has run on a tablet. It was built on a PC, a program checked its boot image, and it was installed and started in an emulator that has none of the tablet's chips. Do 9.1 to 9.4 first, so that a tested kernel is the way back.

What it adds to 7.4.0-gts7xl-1:

- The part Android apps need, called binder. See [waydroid-droidloom.md](waydroid-droidloom.md).
- Fixes for screens at a hub that stay dark after you plug them in again (chapter 18).
- Fixes for sound, cameras, the video decoder and the display, for faults that are rare or that we never saw.
- Drivers for more controllers, wheels, keyboards, headsets and disc drives.

The download of 9.1 builds 7.4.0-gts7xl-1. This kernel needs a newer version of the project, 47923c2, in a folder of its own.

On the PC:

```
mkdir -p ~/gts7xl-2 
```

On the PC:

```
curl -fL -o ~/gts7xl-2.tar.gz https://github.com/PunkUnity/gts7xl-mainline/archive/47923c2.tar.gz 
```

If it says 404, that version is not published yet. Stop here.

On the PC:

```
tar -xzf ~/gts7xl-2.tar.gz -C ~/gts7xl-2 --strip-components=1 
```

You should see: nothing.

On the PC:

```
grep BUILD= ~/gts7xl-2/config/linux.version 
```

You should see: BUILD=2

The tablet must be on, in the Wi-Fi, and charged to at least 30 percent. On the PC:

```
bash ~/gts7xl-2/tools/build-kernel.sh ~/tabkernel user@<TABLET-ADDRESS> 
```

It goes as in 9.2, with these differences:

1. This once it also downloads Rust, 245 MB. The line "downloading Rust from kernel.org" stands still until that is done, which can take minutes.
2. Then it says "making bindgen, one or two minutes".
3. It compiles what changed and puts all modules together again. Nobody measured that on a fast PC yet. Count on about as long as the first build.
4. The folder ~/tabkernel grows by about 1.5 GB.
5. It copies about 52 MB to the tablet.

You should see at the end: INSTALL-PASSED and "Now restart the tablet".

Restart as in 9.3. The line about the running kernel must say 7.4.0-gts7xl-2.

On the tablet:

```
grep binder /proc/filesystems 
```

You should see: nodev binder

Then do the write test (9.4). What else to try, and what to compare with the old kernel, is in [testing.md](testing.md), "Build 2".

If you don't like it: 9.5. The way back is then 7.4.0-gts7xl-1.

## 10. Updates with pacman, and what is locked

Do chapter 9 first.

### 10.1 One clean-up, once

The package of 3.6 switches a protection of pacman off, because older kernels didn't support it. v7.4 does. On the tablet:

```
sudo sed -i '/^DisableSandbox/d' /etc/pacman.conf 
```

You should see: nothing. Tested on v7.4.

### 10.2 Update

On the tablet:

```
sudo pacman -Syu 
```

You should see: a list of packages and a question. Type y.

You may also see: "warning: linux-gts7xl: ignoring package upgrade". That is right.

If the list wants to install linux-gts7xl: type n. The lock is missing. Do chapter 9, it sets the lock.

If a download says 404: the list on the tablet is old, or the server is just being updated. Run the same command again later.

Always update everything. Never use "pacman -Sy" with a package name. That mixes old and new and can break the system.

Do big updates with the charger plugged in, and don't switch the tablet off while pacman runs.

### 10.3 What is locked, and why

**The kernel (IgnorePkg).** linux-gts7xl, hid-apple and hid-magicmouse. The kernel package writes the boot partition. An unexpected kernel could be one with the old write hang, or one that doesn't match its extra modules. So the kernel changes only when you run chapter 9. install-kernel.sh sets this lock and saves the old file as /etc/pacman.conf.before-kernel-lock.

Look at it, on the tablet:

```
pacman-conf IgnorePkg 
```

You should see: the three names.

**The speaker firmware (NoExtract and NoUpgrade).** The files usr/lib/firmware/cirrus/cs35l41-dsp1-spk-prot.* come from your own tablet and protect its speakers. The package linux-firmware brings general files with the same name. NoExtract keeps those out. NoUpgrade keeps yours: without it an update of linux-firmware-cirrus deletes the file, and the speakers fail after the next start.

Look at it, on the tablet:

```
pacman-conf NoExtract NoUpgrade 
```

You should see: the line with cs35l41-dsp1-spk-prot twice. If one is missing, don't update before you put it back.

These lines are in /etc/pacman.conf. If pacman says it saved a pacman.conf.pacnew, keep your own file.

### 10.4 Other package sources

- Good: the sources that are already there, Flathub (13.2), and Denial's own (11.4).
- New sources go to the end of /etc/pacman.conf, never to the top. pacman takes a package from the first source that has it.
- Not on this tablet: Chaotic-AUR and CachyOS, which are for PCs. Sources for other tablets, phones or Apple computers. They bring their own kernel, firmware or mesa.

## 11. Desktops: GNOME, Plasma Mobile, Denial

You can have all three. They share your files and apps. Do chapters 9 and 10 first.

### 11.1 Switch between them

1. Log out.
2. On the login screen, tap your name.
3. Tap the gear at the bottom right.
4. Tap the desktop you want.
5. Type the password.

The tablet remembers it for the next time. If it logs in by itself, use the second half of 7.3.

All three started on our tablet. There they came with our own package. Adding them to the package of 3.6, as below, is not tested.

### 11.2 GNOME

It is there already. It works well with fingers, and its login screen stays in use for all desktops.

### 11.3 Plasma Mobile

This is what our tablet uses every day. JeyKul's page calls it slow, so try it yourself.

On the tablet:

```
sudo pacman -S --needed plasma-mobile plasma-keyboard plasma-nm plasma-pa bluedevil konsole dolphin 
```

If pacman asks you to choose between packages, press Enter for the first.

Plasma needs to know which graphics device has the screen. On the tablet:

```
cat /etc/environment.gts7xl | sudo tee -a /etc/environment 
```

You should see: two lines, one with KWIN_DRM_DEVICES. Do this only once.

Restart, then choose Plasma Mobile at the gear.

Good to know:

- The lock screen shows a number pad, but it wants the password of your account. The keyboard symbol opens the letters.
- If you have no sound: chapter 19.

### 11.4 Denial

Denial is a young desktop with its own package source. https://denialwm.org

Load its set-up script. On the tablet:

```
curl -fsSL -o denial-setup.sh https://install.denialwm.org 
```

Read it if you like, then run it. On the tablet:

```
sh denial-setup.sh 
```

You should see: it explains what it adds and asks. Type y. It adds the source [denial] with signed packages. We read this script but didn't run it on the tablet.

On the tablet:

```
sudo pacman -Syu denial 
```

Turn on touch mode, and the older way of drawing. Without the second, the home screen stayed empty on our tablet: only the wallpaper, and the apps flashed up while the settings slid in (0.7.12). On the tablet:

```
sudo sh -c 'f=/etc/denial/session.conf; touch $f; sed -i -e "/^DENIAL_SHELL_PROFILE=/d" -e "/^export DENIAL_NO_VULKAN=/d" $f; echo "DENIAL_SHELL_PROFILE=mobile" >> $f; echo "export DENIAL_NO_VULKAN=1" >> $f; grep DENIAL_ $f' 
```

You should see: the two lines.

Then log out and choose Denial at the gear.

Good to know:

- 0.7.12 has an on-screen keyboard, also on the lock screen. It comes in two halves. For one piece, set `"osk": {"split": false}` in ~/.config/denial/settings.json. Denial reads the file again by itself.
- In touch mode the screen goes off after 30 seconds and locks at once. In the same file, under "power": idleDpmsTimeoutSeconds is the time until the screen goes off, screenOffLockDelaySeconds the time from there until it locks.
- Denial does not sleep by itself unless you set it.
- Without a keyboard you get out by holding Volume Down and Power for 10 seconds, or over ssh.
- Choose 60 Hz.

### 11.5 Others

Phosh, COSMIC and Plasma Bigscreen are in Arch Linux ARM. Phosh ended with an error on our tablet. The other two are not tested.

## 12. AUR with trizen

The AUR is a collection of build recipes made by users. trizen downloads a recipe and builds it. Tested.

As your normal user, not with sudo. On the tablet:

```
sudo pacman -S --needed base-devel git 
```

On the tablet:

```
git clone https://aur.archlinux.org/trizen.git ~/trizen-build 
```

On the tablet:

```
cd ~/trizen-build 
```

On the tablet:

```
makepkg -si 
```

You should see: it installs some Perl packages, then trizen. Answer y.

On the tablet:

```
trizen --version 
```

You should see: a version number.

To install something from the AUR, on the tablet:

```
trizen -S <PACKAGE> 
```

Rules:

- Read the recipe when trizen shows it. Anybody can upload one.
- If it says the package isn't for aarch64, leave it. It is only for PCs.
- Never take a kernel, firmware or mesa from the AUR.
- Building is slow and hot. Look first if the normal sources or Flathub have it.

## 13. Apps

Do chapter 10 first.

### 13.1 With pacman

Install by name, on the tablet:

```
sudo pacman -S --needed <PACKAGE> 
```

For example Firefox, on the tablet:

```
sudo pacman -S --needed firefox 
```

All names below are in Arch Linux ARM, checked on 23 December 2026. Not every one was started on the tablet.

- Web: firefox, chromium, angelfish
- Films and music: vlc, mpv, elisa
- Podcasts: kasts
- Books and PDF: foliate, okular
- Comics: komikku
- Notes and drawing with the S Pen: rnote, xournalpp, krita
- Photos: koko, gwenview, gimp, inkscape
- Camera: plasma-camera
- Office: libreoffice-fresh
- Mail and chat: thunderbird, signal-desktop, telegram-desktop, neochat, fractal
- Mastodon: tokodon, tuba
- News: newsflash
- Maps, travel, weather: gnome-maps, itinerary, kweather
- Clock, calculator, QR codes: kclock, kalk, qrca
- Phone and tablet together: kdeconnect
- Terminal for fingers: qmlkonsole
- App shop for KDE: discover

The S Pen's Bluetooth button, the pen settings and the special keys of the keyboard cover use Galaxy Companion. On the tablet:

```
sudo pacman -S --needed galaxy-companion 
```

If it says "target not found": that source doesn't have it at the moment.

### 13.2 With Flathub

Flathub apps live next to the system and can't break it. Many are made for ARM too. Tested: adding Flathub and installing.

On the tablet:

```
sudo pacman -S --needed flatpak 
```

On the tablet:

```
flatpak remote-add --if-not-exists --user flathub https://dl.flathub.org/repo/flathub.flatpakrepo 
```

You should see: nothing.

Install by name. For example Brave, on the tablet:

```
flatpak install --user flathub com.brave.Browser 
```

You should see: "Installation complete". Log out and in once, so the first apps show up in the app list.

Installed on our tablet:

- Brave: com.brave.Browser
- Mullvad Browser: net.mullvad.MullvadBrowser
- Permissions of the apps: com.github.tchx84.Flatseal
- Tidy up: io.github.flattool.Warehouse

Also there for ARM, not tried: Organic Maps, Flare, VSCodium, Jellyfin.

Not there for ARM: Spotify, Discord, OBS. Use the browser for the first two. Steam doesn't exist for ARM Linux.

Update them, on the tablet:

```
flatpak update --user 
```

## 14. Games: settings, RetroArch, other emulators

Do chapters 9 and 10 first.

### 14.1 Settings for games

This sets up compressed memory, a helper for Windows games, and full speed while RetroArch or PPSSPP is open. Tested on v7.4.

On the tablet:

```
sudo bash ~/gts7xl-tools/tools/gaming-setup.sh 
```

The first run may also update the whole system, without a question. That can take a while. Plug in the charger and don't switch the tablet off.

You should see at the end: GAMING-DONE.

If it says the kernel has no zram or ntsync, or isn't locked: do chapter 9.

Run it again after you install RetroArch or PPSSPP. To take everything out again, on the tablet:

```
sudo bash ~/gts7xl-tools/tools/gaming-setup.sh undo 
```

You should see: UNDO-DONE.

### 14.2 Install RetroArch and PPSSPP

RetroArch is the menu. A core is one old console. On the tablet:

```
sudo pacman -S --needed retroarch retroarch-assets-ozone retroarch-assets-xmb libretro-core-info ppsspp 
```

On the tablet:

```
sudo pacman -S --needed libretro-nestopia libretro-snes9x libretro-mupen64plus-next libretro-gambatte libretro-mgba libretro-genesis-plus-gx libretro-picodrive libretro-flycast libretro-beetle-psx libretro-melonds 
```

### 14.3 Touch, controller and folders

Without this, neither fingers nor a controller do anything in RetroArch's menu. Connect the controller first, by Bluetooth or cable. Use your normal user, not sudo. On the tablet:

```
bash ~/gts7xl-tools/tools/retroarch-setup.sh 
```

Follow what it says. It may ask you to press a button on the controller.

You should see at the end: "ALL-DONE. Open RetroArch now." Without a controller: "TOUCH-DONE, CONTROLLER-MISSING". Touch works then.

If you do have one and see CONTROLLER-MISSING or CONTROLLER-SILENT: connect it, press a button on it, run it again. If a Bluetooth controller connects and does nothing: you have the old kernel. Do chapter 9.

Tested with an 8BitDo Ultimate 2C over Bluetooth.

### 14.4 Where games go

RetroArch comes without games. Use copies of your own cartridges and discs, or free new games, for example from https://hh.gbdev.io

Your home folder now has a folder ROMs, with one folder per console. For each: the file endings, then the core to choose.

- NES: .nes. Nestopia
- Super Nintendo: .sfc .smc. Snes9x
- Nintendo 64: .z64 .n64 .v64. Mupen64Plus-Next
- Nintendo DS: .nds. melonDS
- Game Boy, also Color: .gb .gbc. Gambatte
- Game Boy Advance: .gba. mGBA
- Genesis, also Master System and Game Gear: .md .gen .sms .gg. Genesis Plus GX
- Sega 32X, in the folder Genesis: .32x. PicoDrive
- Sega CD, in the folder Genesis: .cue with .bin, or .chd. Genesis Plus GX
- Dreamcast: .gdi .cdi .chd. Flycast
- PlayStation: .cue with .bin, or .chd. Beetle PSX
- PSP: .iso .cso. Not RetroArch, use the app PPSSPP

Cartridge games can stay in a .zip. Unpack disc games.

PlayStation and Sega CD need the start file of your own console: scph5501.bin and bios_CD_U.bin for American games. Put it into the hidden folder .config/retroarch/system in your home folder.

### 14.5 Play

1. Open RetroArch.
2. Load Content, then Start Directory. That is your ROMs folder.
3. Choose the console, then the game.
4. If it asks for a core, choose the one from the list above.

In the menu, A chooses and B goes back. On this set-up A is the lower button and B the right one. In a game, Home opens the menu. "Close Content" leaves the game.

If it says "Failed to load content": wrong core or damaged file.

If RetroArch doesn't close, on the tablet:

```
pkill -9 -x retroarch 
```

### 14.6 Other emulators

From Flathub (13.2). We installed these, but nobody has reported a game in them yet.

- GameCube and Wii: org.DolphinEmu.dolphin-emu
- PlayStation 1: org.duckstation.DuckStation
- Nintendo 3DS: org.azahar_emu.Azahar
- Nintendo 64: com.github.Rosalie241.RMG

For example, on the tablet:

```
flatpak install --user flathub org.DolphinEmu.dolphin-emu 
```

PCSX2 for PlayStation 2 isn't made for ARM.

## 15. Hestia: play your PC's games

The PC runs the game, the tablet shows it. The PC needs the host program Hermes, running. The tablet gets Hestia. Both in the same Wi-Fi is best.

### 15.1 Install

As your normal user, on the tablet:

```
sudo bash ~/gts7xl-tools/tools/hestia-setup.sh 
```

You should see at the end: "HESTIA-DONE. It is a normal package now". The app menu then has "Hestia".

It is a normal package after that. It updates with everything else, with `sudo pacman -Syu`. The newest version is fetched once a day. Settings and paired PCs stay.

### 15.2 First connection

1. Open Hestia on the tablet.
2. **Settings, Stream quality: Resolution 1920x1080, Bitrate Auto.** The tablet's own 2800x1752 is too much for its video chip: it needs 22 to 34 ms per picture and has only 16.7.
3. Settings, Controller shortcuts, Open the stream menu: set Back and Start together. Otherwise you can't leave a stream with the controller.
4. Choose your PC. If it isn't in the list, tap Add host and type its address in your home network, not the one from Tailscale.
5. Hestia shows a PIN. On the PC, open https://localhost:47990 in the browser, choose PIN, and type it there. The browser warns about the certificate. For this address on your own PC that is expected.

The menu in a stream: the round button at the top right of the picture. The screen keyboard is in that menu. There is no swipe from the side on Linux.

### 15.3 If it doesn't run well

- "Connection refused": Hermes isn't running on the PC.
- **Each PC has its own settings, and they win over the main ones.** Tap the PC, then the gear at the top. The title says "settings" with the PC's name. Set the resolution and the bitrate there too, then Save.
- Look at the statistics in the stream. "V4L2 (hardware, GStreamer)" is right. "OpenH264 (software)" is too slow.
- Streaming through Tailscale is slow. Hestia prefers your home network, but it falls back to Tailscale when the PC doesn't answer there.
- X and Y are swapped with an 8BitDo Ultimate over Bluetooth: a fault in Hestia. The fix is on its way (pull request 234). Update Hestia once it is in.

To measure it, start a stream. While it runs, over ssh on the tablet:

```
bash ~/gts7xl-tools/tools/stream-report.sh 
```

It asks for the tablet's password, to read the speed of the video chip. You don't see what you type. After about 20 seconds it says "NOW LEAVE THE STREAM ON THE TABLET". Leave the stream. It ends with STREAM-REPORT-DONE. It changes nothing.

## 16. SD card

The slot works, says the hardware list. This chapter as a whole is not tested yet.

The slot is the small tray at the side of the tablet. Switch the tablet off, open it with a pin, put the card in, switch on.

### 16.1 Use a card as it is

FAT32 cards work. exFAT, the usual kind on large cards, needs the kernel of chapter 9. The file manager shows the card at the side. Tap it.

### 16.2 Make it a fixed part of the tablet

This erases the card. Copy its files elsewhere first.

Find its name. On the tablet:

```
lsblk -o NAME,SIZE,FSTYPE,LABEL,MOUNTPOINTS 
```

You should see: names that start with sd. That is the tablet itself. **Never touch those.** The card is the one that starts with mmcblk, with the size printed on the card. Its part has a name such as mmcblk0p1. That is <CARD-PART>.

If there is no mmcblk: take the card out and put it in again.

If the last column shows a folder for the card, unmount it. On the tablet:

```
sudo umount /dev/<CARD-PART> 
```

Erase and format. Read the name twice, it must start with mmcblk. On the tablet:

```
sudo mkfs.ext4 -L SDCARD /dev/<CARD-PART> 
```

It may ask if it should go on. Type y.

On the tablet:

```
sudo mkdir -p /mnt/sd 
```

Tell the tablet to open it at every start. "nofail" lets it start without the card too. On the tablet, once:

```
echo LABEL=SDCARD /mnt/sd ext4 nofail,noatime 0 2 | sudo tee -a /etc/fstab 
```

You should see: the same line again.

On the tablet:

```
sudo systemctl daemon-reload 
```

On the tablet:

```
sudo mount /mnt/sd 
```

Make it yours. On the tablet:

```
sudo chown user:user /mnt/sd 
```

On the tablet:

```
df -h /mnt/sd 
```

You should see: the size of the card.

Good for: games, films, music. Not for the system. Always unmount or switch off before you take the card out.

Don't do this with a card that a phone or camera should read. They can't read ext4.

## 17. Keyboard and docked mode

- **Keyboard cover:** put it on. It works at once, with trackpad. Take it off, and the desktop goes back to finger mode. This project never writes firmware to the keyboard, and you shouldn't either.
- **Bluetooth keyboard:** Settings, Bluetooth, put the keyboard in pairing mode, tap it, type the number it shows. Folding keyboards are not tested yet.
- **USB keyboard:** through a USB-C hub.

**Docked mode** is part of Plasma Mobile, for work with keyboard, mouse and monitor. Pull down the quick settings and tap Docked Mode. If you don't see it, add it with the edit button there. Apps then open as windows. Not tested on this tablet.

## 18. HDMI through a hub

Up to 4K at 60 Hz, with sound. Tested before v7.4. With v7.4 nobody has looked at a picture yet. 7.4.0-gts7xl-2 (9.6) has fixes for hubs that stay dark when you plug them in again. They were only tried in a simulation on a PC.

You need a USB-C hub with HDMI and a charging port (PD), and a charger. Without the charger there is no picture.

The order matters:

1. Start the tablet without the hub. Once, with the hub plugged in during the start, the tablet's own screen was green.
2. Plug the charger into the hub.
3. Plug the HDMI cable into the hub and the screen.
4. Plug the hub into the tablet, last.
5. Wait 10 seconds.

If the picture stays black:

1. Unplug the hub from the tablet.
2. Pull the charger out of the hub and wait a few seconds.
3. Start again at 2.
4. Try another input at the screen.

Some hubs need that every time you plug them in again. Never plug the charger in while the hub is already running from the tablet.

With 7.4.0-gts7xl-2 (9.6), a report shows how far it got. Not tested on the tablet yet. Leave the hub plugged in and don't restart. The script is newer than the tools of 7.5, so get it by itself.

On the tablet:

```
curl -fL -o ~/screen-report.sh https://raw.githubusercontent.com/PunkUnity/gts7xl-mainline/47923c2944a7179bea295bc3e9e05b7cd289a88a/tools/screen-report.sh 
```

If it says 404, that version of the project is not published yet.

On the tablet:

```
bash ~/screen-report.sh 
```

It asks for your password. You should see at the end: SCREEN-REPORT-DONE. The text is also in the file screen-report.txt in your home folder. With 7.4.0-gts7xl-1 it works too, but shows less: the list "USB-C steps" is missing.

For sound on the TV, choose HDMI as the output in the sound settings.

## 19. Sound

The package of 3.6 sometimes has no sound in Plasma Mobile, or loses it when Bluetooth restarts. There is a fix. On our tablet it was made and tested before v7.4.

Log in on the tablet first. On the PC:

```
bash ~/gts7xl/tools/sound-fix.sh user@<TABLET-ADDRESS> 
```

You should see: INSTALLED. Restart the tablet and log in. Then run the same command again.

You should see: SOUND-DONE. A voice says "front left" and "front right".

To take it out, on the tablet:

```
sudo bash ~/sound-fix/sound-fix.sh undo 
```

Good to know:

- Leave "simultaneous output" in KDE's sound settings off. We suspect it of freezing the settings app. That is a guess.
- Digital USB-C headphones work. Simple adapters to a round plug are not tested.
- Don't delete anything in /usr/lib/firmware/cirrus. Those files protect the speakers.

## 20. When something goes wrong

### Never do this

- Never write to the partitions efs, sec_efs, modem, persist, vbmeta or any bootloader partition. The one exception is vbmeta with LineageOS's file in chapter 4. For the way back in chapter 22, only Samsung's complete package.
- Never lock the bootloader while Linux or OrangeFox is on the tablet.
- Never use "Fix Contexts" in OrangeFox.
- Never restore someone else's backup of chapter 5.

As long as download mode opens (4.2), the tablet can be saved.

### The buttons

- Force off or restart: hold Volume Down and Power for about 10 seconds.
- OrangeFox: plug the cable into the PC. Force off. When the screen is black, hold Volume Up and Power until you see the fox.
- OrangeFox, second way: press Power, Volume Up and Volume Down together, then let go of all.
- Download mode: switch off, then as in 4.2.

If you miss the moment for OrangeFox, Linux starts with Volume Up held. Then a screen named "Rescue" or "Galaxy Tab S7+ Linux installer" can open. Tap Reboot and try again. **Never tap "Install again (erases everything)" or "Erase and install".** That erases Linux and all your files. If you see no Reboot button, force off as above.

### The tablet hangs

1. Wait 4 minutes. Some hangs end by themselves.
2. If you can still connect with ssh, start the report below now.
3. Otherwise start the report on the PC. It waits up to 10 minutes for the tablet.
4. Then hold Volume Down and Power for 10 seconds, and let the tablet start.

On the PC:

```
bash ~/gts7xl/tools/freeze-report.sh user@<TABLET-ADDRESS> 
```

You should see at the end: REPORT-DONE. The report is in your home folder on the PC, freeze-report.txt. It changes nothing on the tablet. It only helps if you run it soon after the freeze.

If it hangs while writing much data: do the test in 9.4.

### It always starts OrangeFox

If you open OrangeFox with the buttons, the tablet remembers that and comes back to it every time. Clear the mark. With OrangeFox open, on the PC:

```
adb -d shell dd bs=1 count=1 conv=notrunc if=/dev/zero of=/dev/block/by-name/param 
```

You should see: "1+0 records out". It sets one byte to zero, the same as the installer does. This spelling of the command is not tested.

Copy the whole line. "count=1" and "conv=notrunc" must be in it. If the end was cut off, the mark stays as it was. Then the next command does not show 00, and you copy the line again.

Look at it, on the PC:

```
adb -d shell "head -c 1 /dev/block/by-name/param | od -An -tx1" && echo CHECKED 
```

You should see: 00, then CHECKED.

On the PC:

```
adb -d reboot 
```

### Linux doesn't start

1. Wait 10 minutes after the very first start, 3 minutes later on.
2. Force off and start again.
3. If it goes to OrangeFox: see above.
4. If it began with a new kernel: 9.5, the way back.
5. If nothing helps: chapter 6 again. That erases Linux and your files on it. To save files first, open OrangeFox. Your home folder is /data/home/user. On the PC:

```
adb -d pull /data/home/user ~/gts7xl-home 
```

### pacman was cut off

First see if pacman still runs. On the tablet:

```
pgrep -a pacman 
```

If you see a line, wait. Don't go on.

If you see nothing, remove the lock. On the tablet:

```
sudo rm -f /var/lib/pacman/db.lck 
```

Look for broken entries. On the tablet:

```
sudo pacman -Dk 
```

If you see "No database errors have been found": good. Run the update again.

If a line says "description file is missing", it also names the package. Do this for each one. If it is linux-gts7xl, don't. Run 9.2 again instead, it repairs that itself.

Find the folder of the broken entry. On the tablet:

```
ls /var/lib/pacman/local | grep <PACKAGE> 
```

You should see: a name with a version. That is <PACKAGE-WITH-VERSION>. If you see two, the broken one has no file named desc in it.

Move it away. On the tablet:

```
sudo mv /var/lib/pacman/local/<PACKAGE-WITH-VERSION> ~/ 
```

Install the package again over its own files. On the tablet:

```
sudo pacman -S --overwrite '*' <PACKAGE> 
```

Then run "sudo pacman -Dk" again, until it finds no errors. After that, update as in 10.2. Use --overwrite only for this.

This repair worked on our tablet, but there we deleted the broken folder. Moving it away does the same and is safer. That form was tried on a PC only.

### Ask for help

Put into your message: what you did last, the exact text you see, the kernel, and the report. For the kernel, on the tablet:

```
uname -r 
```

Read a report before you post it. Take out names, addresses and network names. Never post the files of chapter 5.

Known problems are in [NOTES.md](../NOTES.md) and [TODO.md](../TODO.md).

## 21. Coming

Not finished. Don't try these with this guide.

- Kernel updates through pacman: being prepared. Until then, chapter 9.
- Waydroid (Android apps): worked up to v7.3, not with 7.4.0-gts7xl-1, because that kernel lacks a part called binder. 7.4.0-gts7xl-2 (9.6) has it again. Waydroid itself was not tried with it yet.
- DroidLoom (Android apps, from the makers of Denial): needs the same part. Never tried on this tablet.
- The steps for both are written down in [waydroid-droidloom.md](waydroid-droidloom.md). Nothing of them ran on a tablet.
- HDMI without a charger: not possible yet.
- USB 3: not working yet, all USB runs at USB 2.0 speed.

## 22. Back to Android: LineageOS or Samsung

Both erase Linux and all files on the tablet. The Knox fuse stays burned.

Copy your files to the PC first. Then choose:

- **LineageOS:** a clean Android, still updated. Some banking, game and streaming apps refuse to run on it.
- **Samsung:** Android 13 as it came, no new updates.

There is also an Android 17 on this project's own kernel. See [android/README.md](../android/README.md).

**Neither way back is tested from this Linux.** The steps come from LineageOS's official page and from samloader's own help.

### 22.1 LineageOS

The official page is https://wiki.lineageos.org/devices/gts7xlwifi/install/. If it says something else, it is right.

It needs a tablet that last had Samsung's Android 13. That is so if you did 3.7. If you aren't sure, do 22.2 first.

Vbmeta and the unlock are done already, in chapter 4.

1. Open https://download.lineageos.org/devices/gts7xlwifi
2. From the newest build, download recovery.img and the large zip into the folder gts7xl-install on the PC.
3. Rename the zip to lineage.zip
4. If you want Google's apps, get MindTheGapps for arm64 and the same Android version, from the link on the official page. Rename it to gapps.zip
5. Compare the sha256sum of each file with the page.

For the build of 17 December 2026 the numbers are below. A newer build has other numbers. Then only the page is right.

recovery.img:

bf2b4fe5705d4aca4e837a36f09c257fd1fe927fcd474f08851444c78c310566

lineage.zip:

83702ef390364ed6a94d3784073384e5d3d9257c67bdcb72667b71e971b2a8c3

gapps.zip, MindTheGapps 20261127_104311:

3e4cbb79d9b5caf74ebbbfaacf2097a59c48ad9432eaeff4c879842fda3bbd75

On the PC:

```
cd ~/gts7xl-install 
```

Put the tablet into download mode (4.2). On the PC:

```
./samloader flash --partition RECOVERY recovery.img --no-reboot 
```

Start the recovery with the buttons, as in 5.1. You should see the LineageOS logo.

On the tablet:

1. Tap Factory reset, Format data. Confirm. **Now Linux is gone.**
2. Go back. Tap Apply update, Apply from ADB.

On the PC:

```
adb -d sideload lineage.zip 
```

You should see: a percentage. It may stop at 47 percent and say "failed to read command: Success". That is fine. The tablet must say that it finished with status 0.

If the tablet says "Signature verification failed" for lineage.zip: answer No. The file is damaged.

Google's apps must go in now, before the first start. On the tablet tap Apply update, Apply from ADB again. On the PC:

```
adb -d sideload gapps.zip 
```

Here "Signature verification failed" is expected. Answer Yes.

On the tablet, tap Reboot system now. The first start takes up to 15 minutes.

Later updates come in Settings, System, Updater. Don't lock the bootloader with LineageOS on it.

If it always comes back to the recovery: flash OrangeFox again (5.1), clear the mark (chapter 20), then flash recovery.img again.

### 22.2 Samsung

You need the folder stock from 3.8. If you don't have it, do 3.8 now. Without Android you can't ask the tablet for its region. Use the one it was sold in.

This writes Samsung's complete package, bootloader included. Use only the package for SM-T970. Charge the tablet to at least 60 percent and don't touch the cable.

On the PC:

```
cd ~/gts7xl-install 
```

On the PC:

```
ls stock 
```

You should see: one file each that starts with BL_, AP_, CSC_ and HOME_CSC_.

Put the tablet into download mode (4.2). If there is no file with CP_, on the PC:

```
./samloader flash --BL stock/BL_* --AP stock/AP_* --CSC stock/CSC_* 
```

If there is a file with CP_, use this one instead:

```
./samloader flash --BL stock/BL_* --AP stock/AP_* --CP stock/CP_* --CSC stock/CSC_* 
```

You should see: a long progress, then the tablet restarts by itself. The first start takes several minutes and ends at Samsung's welcome screen.

If it stops with an error: leave the tablet in download mode, replug, and run it again.

If Samsung's recovery opens and says it can't start: choose "Wipe data/factory reset" there, then restart.

OrangeFox and Linux are gone then. You can leave the bootloader unlocked. If you want to lock it, do that only when Samsung's Android runs without a problem. It erases the tablet once more.

JeyKul's page also names a shorter way: write boot, dtbo and cache from your backup of 5.2, then format the data area. It is not tested here. Samsung's complete package is safer.

## 23. Credits and licences

The Linux port for this tablet is the work of [JeyKul](https://github.com/JeyKul/gts7xl-mainline): the kernel patches, the installer and the package of 3.6. Everybody else who helped is in the [README](../README.md#credits).

This guide also uses:

- [samloader-rs](https://github.com/topjohnwu/samloader-rs) by topjohnwu, Apache License 2.0
- [OrangeFox for the gts7xlwifi](https://github.com/Gursu-Bilisim/gts7xlwifi-orangefox) by Gursu-Bilisim, built on JeyKul's TWRP
- [LineageOS](https://lineageos.org), its vbmeta.img, recovery and install page
- [Arch Linux ARM](https://archlinuxarm.org), Flathub, KDE, GNOME, Denial, RetroArch and Hestia
- The game settings come from [CachyOS](https://github.com/CachyOS/CachyOS-Settings)

This guide is under the MIT licence like the project, see [LICENSE](../LICENSE). Please mention JeyKul. The kernel patches are GPL-2.0. The firmware belongs to Samsung, Qualcomm and Cirrus Logic. It comes from your own tablet and is not under this licence. Don't pass it on.
