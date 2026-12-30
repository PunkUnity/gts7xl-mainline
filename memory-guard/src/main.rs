//! Closes one app when memory runs out, before everything else stands still.
//!
//! Linux ends a program only when nothing at all can be freed any more. Long
//! before that it throws the code of running programs away and reads it back,
//! over and over: the screen stands still and nothing gets done. This program
//! looks once a second at how long the others waited for memory, and ends the
//! app that is worth the least: background apps first, then the biggest one.

use std::fs::{self, File};
use std::io::{self, Read, Seek};
use std::os::fd::{AsRawFd, FromRawFd, OwnedFd};
use std::process::Command;
use std::time::{Duration, Instant};

const CONFIG: &str = "/etc/memory-guard.conf";
const NOTIFY: &str = "/usr/lib/memory-guard/notify";
/// Android gives apps it keeps only to reopen them faster 900 and more, and old services 800.
const BACKGROUND: i32 = 700;
/// Who has this or less asked never to be ended. Denial has -1000.
const EXEMPT: i32 = -500;

#[derive(Clone, Debug, PartialEq)]
struct Settings {
    enabled: bool,
    /// Never act while more than this share of the memory is available.
    available: u64,
    /// How much of the time everything has to stand still, and for how long.
    stall: u64,
    seconds: u64,
    /// Do not end programs smaller than this, in MB. Background apps always count.
    smallest: u64,
    /// Seconds an app gets to save and close by itself before it is ended.
    grace: u64,
    keep: Vec<String>,
    first: Vec<String>,
}

impl Default for Settings {
    fn default() -> Self {
        let words = |text: &str| text.split_whitespace().map(str::to_owned).collect();
        Self {
            enabled: true,
            available: 12,
            stall: 50,
            seconds: 10,
            smallest: 100,
            grace: 5,
            keep: words(
                "init systemd* (sd-pam) dbus* sshd* login* agetty sudo su bash zsh fish tmux* \
                 NetworkManager wpa_supplicant tailscaled polkitd bluetoothd udisksd upowerd \
                 pulseaudio pipewire* wireplumber Xwayland Xorg sddm* plasmalogin* \
                 denial* kwin* plasma* kded* ksmserver startplasma* kscreenlocker* org_kde_powerde* maliit* \
                 xdg-* polkit-* gdm* lightdm* greetd* gnome-shell gnome-session* gnome-settings* mutter* gjs \
                 phoc phosh* sway* Hyprland* hyprland* labwc* weston* wayfire* niri* cosmic-* river cage \
                 xfwm4 xfce4-session xfdesktop cinnamon* mate-session lxqt-session openbox \
                 droidloom* waydroid* lxc-* system_server surfaceflinger zygote* app_process* \
                 servicemanager hwservicemanag* vndservicemana* lmkd netd vold logd healthd \
                 audioserver installd composer* android.hardwar* ndroid.systemui",
            ),
            first: Vec::new(),
        }
    }
}

impl Settings {
    /// A line that makes no sense is reported and left out, never fatal.
    fn parse(text: &str) -> (Self, Vec<String>) {
        let mut settings = Self::default();
        let mut wrong = Vec::new();
        for line in text.lines() {
            let line = line.split('#').next().unwrap_or_default().trim();
            if line.is_empty() {
                continue;
            }
            let (key, value) = line.split_once('=').unwrap_or((line, ""));
            let value = value.trim().trim_matches(['"', '\'']);
            let number = |low: u64, high: u64| {
                value.trim_end_matches('%').trim().parse().ok().filter(|n| (low..=high).contains(n))
            };
            let good = match key.trim() {
                "ENABLED" => match value {
                    "yes" => Some(settings.enabled = true),
                    "no" => Some(settings.enabled = false),
                    _ => None,
                },
                "AVAILABLE" => number(2, 40).map(|n| settings.available = n),
                "STALL" => number(10, 95).map(|n| settings.stall = n),
                "SECONDS" => number(2, 60).map(|n| settings.seconds = n),
                "SMALLEST" => number(0, 4000).map(|n| settings.smallest = n),
                "GRACE" => number(0, 30).map(|n| settings.grace = n),
                "KEEP" => Some(settings.keep.extend(value.split_whitespace().map(str::to_owned))),
                "FIRST" => Some(settings.first.extend(value.split_whitespace().map(str::to_owned))),
                _ => None,
            };
            if good.is_none() {
                wrong.push(line.to_owned());
            }
        }
        (settings, wrong)
    }

