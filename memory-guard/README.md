# gts7xl-memory

Keeps the tablet running when memory runs out, whatever app, game or desktop is on.

## Why

Linux ends a program only when nothing at all can be freed any more. Long before that it
throws the code of running programs away and reads it back, over and over. The picture stands
still for minutes, and ssh does not answer either. It looks like a crash of the graphics.

DroidLoom makes it more likely. Android has a service that closes background apps when memory
is short, `lmkd`. The one in DroidLoom (up to release 75) only takes messages and closes nothing.

## Parts

- `src/main.rs`: `memory-guard`, the service. Once a second it reads how long all programs
  waited for memory (`/proc/pressure/memory`). When that is most of the time and little is
  available, it closes one app: background apps first, then the biggest. It asks first
  (SIGTERM) and ends the app after 5 seconds (SIGKILL). Android's background apps go at once.
  Programs of the system and of the desktops are never closed.
- `package/memory-guard.conf`: the settings, on the tablet in `/etc/memory-guard.conf`.
- `package/zram.conf`: compressed swap as large as the memory, lz4.
- `package/sysctl.conf`, `package/tmpfiles.conf`: the kernel frees memory a little earlier, and
  large pages are only for programs that ask for them.
- `lmkd/`: three patches that make DroidLoom's `lmkd` close background apps and pass Android's
  scores on to the kernel. GPL-3.0-or-later, like DroidLoom. The rest here is MIT.
- `package/droidloom`: puts that `lmkd` in, or the original back. A pacman hook does it again
  after each update of DroidLoom. When DroidLoom ships a working one, it stays untouched.

## Build and install

    bash memory-guard/build.sh

It needs rustup, git, bsdtar and zstd, on a PC or on the tablet. It fetches DroidLoom's source,
builds both programs and writes to `memory-guard/out/`:

- `gts7xl-memory-<version>-aarch64.pkg.tar.zst`, the package.
- `install-memory-guard.sh`, one script with the package inside. Run it on the tablet, or on a
  PC that reaches the tablet with `ssh tablet`. `T=user@address` in front names another one.

Take everything out again, then restart:

    bash install-memory-guard.sh undo

## On the tablet

    journalctl -b -u memory-guard     what it closed
    memory-guard list                 what would go first now

## Why not something that exists

- **systemd-oomd** ends whole control groups. DroidLoom cannot give each Android app a group of
  its own (its `docs/architecture.md`), so all of Android would go at once.
- **earlyoom** looks at free memory. With compressed swap that is low in normal use too.
- **Swap alone** only moves the point where everything stands still.

## Tests

`cargo test` in this folder: 10 tests of the choice and the timing.

In a virtual machine with the tablet's kind of memory: without it, all programs waited 46 to 89 %
of the time and nothing was closed. With it, one app closed and the desktop answered, the longest
wait was 0.14 s. Also tested there: background apps only, a program that is too big, a program
that saves its file when asked, two DroidLoom updates, a cut connection, undo and a restart.

On the tablet since 2026-12-30 with DroidLoom 75. Metalstorm loads and plays, where it had
stopped the tablet for more than 17 minutes the same morning. One afternoon is not a long test.

It does not help against a crash of the kernel or of the graphics driver.
