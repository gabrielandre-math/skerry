// What this computer has, which level of the islands suits it, and what would make it better.
// Nothing here needs root nor any optional program, and a card that is asleep is left asleep.
//   full: the video as it is, light running along the border, the whole glass, the screens' colours worked out.
//   light: a smaller video at half the frames, at rest under the windows, with a thinner glass and the border still.
//   low: the photograph in place of the video, the thinnest glass, each screen with its own colours.
use crate::nvml::Nvml;
use crate::util::{cpath, home, hypr, out, read, which};
use serde_json::{Value, json};
use std::path::{Path, PathBuf};

/// Made and tested with these: older ones miss parts that the islands ask for.
const HYPRLAND: (u32, u32) = (0, 57);
const OMARCHY: (u32, u32) = (4, 6);

/// Where the files of the system are; the tests give a computer of their own.
fn at(path: &str) -> String {
    std::env::var("SKERRY_ROOT").unwrap_or_default() + path
}
pub fn library(name: &str) -> String {
    if at("").is_empty() { name.into() } else { at("/lib/") + name }
}
fn line(path: &str) -> String {
    read(path).trim().to_string()
}
fn number(path: &str) -> u64 {
    line(path).parse().unwrap_or(0)
}
fn names(dir: &str) -> Vec<String> {
    let mut all: Vec<String> = std::fs::read_dir(dir).into_iter().flatten().flatten().map(|e| e.file_name().to_string_lossy().into_owned()).collect();
    all.sort();
    all
}
fn last(link: &str) -> String {
    std::fs::canonicalize(link).ok().and_then(|p| Some(p.file_name()?.to_string_lossy().into_owned())).unwrap_or_default()
}

#[derive(Default)]
struct Card { at: String, id: String, maker: &'static str, kind: &'static str, name: String, memory: u64, driver: String, slot: String, node: String, plugged: usize, inner: usize, first: bool, asleep: bool, main: bool }

/// What the list of devices calls it: the name in brackets when there is one.
fn known(vendor: &str, device: &str) -> String {
    let all = read(&at("/usr/share/hwdata/pci.ids"));
    let mut ours = false;
    for l in all.lines() {
        if !l.starts_with(['\t', '#']) {
            if ours {
                break;
            }
            ours = l.starts_with(vendor);
        } else if ours && let Some(n) = l.strip_prefix('\t').filter(|l| !l.starts_with('\t')).and_then(|l| l.strip_prefix(device)) {
            let n = n.trim();
            return n.rsplit_once('[').and_then(|(_, n)| n.strip_suffix(']')).unwrap_or(n).into();
        }
    }
    String::new()
}