    fn load() -> Self {
        let (settings, wrong) = Self::parse(&fs::read_to_string(CONFIG).unwrap_or_default());
        for line in wrong {
            eprintln!("{CONFIG}: not understood, left out: {line}");
        }
        settings
    }
}

/// `*` at the end stands for anything. The kernel cuts names after 15 characters.
fn matches(names: &[String], name: &str) -> bool {
    names.iter().any(|wanted| match wanted.strip_suffix('*') {
        Some(start) => name.starts_with(start),
        None => wanted.chars().take(15).eq(name.chars()),
    })
}

/// In KiB.
#[derive(Clone, Copy, Debug, Default)]
struct Memory {
    total: u64,
    available: u64,
    swap_total: u64,
    swap_free: u64,
}

fn field(text: &str, name: &str) -> Option<u64> {
    text.lines()
        .find_map(|line| line.strip_prefix(name)?.strip_prefix(':'))?
        .split_ascii_whitespace()
        .next()?
        .parse()
        .ok()
}

impl Memory {
    fn parse(text: &str) -> Option<Self> {
        Some(Self {
            total: field(text, "MemTotal").filter(|n| *n > 0)?,
            available: field(text, "MemAvailable")?,
            swap_total: field(text, "SwapTotal")?,
            swap_free: field(text, "SwapFree")?,
        })
    }

    fn available_below(&self, percent: u64) -> bool {
        self.available * 100 < self.total * percent
    }

    fn swap_full(&self) -> bool {
        self.swap_free * 100 <= self.swap_total * 8
    }
}

/// Microseconds in which some, or all, programs waited for memory.
fn stalls(text: &str) -> Option<(u64, u64)> {
    let total = |kind: &str| {
        let line = text.lines().find(|line| line.starts_with(kind))?;
        line.split_once("total=")?.1.trim().parse().ok()
    };
    Some((total("some")?, total("full")?))
}

/// What the last seconds looked like, newest last: seconds covered, percent some, percent full.
#[derive(Default)]
struct History(Vec<(f64, f64, f64)>);

impl History {
    fn add(&mut self, seconds: f64, some: u64, full: u64) {
        let percent = |micros: u64| (micros as f64 / 10_000.0 / seconds).min(100.0);
        self.0.push((seconds, percent(some), percent(full)));
        // Enough for the longest setting: three times 60 seconds
        if self.0.len() > 200 {
            self.0.remove(0);
        }
    }

    /// Averages over the last `wanted` seconds, once that much has been seen.
    fn over(&self, wanted: f64) -> Option<(f64, f64)> {
        let (mut seconds, mut some, mut full) = (0.0, 0.0, 0.0);
        for (length, s, f) in self.0.iter().rev() {
            seconds += length;
            some += s * length;
            full += f * length;
            if seconds >= wanted * 0.95 {
                return Some((some / seconds, full / seconds));
            }
        }
        None
    }
}

/// Why an app has to go now, or `None`.
fn verdict(settings: &Settings, memory: &Memory, history: &History) -> Option<&'static str> {
    if !settings.enabled || !memory.available_below(settings.available) {
        return None;
    }
    let stall = settings.stall as f64;
    // Swap full and hardly anything available: it only gets worse from here
    if memory.swap_full() && memory.available_below(settings.available / 2) {
        if history.over(2.0).is_some_and(|(some, _)| some >= 10.0) {
            return Some("memory and swap are full");
        }
    }
    // With much swap left the kernel may still sort it out by itself
    let patience = if memory.swap_free * 4 > memory.swap_total { 2 } else { 1 };
    let (_, full) = history.over((settings.seconds * patience) as f64)?;
    if full >= stall {
        return Some("everything waits for memory");
    }
    // A program that keeps computing hides how much the others stand still
    let (some, full) = history.over(settings.seconds as f64 * 3.0)?;
    (some >= 95.0 && full >= stall / 2.0).then_some("programs wait for memory all the time")
}

