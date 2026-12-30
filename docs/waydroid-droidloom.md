# Android apps: Waydroid and DroidLoom

Both run Android on this kernel. Waydroid is Android 13, DroidLoom (by the Denial team) is Android 17. They can be installed side by side. Run one at a time: two Androids and a game do not fit into the tablet's memory, and stopping DroidLoom can cut Waydroid's internet.

Start with Waydroid. It runs on this tablet, plays straight into PulseAudio, and nothing of it starts by itself. If it works, the kernel is right, and a problem in DroidLoom is DroidLoom's. DroidLoom is new here: it needs a bridge for sound, and an open bug (its issue 184) shows broken icons and text on a related Adreno.

State on 2026-12-30:

- DroidLoom 75, the official one, runs in Denial: Play Store, touch, controller, and a full match of Metalstorm. It needs [gts7xl-memory](../memory-guard/README.md), or a big game can stop the whole tablet.
- An app that goes to the background by itself leaves its last picture on the screen, and touches do nothing. This brings it back: `droidloomctl launch PACKAGE`, for example `com.starform.metalstorm`. Seen with the Start button in Metalstorm.

State on 2026-12-25, all on 7.4.0-gts7xl-2:

- Waydroid 1.6.3 with LineageOS 20 works on the tablet, with touch and a controller. Touch with a controller needed the extra files of 2.5.
- DroidLoom release 71 ran on the tablet. Its screen keyboard never opened in Plasma, see 3.7.
- Waydroid is the official 1.6.3-1 plus the files of 2.5. Android starts, touch, screen keyboard, controller and touch together, Play Store and a 3D game (Asphalt Legends) work.
- Our waydroid 1.6.3-1.1 was installed for a day and stopped Android from starting, see 2.5. Do not install it.
- Our droidloom-runtime 0.1.0-73.1 is installed since 2026-12-24. Android was not started with it yet.
- Not every step below was reported back one by one. Tested only in a virtual machine: removing Waydroid. Only read from source: most DroidLoom steps (release 70). No result on record: speed, sound, rotation, Play Store, long use with little memory.

How to read this page:

- One command at a time. Copy the whole grey box. Every command ends with a space, so nothing is lost when the copy drops the last character.
- "On the tablet" means in Konsole on the tablet, or over ssh.
- If "You should see" doesn't match, stop there.

## 1. The kernel

Needs 7.4.0-gts7xl-2 or later. 7.4.0-gts7xl-1 has no binder, and Android does not start without it.

Build and install it as in [TABLET-GUIDE.md](TABLET-GUIDE.md), 9.6. Restart the tablet.

Look at the new kernel. On the tablet:

```
sudo bash ~/gts7xl-kernel/install-kernel.sh after 
```

You should see: the running kernel 7.4.0-gts7xl-2, and DONE at the end.

Is binder there? On the tablet:

```
grep binder /proc/filesystems 
```

You should see: `nodev binder`. If you see nothing, stop here. The old kernel is running.

Use the tablet for a while before you go on: games, sound, Wi-Fi.

The way back is in the guide, 9.5.

## 2. Waydroid

### 2.1 Install

On the tablet:

```
sudo pacman -S --needed waydroid 
```

Read the list before you answer Y. If it wants to remove pulseaudio, or to install pipewire-pulse, answer n and stop. If a download says 404, do the update of the guide's chapter 10 once and repeat.

Download Android with Google's apps. It is 1.5 GB and needs 6 GB of free space. Do it on Wi-Fi. If the connection breaks off, run the same command again. On the tablet:

```
sudo waydroid init -s GAPPS 
```

Without Google's apps, on the tablet:

```
sudo waydroid init 
```

### 2.2 The graphics chip

Waydroid does not know the name our kernel gives the graphics chip (`adreno`), and Android would have no Vulkan. Name the driver. On the tablet:

```
sudo sed -i '/^ro.hardware.vulkan/d; s/^\[properties\]$/&\nro.hardware.vulkan = freedreno/' /var/lib/waydroid/waydroid.cfg 
```

You should see: nothing.

Use that setting. On the tablet:

```
sudo waydroid upgrade -o 
```

Check it. On the tablet:

```
grep -E "gralloc|vulkan" /var/lib/waydroid/waydroid_base.prop 
```

You should see: `ro.hardware.gralloc=gbm` and `ro.hardware.vulkan=freedreno`. If you see `swiftshader`, stop: the graphics chip was not found.