fn cards() -> Vec<Card> {
    let drm = at("/sys/class/drm");
    let all = names(&drm);
    let mut cards: Vec<Card> = Vec::new();
    for n in all.iter().filter(|n| n.strip_prefix("card").is_some_and(|d| !d.is_empty() && d.bytes().all(|c| c.is_ascii_digit()))) {
        let dev = format!("{drm}/{n}/device");
        let hex = |f: &str| line(&format!("{dev}/{f}")).trim_start_matches("0x").to_lowercase();
        let (vendor, id, slot, driver) = (hex("vendor"), hex("device"), last(&dev), last(&format!("{dev}/driver")));
        let mut c = Card { at: n.clone(), slot, driver, first: line(&format!("{dev}/boot_vga")) == "1", asleep: line(&format!("{dev}/power/runtime_status")) == "suspended", ..Card::default() };
        c.node = all.iter().filter(|r| r.starts_with("renderD")).find(|r| last(&format!("{drm}/{r}/device")) == c.slot).map(|r| at("/dev/dri/") + r).unwrap_or_default();
        for o in all.iter().filter(|o| o.starts_with(&format!("{n}-")) && line(&format!("{drm}/{o}/status")) == "connected") {
            c.plugged += 1;
            c.inner += ["eDP", "LVDS", "DSI"].iter().any(|k| o[n.len() + 1..].starts_with(k)) as usize;
        }
        (c.maker, c.kind) = match vendor.as_str() {
            "10de" => ("NVIDIA", "dedicated"),
            // Only what is on a board of its own sleeps or has a limit of power; its table of measures is of the first family.
            "1002" => ("AMD", if c.asleep || own_board(&dev) { "dedicated" } else { "integrated" }),
            "8086" => ("Intel", if c.slot == "0000:00:02.0" { "integrated" } else { "dedicated" }),
            _ => ("", "virtual"),
        };
        if c.maker == "AMD" && c.kind == "dedicated" && !c.asleep {
            c.memory = number(&format!("{dev}/mem_info_vram_total")) >> 20;
        }
        if !c.maker.is_empty() {
            let n = known(&vendor, &id);
            c.name = if n.is_empty() { c.maker.into() } else if n.starts_with(c.maker) { n } else { format!("{} {n}", c.maker) };
        }
        c.id = id;
        cards.push(c);
    }
    // The same choice Hyprland makes: the one asked for, the one with the laptop's own screen, the one the computer started on.
    let asked = std::env::var("AQ_DRM_DEVICES").unwrap_or_default();
    let asked = asked.split(':').filter(|s| !s.is_empty()).find_map(|p| cards.iter().position(|c| c.at == last(&at(p))));
    let most = |f: fn(&Card) -> usize| cards.iter().enumerate().filter(|(_, c)| f(c) > 0).max_by_key(|(i, c)| (f(c), std::cmp::Reverse(*i))).map(|(i, _)| i);
    let main = asked.or_else(|| most(|c| c.inner)).or_else(|| most(|c| c.first as usize)).or_else(|| most(|c| c.plugged)).unwrap_or(0);
    if let Some(c) = cards.get_mut(main) {
        c.main = true;
    }
    cards
}
fn own_board(dev: &str) -> bool {
    match std::fs::read(format!("{dev}/gpu_metrics")).ok().and_then(|b| b.get(2).copied()) {
        Some(family) => family == 1,
        None => names(&format!("{dev}/hwmon")).iter().any(|h| Path::new(&format!("{dev}/hwmon/{h}/power1_cap")).exists()),
    }
}

/// The readings of a card that tells them in files, as amdgpu does. Intel keeps its own behind root.
pub struct Meter { name: String, dev: String, sensors: String, shares: bool }

impl Meter {
    pub fn find() -> Option<Meter> {
        let c = cards().into_iter().find(|c| c.main && c.maker == "AMD" && !c.asleep)?;
        let dev = format!("{}/{}/device", at("/sys/class/drm"), c.at);
        let sensors = names(&format!("{dev}/hwmon")).first().map(|h| format!("{dev}/hwmon/{h}")).unwrap_or_default();
        Path::new(&format!("{dev}/gpu_busy_percent")).exists().then_some(Meter { name: c.name, dev, sensors, shares: c.kind == "integrated" })
    }
    pub fn read(&self) -> crate::nvml::Card {
        let of = |f: &str| number(&format!("{}/{f}", self.dev)) as f64;
        let feel = |f: &str| number(&format!("{}/{f}", self.sensors)) as f64;
        // An integrated card has little of its own and takes the rest from the computer's memory.
        let memory = |f: &str| ((of(&format!("mem_info_vram_{f}")) + if self.shares { of(&format!("mem_info_gtt_{f}")) } else { 0.0 }) / 1048576.0).round();
        let power = feel("power1_average").max(feel("power1_input"));
        crate::nvml::Card { name: self.name.clone(), usage: of("gpu_busy_percent"), temp: (feel("temp1_input") / 1000.0).round(), used: memory("used"), total: memory("total"), power: (power / 10000.0).round() / 100.0, clock: (feel("freq1_input") / 1e6).round(), fan: (feel("pwm1") / 2.55).round() }
    }
}
/// The NVIDIA card of a laptop that sleeps is not asked anything: the question alone would wake it.
pub fn nvidia_sleeps() -> bool {
    cards().iter().any(|c| c.maker == "NVIDIA" && c.asleep)
}