#[derive(Clone, Debug, PartialEq)]
struct Process {
    pid: i32,
    name: String,
    score: i32,
    /// Memory and swap, in KiB.
    size: u64,
}

fn processes() -> Vec<Process> {
    let me = std::process::id() as i32;
    let Ok(entries) = fs::read_dir("/proc") else { return Vec::new() };
    entries
        .flatten()
        .filter_map(|entry| entry.file_name().to_str()?.parse().ok())
        .filter(|pid| *pid > 1 && *pid != me)
        .filter_map(|pid: i32| {
            // Neither file needs the memory lock of the process, so a stuck one does not hold us up
            let status = fs::read_to_string(format!("/proc/{pid}/status")).ok()?;
            let score = fs::read_to_string(format!("/proc/{pid}/oom_score_adj")).ok()?;
            Some(Process {
                pid,
                name: status.lines().next()?.strip_prefix("Name:")?.trim().to_owned(),
                score: score.trim().parse().ok()?,
                // Kernel threads have no such line
                size: field(&status, "VmRSS")? + field(&status, "VmSwap").unwrap_or(0),
            })
        })
        .collect()
}

/// The one to end: what the user named first, then background apps, then the biggest.
fn choose<'a>(settings: &Settings, all: &'a [Process]) -> Option<&'a Process> {
    let rank = |process: &Process| {
        if process.score <= EXEMPT || matches(&settings.keep, &process.name) {
            None
        } else if matches(&settings.first, &process.name) {
            Some(2)
        } else if process.score >= BACKGROUND {
            Some(1)
        } else {
            (process.size >= settings.smallest * 1024).then_some(0)
        }
    };
    all.iter()
        .filter_map(|process| Some((rank(process)?, process)))
        .max_by_key(|(rank, process)| (*rank, process.size))
        .map(|(_, process)| process)
}

/// After a background app the next one goes too, as long as there is no room yet.
fn next_background(settings: &Settings, memory: &Memory, last: &Process, all: &[Process]) -> Option<Process> {
    if last.score < BACKGROUND || !memory.available_below(settings.available) {
        return None;
    }
    choose(settings, all).filter(|next| next.score >= BACKGROUND).cloned()
}

/// Ends the process and waits until its memory is free. As on every UNIX it is asked first,
/// SIGTERM, so that it can save. SIGKILL follows only if it is still there after `grace` seconds.
/// Background Android apps have saved already: for them `grace` is 0.
fn end(process: &Process, grace: u64) -> io::Result<()> {
    unsafe {
        let fd = libc::syscall(libc::SYS_pidfd_open, process.pid, 0);
        if fd < 0 {
            return Err(io::Error::last_os_error());
        }
        let fd = OwnedFd::from_raw_fd(fd as i32);
        // The number may belong to another program by now
        let name = fs::read_to_string(format!("/proc/{}/comm", process.pid))?;
        if name.trim() != process.name {
            return Err(io::Error::from(io::ErrorKind::NotFound));
        }
        for (signal, wait) in [(libc::SIGTERM, grace), (libc::SIGKILL, 3)] {
            if signal == libc::SIGTERM && grace == 0 {
                continue;
            }
            let null = std::ptr::null::<libc::siginfo_t>();
            if libc::syscall(libc::SYS_pidfd_send_signal, fd.as_raw_fd(), signal, null, 0) != 0 {
                return Err(io::Error::last_os_error());
            }
            // Frees the memory at once, even if the process itself is stuck. While it still
            // saves, the kernel refuses this and nothing happens
            libc::syscall(libc::SYS_process_mrelease, fd.as_raw_fd(), 0);
            let mut poll = libc::pollfd { fd: fd.as_raw_fd(), events: libc::POLLIN, revents: 0 };
            if libc::poll(&raw mut poll, 1, wait as i32 * 1000) > 0 {
                break;
            }
        }
    }
    Ok(())
}

/// Reads a file of /proc again and again without opening it again.
struct Source(File, String);

impl Source {
    fn open(path: &str) -> io::Result<Self> {
        Ok(Self(File::open(path)?, String::with_capacity(8192)))
    }