### 2.3 Start

In Plasma Mobile, tap the Waydroid icon. The first start takes a few minutes: the LineageOS animation, then Android's home screen.

Check it. On the tablet:

```
waydroid status 
```

You should see: Session and Container are `RUNNING`, and the IP address starts with 192.168.240.

If Android's picture is broken, or apps with Vulkan crash, take the driver name out again. On the tablet:

```
sudo sed -i '/^ro.hardware.vulkan/d' /var/lib/waydroid/waydroid.cfg 
```

Then run the command with `upgrade -o` from 2.2 again.

Stop Android and free its memory. On the tablet:

```
waydroid session stop 
```

### 2.4 Play Store

Leave Android open for 5 minutes. Then get its number. On the tablet:

```
sudo waydroid shell -- sh -c "sqlite3 /data/data/*/*/gservices.db 'select value from main where name = \"android_id\";'" 
```

You should see: one long number.

Open google.com/android/uncertified in a browser, sign in with the same Google account, enter the number, and tap Register. After 10 to 30 minutes stop Android and start it again. Banking apps and some games may still refuse.

### 2.5 Controller

On the tablet:

```
waydroid prop set persist.waydroid.uevent true 
```

You should see: nothing.

Waydroid 1.6.3 as Arch ships it has two faults with a controller. One command fixes both. On the tablet:

```
sudo bash ~/gts7xl-tools/tools/waydroid-controller.sh 
```

You should see: WAYDROID-CONTROLLER-DONE. It counts from the next start of Android. Stop Android (2.3), then start it again. A Bluetooth keyboard then also types into Android when another window is in front.

What it does:

- Touch was dead when a controller was connected at the start, because Android created its input folder with the wrong owner. An init file gives /dev/input the right owner. Proven on the tablet.
- A controller that was on before Android started did not work until it was switched off and on. A script makes the missing files in /dev/input after Android's start, for game controllers only. Installed on the tablet, not confirmed there yet.
- Do not create the folder earlier than that, for example from outside. Our waydroid 1.6.3-1.1 did, and Android hung with a black window: see [fork-notes.md](fork-notes.md), 2026-12-25.

See if the files are there. It changes nothing. On the tablet:

```
sudo find /var/lib/waydroid/overlay -type f 
```

You should see: two lines, one ends in .rc and one in controllers.sh.

Take them out again, on the tablet:

```
sudo bash ~/gts7xl-tools/tools/waydroid-controller.sh remove 
```

Undo the controller setting, on the tablet:

```
waydroid prop set persist.waydroid.uevent false 
```

### 2.6 Remove

This deletes Android's apps and data, and the files of 2.5. Stop Android first (2.3).

On the tablet:

```
sudo systemctl stop waydroid-container 
```

On the tablet:

```
sudo pacman -Rns waydroid 
```

The list may only hold waydroid, lxc, libgbinder, libglibutil, python-gbinder and dnsmasq. If it holds anything else, answer n.

Restart the tablet. Then, on the tablet:

```
sudo rm -rf /var/lib/waydroid 
```

On the tablet:

```
rm -rf ~/.local/share/waydroid 
```

On the tablet:

```
rm -f ~/.local/share/applications/waydroid.*.desktop 
```

## 3. DroidLoom

Only when Waydroid has run well, or if you do not want Waydroid.

### 3.1 Install

Get the installer. On the tablet:

```
curl -fLO https://denialwm.github.io/droidloom/install.sh 
```

Install it with Google's apps, 1.5 GB. It also updates the whole system. Google's apps have to be chosen now: adding them later means starting over with empty data. On the tablet:

```
sh install.sh --gapps 
```

Without Google's apps, on the tablet:

```
sh install.sh 
```

The same rule for pacman's list: pulseaudio stays, no pipewire-pulse, otherwise answer n.

Ask its checker. On the tablet:

```
droidloom-doctor | grep Result 
```

You should see: `Result: READY (0 blockers)`. If not, run `droidloom-doctor` alone and read what it blocks on.

### 3.2 No start at every login

After its first start DroidLoom starts at every login by itself. If Android froze the tablet, it would freeze it again at every login. This file tells DroidLoom that the question is settled. Do it before the first start. On the tablet:

```
mkdir -p ~/.local/state/droidloom && touch ~/.local/state/droidloom/starts-at-login 
```

