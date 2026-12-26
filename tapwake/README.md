# gts7xl-tapwake

Double tap on the dark screen lights it.

The touch driver (`drivers/input/touchscreen/fts5cu56a.c`, patches 0173 and 0175) puts
the controller into its low power mode while the panel is off. There the controller finds
the double tap itself, and the driver reports it as `KEY_WAKEUP` on the input device
"STM FTS Double Tap". KWin does not light the screen for that key, on purpose
(`DpmsInputEventFilter` in KWin: the key also comes after a resume that nobody asked a
picture for). So this small program reads the key and asks PowerDevil for the screen:

    busctl --user call org.kde.Solid.PowerManagement /org/kde/Solid/PowerManagement org.kde.Solid.PowerManagement wakeup

After system sleep PowerDevil lights the screen by itself when a person woke the tablet,
the call is then a second one that changes nothing.

## Parts

- `gts7xl-tapwake.c`: `watch` is the service, `check` tells what is missing. Only the C
  library, so `tools/build-kernel.sh` builds it with the kernel's compiler.
- `gts7xl-tapwake.service`: a user service of the Plasma session.
- `70-gts7xl-tapwake.rules`: switches the double tap on (`power/wakeup` of the touch
  controller) and lets the logged-in user read the one key.
- `gts7xl-tapwake.install`: the package's hook.

`tools/build-kernel.sh` makes the package `gts7xl-tapwake` and `tools/install-kernel.sh`
installs it together with the kernel.

## On the tablet

    gts7xl-tapwake check
    journalctl --user -u gts7xl-tapwake -n 20 --no-pager

`check` ends with `TAPWAKE-OK` when every part is in place, and it shows how often
the touch controller has reported one since the start (one in system sleep can count twice). Every double tap that lit the screen is a line
in the journal.

Off: `sudo pacman -R gts7xl-tapwake`, then restart. The controller is then powered down in
system sleep, and with a dark screen it stays in normal mode. Until the restart the kernel
still reports the double tap, but nothing lights the screen while the tablet is awake.

## Tests

`tests/run.sh <program> [emulator]` runs the program against a made-up `/sys` and `/dev`,
a private session bus and a stand-in for PowerDevil (`fake_pd.c`, needs the headers of
libsystemd). Not on the tablet.