    fn read(&mut self) -> io::Result<&str> {
        self.1.clear();
        self.0.rewind()?;
        self.0.read_to_string(&mut self.1)?;
        Ok(&self.1)
    }
}

fn watch() -> io::Result<()> {
    let settings = Settings::load();
    unsafe {
        // Stay in memory and get to run while the others wait
        if libc::mlockall(libc::MCL_CURRENT | libc::MCL_FUTURE) != 0 {
            eprintln!("cannot stay in memory: {}", io::Error::last_os_error());
        }
        libc::setpriority(libc::PRIO_PROCESS, 0, -20);
    }
    let mut meminfo = Source::open("/proc/meminfo")?;
    let mut pressure = Source::open("/proc/pressure/memory")?;
    let lost = || io::Error::other("the kernel's numbers look different than expected");
    let mut memory = Memory::parse(meminfo.read()?).ok_or_else(lost)?;
    println!(
        "{}: acts below {} % available ({} MB) when everything waits {} % of {} seconds. Swap {} MB",
        if settings.enabled { "watching" } else { "switched off in the settings" },
        settings.available,
        memory.total * settings.available / 102_400,
        settings.stall,
        settings.seconds,
        memory.swap_total / 1024
    );
    let mut history = History::default();
    let mut before = (stalls(pressure.read()?).ok_or_else(lost)?, Instant::now());
    let mut nobody = 0_u32;
    let mut messages: Vec<std::process::Child> = Vec::new();
    loop {
        std::thread::sleep(Duration::from_secs(1));
        messages.retain_mut(|message| matches!(message.try_wait(), Ok(None)));
        let now = (stalls(pressure.read()?).ok_or_else(lost)?, Instant::now());
        memory = Memory::parse(meminfo.read()?).unwrap_or(memory);
        history.add(
            (now.1 - before.1).as_secs_f64().max(0.001),
            now.0 .0.saturating_sub(before.0 .0),
            now.0 .1.saturating_sub(before.0 .1),
        );
        before = now;
        let Some(reason) = verdict(&settings, &memory, &history) else { continue };
        let mut all = processes();
        let numbers = format!(
            "{} of {} MB available, {} of {} MB swap free",
            memory.available / 1024,
            memory.total / 1024,
            memory.swap_free / 1024,
            memory.swap_total / 1024
        );
        let Some(mut victim) = choose(&settings, &all).cloned() else {
            if nobody % 30 == 0 {
                println!("{reason} ({numbers}), but there is no app to close");
            }
            nobody += 1;
            continue;
        };
        nobody = 0;
        let result = loop {
            let result = end(&victim, if victim.score >= BACKGROUND { 0 } else { settings.grace });
            println!(
                "{reason} ({numbers}): {} {} ({}), {} MB, score {}",
                if result.is_ok() { "closed" } else { "could not close" },
                victim.name,
                victim.pid,
                victim.size / 1024,
                victim.score
            );
            // One background app is seldom enough, and nobody misses them: go on until there is room
            memory = Memory::parse(meminfo.read()?).unwrap_or(memory);
            all.retain(|process| process.pid != victim.pid);
            match next_background(&settings, &memory, &victim, &all) {
                Some(next) => victim = next,
                None => break result,
            }
        };
        if result.is_ok() && victim.score < BACKGROUND {
            let size = (victim.size / 1024).to_string();
            messages.extend(Command::new(NOTIFY).arg(&victim.name).arg(size).spawn());
        }
        // Judge what comes next without the wait that led to this
        history = History::default();
        before = (stalls(pressure.read()?).ok_or_else(lost)?, Instant::now());
    }
}

/// What would go now, without ending anything.
fn list() {
    let settings = Settings::load();
    let mut all = processes();
    println!("If memory ran out now, apps would close in this order:");
    for number in 1..=5 {
        let Some(next) = choose(&settings, &all).cloned() else { break };
        println!("{number}. {} ({} MB)", next.name, next.size / 1024);
        all.retain(|process| process.pid != next.pid);
    }
}