/// Does this node read H.264 through VA-API? Asked of the driver itself, in a process apart: a broken one only loses itself.
fn vaapi(node: &str) -> bool {
    type P = *mut libc::c_void;
    unsafe fn ask(node: &str) -> Option<bool> {
        unsafe {
            let open = |n: &str| Some(libc::dlopen(cpath(Path::new(&library(n))).as_ptr(), libc::RTLD_NOW | libc::RTLD_GLOBAL)).filter(|p| !p.is_null());
            let sym = |l: P, n: &std::ffi::CStr| Some(libc::dlsym(l, n.as_ptr())).filter(|p| !p.is_null());
            let (va, drm) = (open("libva.so.2")?, open("libva-drm.so.2")?);
            let display: extern "C" fn(i32) -> P = std::mem::transmute(sym(drm, c"vaGetDisplayDRM")?);
            let start: extern "C" fn(P, *mut i32, *mut i32) -> i32 = std::mem::transmute(sym(va, c"vaInitialize")?);
            let most: extern "C" fn(P) -> i32 = std::mem::transmute(sym(va, c"vaMaxNumEntrypoints")?);
            let list: extern "C" fn(P, i32, *mut i32, *mut i32) -> i32 = std::mem::transmute(sym(va, c"vaQueryConfigEntrypoints")?);
            let fd = libc::open(cpath(Path::new(node)).as_ptr(), libc::O_RDWR | libc::O_CLOEXEC);
            let (mut a, mut b, mut n) = (0, 0, 0);
            let d = display(fd);
            if fd < 0 || d.is_null() || start(d, &mut a, &mut b) != 0 {
                return None;
            }
            let mut ways = vec![0; most(d).max(1) as usize];
            // Profile 7 is H.264 High, and entry 1 is reading a whole stream.
            Some(list(d, 7, ways.as_mut_ptr(), &mut n) == 0 && ways.iter().take(n.max(0) as usize).any(|w| *w == 1))
        }
    }
    if node.is_empty() {
        return false;
    }
    unsafe {
        let pid = libc::fork();
        if pid == 0 {
            libc::setenv(c"LIBVA_MESSAGING_LEVEL".as_ptr(), c"0".as_ptr(), 1);
            let nowhere = libc::open(c"/dev/null".as_ptr(), libc::O_RDWR);
            libc::dup2(nowhere, 1);
            libc::dup2(nowhere, 2);
            libc::alarm(4);
            libc::_exit(if ask(node) == Some(true) { 0 } else { 1 });
        }
        let mut s = 0;
        pid > 0 && libc::waitpid(pid, &mut s, 0) == pid && libc::WIFEXITED(s) && libc::WEXITSTATUS(s) == 0
    }
}

pub struct Machine { cards: Vec<Card>, decode: &'static str, memory: u64, cores: usize, virtual_: bool, battery: Option<(u64, bool)>, screens: Vec<Value> }

impl Machine {
    pub fn read() -> Machine {
        let mut cards = cards();
        let mut decode = "none";
        if let Some(c) = cards.iter_mut().find(|c| c.maker == "NVIDIA" && !c.asleep && c.driver != "nouveau")
            && let Some(n) = Nvml::open(&library("libnvidia-ml.so.1"))
        {
            if let Some(r) = n.read() {
                c.name = r.name;
                c.memory = r.total as u64;
            }
            let reader = unsafe { libc::dlopen(cpath(Path::new(&library("libnvcuvid.so.1"))).as_ptr(), libc::RTLD_LAZY) };
            if c.main && !reader.is_null() && n.decodes() {
                decode = "nvdec";
            }
        }
        if decode == "none" && let Some(c) = cards.iter().find(|c| c.main && !c.maker.is_empty()) && vaapi(&c.node) {
            decode = "vaapi";
        }
        let info = read(&at("/proc/cpuinfo"));
        let kb = |k: &str| read(&at("/proc/meminfo")).lines().find_map(|l| l.strip_prefix(k)?.trim().split(' ').next()?.parse::<u64>().ok()).unwrap_or(0);
        let mut screens = hypr("j/monitors").and_then(|t| serde_json::from_str::<Vec<Value>>(&t).ok()).unwrap_or_default();
        screens.sort_by_key(|m| m["id"].as_i64());
        let screens = screens.iter().map(|m| json!({ "name": m["name"], "width": m["width"], "height": m["height"], "scale": m["scale"], "rate": (m["refreshRate"].as_f64().unwrap_or(0.0) * 100.0).round() / 100.0 })).collect();
        Machine { cards, decode, memory: kb("MemTotal:") >> 10, cores: info.lines().filter(|l| l.starts_with("processor")).count(), virtual_: info.lines().any(|l| l.starts_with("flags") && l.split(' ').any(|f| f == "hypervisor")), battery: battery(), screens }
    }