You should see: nothing.

### 3.3 Start

Stop Waydroid first (2.3). Then in Konsole on the tablet, not over ssh, and without sudo:

```
droidloomctl start --mode mobile 
```

It asks for your password in a window. The first time takes about 2 minutes.

You should see at the end: `Droidloom is running; Android is ready`.

Do this after every restart of the tablet, before you open an Android app. An app opened without it starts DroidLoom in desktop mode.

If the tablet freezes here: restart it. Android does not start by itself, because of 3.2.

Check 3.2. On the tablet:

```
systemctl --user is-enabled droidloom.service 
```

You should see: `disabled`. If you see `enabled`, on the tablet:

```
systemctl --user disable droidloom.service 
```

Open a first app and look at icons and small text. On the tablet:

```
droidloomctl launch com.android.settings 
```

If icons or text are broken, on the tablet:

```
droidloomctl renderer opengl 
```

Then close the app and open it again. Undo, on the tablet:

```
droidloomctl renderer automatic 
```

### 3.4 Sound

DroidLoom plays into PipeWire. The speakers belong to PulseAudio, and only its output "limited" protects them. `tools/droidloom-sound.sh` of this project connects the two. It was tried on a PC with test tones, not on the tablet.

Get it. On the tablet:

```
curl -fLO https://raw.githubusercontent.com/PunkUnity/gts7xl-mainline/47923c2944a7179bea295bc3e9e05b7cd289a88a/tools/droidloom-sound.sh 
```

If it says 404, that version of the project is not published yet.

Switch it on, without sudo. On the tablet:

```
bash droidloom-sound.sh 
```

You should see at the end: `SOUND-ON`. Start with a low volume. Android has no microphone with it.

Undo, on the tablet:

```
bash droidloom-sound.sh off 
```

If there is no sound, on the tablet:

```
systemctl --user status droidloom-sound --no-pager 
```

### 3.5 Stop, and updates

Stop Android. On the tablet:

```
droidloomctl stop 
```

Do that before every system update (guide, chapter 10). An update of DroidLoom stops Android and leaves it stopped. If it cannot stop it, the whole update ends without updating.

If Android does not start, on the tablet:

```
droidloomctl logs -n 500 
```

Android sees your folders Download, Pictures, Documents, Music and Movies, and it shares our kernel. Only install apps you trust. Games that need tilting do not work: Android gets no sensors.

### 3.6 Remove

On the tablet:

```
bash droidloom-sound.sh off 
```

On the tablet:

```
droidloomctl stop 
```

If you installed it with Google's apps, on the tablet:

```
sudo pacman -R droidloom-gapps droidloom-runtime droidloom-image droidloom-base droidloom-gui 
```

If you installed it without them, on the tablet:

```
sudo pacman -R droidloom-runtime droidloom-image droidloom-base droidloom-gui 
```

Take its package source out. On the tablet:

```
sudo sed -i '\#^Include = /etc/pacman.d/droidloom.conf$#d' /etc/pacman.conf 
```

On the tablet:

```
sudo rm /etc/pacman.d/droidloom.conf 
```

Leave the signing key in place. Denial's own packages are signed with the same key, and without it every system update stops with an error.

Android's apps and data, gone for good. On the tablet:

```
sudo rm -r /var/lib/droidloom /etc/droidloom 
```

### 3.7 The screen keyboard, and our own package

In release 71 the screen keyboard never opened in Plasma, Plasma Mobile included. DroidLoom tells KWin that a text field is active, but since version 2 of that protocol KWin waits for a second request to show the keyboard, and DroidLoom did not send it. A keyboard with keys does not need this.

droidloom-runtime 0.1.0-73.1 is release 73 with our patches; the Android image and the rest stay the official ones of the same release. Not tested: Android was not started with it on the tablet. What it changes, from its source:

- It asks for the screen keyboard.
- When memory is short, Android apps in the background end. Before, nothing in Android ended them.
- `droidloomctl stop` no longer waits behind an Android that hangs.
- A backup asks for the administrator password. Over ssh use sudo.
- The first start says that your folders are shared with Android.

An official release after 73 replaces our package at the next system update, and with it the fixes.

## 4. Switching between the two

Stop the one, then start the other: `waydroid session stop`, or `droidloomctl stop`. If Waydroid has no internet afterwards, stop it and start it again.
