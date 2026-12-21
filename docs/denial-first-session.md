# Galaxy Tab S7+ Wi-Fi | First Denial desktop test

This procedure targets the **Samsung Galaxy Tab S7+ Wi-Fi, SM‑T970**. The device name in the Linux sources is `gts7xlwifi`. The goal of the first test is a Linux desktop you can use with a keyboard, Wi‑Fi and a web browser. The tablet runs the Linux port’s kernel and Arch Linux ARM. Denial is the desktop you select after Linux starts.

## 1. Identify the tablet and the Linux release

1. On the tablet, open **Settings → About tablet**. Check that **Model number** is `SM-T970`.
2. Open **Settings → About tablet → Software information**. Write down your build number. This trial was planned against Samsung Android 13 build `T970XXS7DXH1`, referenced by the port. The November Google Play system update shown alongside it is a separate update.
3. On the PC, open the upstream release page. The full offline Linux installer is named **`gts7xlwifi-arch-twrp.zip`**. The maintainer reports testing a locally served installer on one tablet and says this published ZIP has yet to pass an end-to-end run. Its root filesystem includes GNOME. The smaller `gts7xlwifi-boot.img` contains only the installer environment.
4. If you download the full ZIP for review, leave it zipped. Open a terminal in the download directory, then run the checksum command below. Expect `gts7xlwifi-arch-twrp.zip: OK`. Use the release page above for other versions because each file has its own hash. [Pinned Linux prerelease](https://github.com/JeyKul/gts7xl-mainline/releases/tag/installer-47583986328) · [Upstream hardware and install notes](https://github.com/JeyKul/gts7xl-mainline#installing)

```sh
printf '%s  %s\n' \
  90e63ef8cb553205cfb36787bc4db4ad53c45ab265572178a84ddb84ad8bb414 \
  gts7xlwifi-arch-twrp.zip | sha256sum -c -
```

The checksum matches GitHub’s release metadata. A native installation also needs a documented recovery build for the model and firmware. The upstream ZIP expects TWRP. Its tagged source and release assets do not establish a verified first-time recovery install for this setup. Wait for that evidence before replacing partitions. Unlocking and installing Linux erase tablet data.

## 2. Rehearse Samsung Download Mode

You can check the PC connection before making any persistent changes. Use a USB cable that supports data, plugged directly into the PC. A keyboard or hub is unnecessary for this check. [SM‑T970 device instructions](https://wiki.lineageos.org/devices/gts7xlwifi/install/)

1. On a Linux PC, open a terminal. Run `lsusb` once with the tablet disconnected. If that command is missing on Arch Linux, install it with `sudo pacman -Syu --needed usbutils`.
2. On the tablet, swipe down twice from the top, tap the power icon, select **Power off**, and confirm. Wait until the screen goes black.
3. Plug the tablet directly into the PC. Hold **Volume Up + Volume Down + Power** together until a warning or **Download Mode** screen appears, then release all three buttons.
4. If you reach a warning screen first, follow its instruction for a **short press** to continue to Download Mode. If you see **Device unlock mode** as a long-press option, leave it alone for this rehearsal.
5. Run `lsusb` again. Look for a new Samsung USB entry. If you see nothing new, try another direct USB port or data cable.
6. To leave, hold **Power + Volume Down** for about 8–10 seconds. Release both as soon as the screen goes black. Let the tablet boot normally.

## 3. Boot the Linux desktop before installing Denial

Start here after the tablet boots its own Arch Linux ARM system and shows GNOME. If using upstream’s first-run credentials, change the password with `passwd` after logging in. Open **Console** from the GNOME applications screen. Connect to Wi‑Fi using the GNOME top-right menu and open a known website in the browser. Check typing and touch while you still have this desktop available.

From a checkout of this repository on the tablet, run the inventory as your desktop user. Save it so you can compare it after logging into Denial.

```sh
sh rootfs/denial-preflight.sh | tee "$HOME/denial-before.txt"
```

`/dev/dri/panel` is the tablet’s udev link to the display controller. The `renderD` entry is the separate GPU render device. Listing both helps diagnose a login that reaches the compositor but shows a black screen. Presence alone doesn’t establish successful rendering.

## 4. Install Denial from its signed repository

In the tablet’s Linux terminal, download the official repository setup. Review it with `less` and press **q** to return to the terminal. Run the downloaded script and read its confirmation screen before accepting. [Denial’s Arch Linux instructions](https://github.com/denialwm/denial/blob/main/docs/packaging/arch/INSTALL.md)

```sh
curl -fL --proto '=https' -o "$HOME/denial-repo-setup.sh" https://install.denialwm.org
less "$HOME/denial-repo-setup.sh"
sh "$HOME/denial-repo-setup.sh"
sudo pacman -Syu --needed denial
```

Read Pacman’s package list before answering **Proceed with installation?**. For this first desktop comparison, if the list includes `linux-gts7xl`, answer **n** and record its proposed versions. That package can write the boot partition as part of an upgrade. Plan that kernel update separately so you can isolate a desktop issue from a boot failure. If Pacman shows a signature or dependency error, save the exact output and stop the transaction.

To start Denial after installation, log out from GNOME. On the login screen, select your account, open the session picker (a gear icon in GNOME’s login manager), choose **Denial**, then enter your password. To return to GNOME, log out and select **GNOME** from the same picker.

## 5. Run the workday test checklist

| Test | What to do | What to record |
|---|---|---|
| Display | Log in, change brightness and rotate the tablet. | Whether the desktop stays visible and touch matches the screen orientation. |
| Keyboard and pointer | Type a paragraph, use copy and paste, scroll and right-click with the keyboard cover or USB keyboard and mouse. | Input device and each action that fails. |
| Wi‑Fi and browser | Join a network, load two HTTPS sites, switch tabs and download a small test file. | Whether networking and the download work without reconnecting. |
| Video and audio | Play a known web video at 720p. Check its audio, then test wired or Bluetooth headphones if available. | Smoothness, audio output selected and whether the controls work. |
| Battery and charge | Record the percentage. Connect a charger, wait a few minutes, then disconnect it. | Charging icon, status, percentage and whether the indicator clears on disconnect. |
| Lock and resume | Save your work, lock the session, then wake it. Try a short suspend with the charger disconnected. | Whether screen, keyboard, Wi‑Fi and sound return. The upstream port still lists suspend power drain as an issue. |
| External display | If you use a USB‑C monitor or dock, plug it in after you have confirmed the internal display works. | Whether the monitor is detected, mode selected and whether the internal screen stays usable. |

In Denial, rerun the inventory and save relevant log lines before switching sessions. Review text before sharing it because journal lines can include account names and local paths. [Upstream hardware status](https://github.com/JeyKul/gts7xl-mainline#status)

```sh
sh rootfs/denial-preflight.sh | tee "$HOME/denial-after.txt"
journalctl --user -b --no-pager -n 150 > "$HOME/denial-user-journal.txt"
```

## Rebuilding later with Linaro tooling

Use the existing tablet kernel for the first Denial session. For a later AArch64 cross-build, use Linaro’s current toolchain links. The port’s CI uses `aarch64-linux-gnu-gcc`. Record the exact Arm GNU Toolchain version and set `ARCH=arm64`, `CROSS_COMPILE` to the compiler’s prefix, and `CC` to the matching GCC. Check the kernel tree’s minimum tool versions before compiling. Archive the `.config`, image, device tree, module list and build log for each compiler so the results can be compared. [Linaro downloads](https://www.linaro.org/downloads/) · [Tablet kernel CI](https://github.com/JeyKul/gts7xl-mainline/blob/main/.github/workflows/build.yml)