    fn main(&self) -> Option<&Card> {
        self.cards.iter().find(|c| c.main && c.kind != "virtual")
    }

    /// The level for this computer on the wall socket, and what decided it.
    fn suits(&self) -> (&'static str, &'static str) {
        let Some(c) = self.main() else { return ("low", "card") };
        let dots: f64 = self.screens.iter().map(|m| m["width"].as_f64().unwrap_or(0.0) * m["height"].as_f64().unwrap_or(0.0) * m["rate"].as_f64().unwrap_or(0.0)).sum();
        if self.decode == "none" {
            ("low", "decode")
        } else if self.memory < 6000 {
            ("low", "memory")
        } else if c.kind == "integrated" {
            // Two 4K screens at 60 Hz, or one at 120.
            if dots > 0.95e9 { ("low", "screens") } else { ("light", "integrated") }
        } else if c.memory > 0 && c.memory < 3500 {
            ("light", "video")
        } else if self.memory < 12000 {
            ("light", "memory")
        } else {
            ("full", "strong")
        }
    }
    fn on_battery(&self) -> bool {
        self.battery.is_some_and(|(_, on)| on)
    }
    /// The level for now: one below while the battery is in use.
    pub fn level(&self) -> &'static str {
        match (self.suits().0, self.on_battery()) {
            ("full", true) => "light",
            ("light", true) => "low",
            (l, _) => l,
        }
    }

    /// Only what is missing here and can be had here. The command is left out when there is none to offer.
    fn advice(&self) -> Vec<Value> {
        let mut all = Vec::new();
        let mut say = |id: &str, state: &str, command: Option<Vec<String>>| {
            let mut v = json!({ "id": id, "state": state });
            if let Some(c) = command {
                v["command"] = json!(c);
            }
            all.push(v);
        };
        let terminal = |what: String| (which("omarchy-launch-floating-terminal-with-presentation")).then(|| vec!["omarchy-launch-floating-terminal-with-presentation".into(), what]);
        let install = |package: &str| if which("omarchy-pkg-add") { terminal(format!("omarchy-pkg-add {package}")) } else { None };
        let prefs: Value = serde_json::from_str(&read(&format!("{}/.config/omarchy/skerry/settings.json", home()))).unwrap_or_default();
        let (chosen, best) = (prefs["power"].as_str().unwrap_or("auto"), self.suits().0);
        if chosen == "full" && best != "full" || chosen == "light" && best == "low" {
            say("level", "heavy", Some(vec![format!("{}/.local/bin/skerry", home()), "level".into(), "auto".into()]));
        }
        if self.decode == "none" && let Some(c) = self.main() {
            // One package for each maker; with it already in, there is nothing to install.
            let package = match (c.maker, c.driver.as_str()) {
                ("NVIDIA", "nouveau") => None,
                ("NVIDIA", _) => Some("nvidia-utils".to_string()),
                ("AMD", _) => Some("mesa".into()),
                _ => Some(out(&["omarchy-hw-intel-vaapi-driver"]).lines().next().unwrap_or("").to_string()),
            };
            match package {
                None => say("driver", "other", None),
                Some(p) if p.is_empty() => {}
                Some(p) if package_of(&p).is_some() => say("driver", "mute", None),
                Some(p) => say("driver", "missing", install(&p)),
            }
        }
        let low = self.level() == "low" && chosen != "full" && chosen != "light" || chosen == "low";
        if !which("owe") {
            if !low {
                say("player", "missing", install("owe"));
            }
        } else if !low && !which("ffmpeg") {
            say("ffmpeg", "missing", install("ffmpeg"));
        }
        let version = |t: String| -> Option<(u32, u32)> {
            let mut p = t.trim_start_matches('v').split(['.', '-']);
            Some((p.next()?.parse().ok()?, p.next()?.parse().ok()?))
        };
        let update = || if which("omarchy-update") { terminal("omarchy-update".into()) } else { None };
        if package_of("omarchy").and_then(version).is_some_and(|v| v < OMARCHY) {
            say("omarchy", "old", update());
        } else if version(hyprland()).is_some_and(|v| v < HYPRLAND) {
            say("hyprland", "old", update());
        }
        if let Some(p) = plugins() && !p.iter().any(|n| n == "hyprbars") {
            match package_of("omarchy-hyprland-titlebars") {
                Some(_) => say("bars", "off", None),
                None => say("bars", "missing", install("omarchy-hyprland-titlebars")),
            }
        }
        if prefs["font"] != "omarchy" && !font("Inter") {
            say("font", "missing", install("inter-font"));
        }
        // The repair of crashes works with an agent, which reads the trace and works closed in.
        if crate::repair::agent(true).is_some() {
            for (program, package) in [("gdb", "gdb"), ("bwrap", "bubblewrap")] {
                if !which(program) {
                    say(program, "missing", install(package));
                }
            }
        }
        all
    }