fn main() {
    match std::env::args().nth(1).as_deref() {
        None => {
            if let Err(error) = watch() {
                eprintln!("stopped: {error}");
                std::process::exit(1);
            }
        }
        Some("list") => list(),
        Some(_) => {
            eprintln!("memory-guard        watch, as a service\nmemory-guard list   show what would be closed first");
            std::process::exit(2);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const GB: u64 = 1024 * 1024;

    fn memory(available: u64, swap_free: u64) -> Memory {
        Memory { total: 5532 * 1024, available: available * 1024, swap_total: 5532 * 1024, swap_free: swap_free * 1024 }
    }

    fn history(seconds: usize, some: u64, full: u64) -> History {
        let mut history = History::default();
        for _ in 0..seconds {
            history.add(1.0, some * 10_000, full * 10_000);
        }
        history
    }

    fn process(pid: i32, name: &str, score: i32, mb: u64) -> Process {
        Process { pid, name: name.into(), score, size: mb * 1024 }
    }

    #[test]
    fn waits_until_it_is_really_stuck() {
        let settings = Settings::default();
        let judge = |m: Memory, h: &History| verdict(&settings, &m, h);
        assert_eq!(judge(memory(300, 1000), &history(9, 90, 80)), None, "too short");
        assert!(judge(memory(300, 1000), &history(10, 90, 80)).is_some());
        assert_eq!(judge(memory(300, 4000), &history(18, 90, 80)), None, "much swap left");
        assert!(judge(memory(300, 4000), &history(20, 90, 80)).is_some());
        assert_eq!(judge(memory(300, 4000), &history(30, 40, 20)), None, "slow, not stuck");
        assert_eq!(judge(memory(2000, 4000), &history(30, 100, 100)), None, "memory is there");
        assert_eq!(judge(memory(300, 4000), &History::default()), None);
        // A game that keeps a core busy while the desktop stands still
        assert_eq!(judge(memory(300, 4000), &history(28, 97, 30)), None);
        assert!(judge(memory(300, 4000), &history(30, 97, 30)).is_some());
        assert_eq!(judge(memory(300, 4000), &history(60, 97, 10)), None, "only the cleaner is busy");
    }

    #[test]
    fn full_swap_is_quicker() {
        let settings = Settings::default();
        assert!(verdict(&settings, &memory(250, 200), &history(2, 15, 2)).is_some());
        assert_eq!(verdict(&settings, &memory(250, 200), &history(2, 2, 0)), None, "nobody waits");
        assert_eq!(verdict(&settings, &memory(600, 200), &history(2, 15, 2)), None);
        let none = Memory { swap_total: 0, swap_free: 0, ..memory(250, 0) };
        assert!(verdict(&settings, &none, &history(2, 15, 2)).is_some(), "no swap at all");
        let off = Settings { enabled: false, ..Settings::default() };
        assert_eq!(verdict(&off, &memory(100, 0), &history(60, 100, 100)), None);
    }

    /// Starts a shell with `script`, ends it, and says how it ended and after how many seconds.
    fn ended(script: &str, grace: u64) -> (Option<i32>, Option<i32>, f64) {
        use std::os::unix::process::ExitStatusExt;
        let mut child = Command::new("bash").args(["-c", script]).spawn().unwrap();
        std::thread::sleep(Duration::from_millis(400));
        let start = Instant::now();
        end(&process(child.id() as i32, "bash", 0, 1), grace).unwrap();
        let seconds = start.elapsed().as_secs_f64();
        let status = child.wait().unwrap();
        (status.code(), status.signal(), seconds)
    }

    #[test]
    fn asks_before_it_ends() {
        let saves = "trap 'sleep 1; exit 7' TERM; while :; do sleep 0.1; done";
        let (code, _, seconds) = ended(saves, 5);
        assert!(code == Some(7) && seconds < 3.0, "it saves and closes by itself: {code:?} {seconds}");
        let (_, signal, seconds) = ended("while :; do sleep 0.1; done", 5);
        assert!(signal == Some(libc::SIGTERM) && seconds < 1.0, "nothing to save: {signal:?} {seconds}");
        let (_, signal, seconds) = ended("trap '' TERM; while :; do sleep 0.1; done", 2);
        assert!(signal == Some(libc::SIGKILL) && (1.9..3.0).contains(&seconds), "does not listen: {signal:?} {seconds}");
        let (_, signal, seconds) = ended(saves, 0);
        assert!(signal == Some(libc::SIGKILL) && seconds < 1.0, "background: {signal:?} {seconds}");
    }

    #[test]
    fn every_allowed_setting_can_act() {
        for seconds in [2, 10, 31, 60] {
            for (stall, some, full) in [(10, 90, 90), (95, 100, 100)] {
                let settings = Settings { seconds, stall, ..Settings::default() };
                assert!(verdict(&settings, &memory(200, 5000), &history(200, some, full)).is_some(), "{seconds} {stall}");
            }
        }
    }

    #[test]
    fn background_apps_go_until_there_is_room() {
        let settings = Settings::default();
        let all = [process(5, "game", 0, 2000), process(6, "old", 900, 80), process(7, "older", 950, 90)];
        let next = |available, last: &Process, all: &[Process]| {
            next_background(&settings, &memory(available, 3000), last, all).map(|p| p.pid)
        };
        assert_eq!(next(200, &all[2], &all[..2]), Some(6));
        assert_eq!(next(900, &all[2], &all[..2]), None, "there is room");
        assert_eq!(next(200, &all[1], &all[..1]), None, "the game gets its own chance");
        assert_eq!(next(200, &all[0], &all[1..]), None);
    }

    #[test]
    fn long_gaps_count_as_time() {
        // The guard itself did not get to run for twenty seconds
        let mut history = History::default();
        history.add(20.0, 19_500_000, 18_000_000);
        assert!(verdict(&Settings::default(), &memory(200, 3000), &history).is_some());
    }

    #[test]
    fn background_first_then_the_biggest() {
        let settings = Settings::default();
        let mut all = vec![
            process(10, "deniald", -1000, 900),
            process(11, "system_server", 0, 800),
            process(12, "plasmashell", 200, 700),
            process(13, ".metalstorm", 0, 2500),
            process(14, "brave", 300, 600),
            process(15, "d.process.gapps", 905, 150),
            process(16, "android.vending", 940, 250),
            process(17, "konsole", 200, 60),
        ];
        let mut order = Vec::new();
        while let Some(next) = choose(&settings, &all).cloned() {
            all.retain(|p| p.pid != next.pid);
            order.push(next.pid);
        }
        assert_eq!(order, [16, 15, 13, 14]);
        let wish = Settings { first: vec!["brave*".into()], ..Settings::default() };
        assert_eq!(choose(&wish, &[process(1, "java", 200, 3000), process(2, "brave", 300, 200)]).unwrap().pid, 2);
    }

    #[test]
    fn names() {
        let names = |t: &str| t.split(' ').map(str::to_owned).collect::<Vec<_>>();
        assert!(matches(&names("denial*"), "deniald"));
        assert!(!matches(&names("denial"), "deniald"));
        assert!(matches(&names("hermes-worker-service"), "hermes-worker-s"));
        assert!(!matches(&[], "java"));
    }

    #[test]
    fn settings_file() {
        let (s, wrong) = Settings::parse("# note\nAVAILABLE=15 %\nSTALL = 60\nKEEP=\"java hestia*\"\nSECONDS=0\nfoo\nENABLED=no # off\n");
        assert_eq!((s.available, s.stall, s.seconds, s.enabled), (15, 60, 10, false));
        assert!(matches(&s.keep, "java") && matches(&s.keep, "hestia-app") && matches(&s.keep, "deniald"));
        assert_eq!(wrong, ["SECONDS=0", "foo"]);
        assert_eq!(Settings::parse("").0, Settings::default());
    }

    #[test]
    fn kernel_files() {
        let m = Memory::parse("MemTotal: 5664768 kB\nMemFree: 1 kB\nMemAvailable:  200000 kB\nSwapTotal: 2097152 kB\nSwapFree: 1000 kB\n").unwrap();
        assert!(m.available_below(4) && m.swap_full() && m.total > 5 * GB);
        assert_eq!(stalls("some avg10=0.00 avg60=0.00 avg300=0.00 total=12\nfull avg10=0.00 avg60=0.00 avg300=0.00 total=7\n"), Some((12, 7)));
        assert_eq!(Memory::parse("MemTotal: 5\n").map(|m| m.total), None);
    }
}