    fn tell(&self) -> Value {
        let cards: Vec<Value> = self.cards.iter().map(|c| json!({ "maker": c.maker, "kind": c.kind, "name": c.name, "memory": c.memory, "driver": c.driver, "main": c.main, "asleep": c.asleep })).collect();
        let programs: serde_json::Map<String, Value> = ["owe", "mpv", "ffmpeg", "gdb", "bwrap"].iter().map(|p| (p.to_string(), json!(which(p)))).collect();
        let (best, why) = self.suits();
        json!({
            "cards": cards, "decode": self.decode, "memory": self.memory, "cores": self.cores, "virtual": self.virtual_,
            "battery": self.battery.map(|(full, on)| json!({ "charge": full, "inUse": on })), "screens": self.screens,
            "hyprland": hyprland(), "omarchy": package_of("omarchy").unwrap_or_default(), "plugins": plugins().unwrap_or_default(),
            "programs": programs, "font": font("Inter"), "best": best, "why": why, "level": self.level(), "advice": self.advice(),
        })
    }
}

/// The battery that moves the computer, not the one of a mouse: how full, and whether it is what feeds it now.
fn battery() -> Option<(u64, bool)> {
    let dir = at("/sys/class/power_supply");
    let all: Vec<String> = names(&dir).into_iter().map(|n| format!("{dir}/{n}")).collect();
    let is = |s: &String, f: &str, v: &str| line(&format!("{s}/{f}")) == v;
    let b = all.iter().find(|s| is(s, "type", "Battery") && is(s, "present", "1") && !is(s, "scope", "Device"))?;
    let outside: Vec<&String> = all.iter().filter(|s| (is(s, "type", "Mains") || is(s, "type", "USB")) && !line(&format!("{s}/online")).is_empty()).collect();
    let fed = if outside.is_empty() { !is(b, "status", "Discharging") } else { outside.iter().any(|s| !is(s, "online", "0")) };
    Some((number(&format!("{b}/capacity")), !fed))
}
fn hyprland() -> String {
    hypr("j/version").and_then(|t| serde_json::from_str::<Value>(&t).ok()).and_then(|v| v["version"].as_str().map(String::from)).unwrap_or_default()
}
fn plugins() -> Option<Vec<String>> {
    let all: Vec<Value> = serde_json::from_str(&hypr("j/plugin list")?).ok()?;
    Some(all.iter().filter_map(|p| p["name"].as_str().map(String::from)).collect())
}
/// The version of an installed package, from the list pacman keeps.
fn package_of(name: &str) -> Option<String> {
    names(&at("/var/lib/pacman/local")).into_iter().find_map(|d| d.strip_prefix(name)?.strip_prefix('-').filter(|v| v.starts_with(|c: char| c.is_ascii_digit()) && v.matches('-').count() == 1).map(String::from))
}
fn font(name: &str) -> bool {
    fn look(dir: PathBuf, name: &str, deep: u8) -> bool {
        std::fs::read_dir(dir).into_iter().flatten().flatten().any(|e| {
            let n = e.file_name().to_string_lossy().into_owned();
            if e.path().is_dir() { deep > 0 && look(e.path(), name, deep - 1) } else { n.strip_prefix(name).is_some_and(|r| r.starts_with(['.', '-', 'V', '['])) }
        })
    }
    [at("/usr/share/fonts"), at("/usr/local/share/fonts"), format!("{}/.local/share/fonts", home())].into_iter().any(|d| look(d.into(), name, 3))
}

pub fn run() -> i32 {
    crate::util::emit(&Machine::read().tell());
    0
}
