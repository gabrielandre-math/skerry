// The lights the kernel itself offers: with a colour, as on game controllers and on some notebooks, or with levels and
// nothing else. What is there to say something, a lock, the network, a disk, is left alone.
use super::hid::{sys, whole_of};
use super::{Lamp, Tones};
use crate::util::{capture, read};
use serde_json::{Value, json};
use std::io;
use std::path::{Path, PathBuf};
use std::process::Command;
use std::time::Duration;

/// Where its colour goes: all in one file, in the order the kernel says, or in three lights of one colour each.
#[derive(Clone, Debug, PartialEq)]
enum Ink { None, One([usize; 3], usize), Three([PathBuf; 2]) }

#[derive(Clone, Debug)]
pub struct Led { pub name: String, dir: PathBuf, top: u32, ink: Ink, pub whole: String, pub hid: bool, pub keys: bool }

const SAYS: [&str; 52] = ["capslock", "caps-lock", "numlock", "scrolllock", "compose", "kana", "fnlock", "fn-lock", "fn_lock", "lan", "wan", "wlan", "wifi", "wps", "wwan", "bluetooth", "mobile", "rx", "tx", "link", "activity", "disk", "hdd", "sata", "nvme", "mmc", "sd", "usb", "power", "standby", "suspend", "sleep", "battery", "batt", "charging", "charge", "status", "fault", "error", "alarm", "heartbeat", "cpu", "panic", "boot", "programming", "debug", "mute", "micmute", "player", "mail", "flash", "torch"];

/// The last part of its name, without the number when there are several of the same.
fn part(name: &str) -> &str {
    let last = name.rsplit(':').next().unwrap_or(name);
    last.trim_end_matches(|c: char| c.is_ascii_digit()).trim_end_matches(['-', '_'])
}
fn says(name: &str) -> bool { let p = part(name).to_ascii_lowercase(); SAYS.iter().any(|s| p == *s || p.strip_prefix(s).is_some_and(|r| r.starts_with(['-', '_']))) }
/// What lights something for its own sake.
fn shines(name: &str, hid: bool) -> bool {
    let p = part(name).to_ascii_lowercase();
    p.contains("kbd_backlight") || ["logo", "logo_dot", "lightbar", "light_bar", "lightstrip", "glow", "rings"].iter().any(|s| p.ends_with(s)) || hid && p == "backlight"
}

pub fn all() -> Vec<Led> {
    let mut found: Vec<Led> = std::fs::read_dir(sys().join("class/leds")).into_iter().flatten().flatten().filter_map(|e| {
        let name = e.file_name().to_string_lossy().into_owned();
        let dir = e.path();
        let text = |f: &str| read(&dir.join(f).to_string_lossy());
        // Moved by the kernel: it says what something else is doing.
        let moved = text("trigger").split_whitespace().any(|t| t.starts_with('[') && t != "[none]");
        if moved || says(&name) { return None }
        let (whole, hid) = whole_of(&dir.canonicalize().ok()?);
        let index = text("multi_index");
        let names: Vec<&str> = index.split_whitespace().collect();
        let at = |c: &str| names.iter().position(|n| *n == c);
        let ink = match (at("red"), at("green"), at("blue")) { (Some(r), Some(g), Some(b)) => Ink::One([r, g, b], names.len()), _ => Ink::None };
        let top = text("max_brightness").trim().parse().ok().filter(|n| *n > 0)?;
        let keys = part(&name).contains("kbd");
        Some(Led { name, dir, top, ink, whole, hid, keys })
    }).collect();
    found.sort_by(|a, b| a.name.cmp(&b.name));
    // Three lights of one colour each, side by side on a controller, are one.
    let twin = |n: &str, c: &str| n.strip_suffix(":red").map(|p| format!("{p}:{c}"));
    let pairs: Vec<(String, [PathBuf; 2])> = found.iter().filter(|l| l.hid).filter_map(|l| {
        let dir = |c: &str| { let n = twin(&l.name, c)?; found.iter().find(|o| o.name == n && o.whole == l.whole).map(|o| o.dir.clone()) };
        Some((l.name.clone(), [dir("green")?, dir("blue")?]))
    }).collect();
    for (name, two) in pairs { if let Some(l) = found.iter_mut().find(|l| l.name == name) { l.ink = Ink::Three(two) } }
    // The light a controller has to say which one it is, is also the only one it has.
    found.retain(|l| match l.ink { Ink::None => shines(&l.name, l.hid), _ => part(&l.name) != "indicator" || l.hid });
    found
}

/// The ones of the same device, and of the same use in it, are parts of one.
pub fn groups() -> Vec<Vec<Led>> {
    let mut out: Vec<Vec<Led>> = Vec::new();
    for l in all() {
        match out.iter_mut().find(|g| g[0].whole == l.whole && g[0].keys == l.keys && (g[0].ink == Ink::None) == (l.ink == Ink::None)) { Some(g) => g.push(l), None => out.push(vec![l]) }
    }
    // A plain brightness beside a colour is the same light said twice.
    let tinted: Vec<(String, bool)> = out.iter().filter(|g| g[0].ink != Ink::None).map(|g| (g[0].whole.clone(), g[0].keys)).collect();
    out.retain(|g| g[0].ink != Ink::None || !tinted.iter().any(|(w, k)| *w == g[0].whole && *k == g[0].keys));
    out
}

fn open(p: &Path) -> bool {
    std::ffi::CString::new(p.to_string_lossy().as_bytes()).is_ok_and(|c| unsafe { libc::access(c.as_ptr(), libc::W_OK) } == 0)
}
/// What can be done with these: their colour, their levels, or only on and off.
pub fn can(g: &[Led]) -> (&'static str, &'static str) {
    let free = g.iter().all(|l| match &l.ink { Ink::None => false, Ink::One(..) => open(&l.dir.join("multi_intensity")), Ink::Three(two) => [&l.dir, &two[0], &two[1]].iter().all(|d| open(&d.join("brightness"))) });
    if free { ("frames", if g.len() > 1 { "zone" } else { "one" }) }
    else if matches!(g[0].ink, Ink::Three(_)) { ("nothing", "") }
    else if g.iter().all(|l| l.top == 1) { ("switch", "switch") }
    else { ("level", "level") }
}
/// There is a colour in there that this person may not change yet.
pub fn shut(g: &[Led]) -> bool { g[0].ink != Ink::None && can(g).0 != "frames" }

pub struct Lights { all: Vec<Led>, color: bool, base: Vec<u32>, last: Vec<String> }

impl Lights {
    pub fn new(names: &str) -> io::Result<Lights> {
        let g = groups().into_iter().find(|g| g[0].name == names).ok_or(io::ErrorKind::NotFound)?;
        Ok(Lights { color: can(&g).0 == "frames", base: vec![0; g.len()], last: vec![String::new(); g.len()], all: g })
    }
    fn level(l: &Led) -> u32 { read(&l.dir.join("brightness").to_string_lossy()).trim().parse().unwrap_or(0) }
    fn set(l: &Led, v: u32) -> io::Result<()> {
        if std::fs::write(l.dir.join("brightness"), v.to_string()).is_ok() { return Ok(()) }
        if std::env::var_os("SKERRY_SYS").is_some() { return Err(io::ErrorKind::PermissionDenied.into()) }
        // The session may change it without being the administrator.
        let done = capture(Command::new("busctl").args(["call", "org.freedesktop.login1", "/org/freedesktop/login1/session/auto", "org.freedesktop.login1.Session", "SetBrightness", "ssu", "leds", &l.name, &v.to_string()]), Duration::from_secs(3));
        if done.is_some_and(|d| d.0) { Ok(()) } else { Err(io::ErrorKind::PermissionDenied.into()) }
    }
    /// What it has, in the words it takes back.
    fn now(l: &Led) -> (u32, String) {
        let of = |d: &Path, f: &str| read(&d.join(f).to_string_lossy()).split_whitespace().collect::<Vec<_>>().join(" ");
        match &l.ink {
            Ink::Three(two) => { let all = [&l.dir, &two[0], &two[1]].map(|d| of(d, "brightness")); (all.iter().filter_map(|v| v.parse::<u32>().ok()).max().unwrap_or(0), all.join(" ")) }
            Ink::One(..) => (Lights::level(l), of(&l.dir, "multi_intensity")),
            Ink::None => (Lights::level(l), String::new()),
        }
    }
    fn ink(l: &Led, words: &str) -> io::Result<()> {
        match &l.ink {
            Ink::Three(two) => [&l.dir, &two[0], &two[1]].iter().zip(words.split(' ')).try_for_each(|(d, v)| std::fs::write(d.join("brightness"), v)),
            _ => std::fs::write(l.dir.join("multi_intensity"), words),
        }
    }
}

impl Lamp for Lights {
    fn look(&mut self) -> io::Result<Option<Value>> {
        let now: Vec<(u32, String)> = self.all.iter().map(Lights::now).collect();
        self.base = now.iter().map(|n| n.0).collect();
        let dark = now.iter().zip(&self.all).all(|(n, l)| n.0 == 0 || l.ink != Ink::None && n.1.split(' ').all(|v| v == "0"));
        Ok((!dark).then(|| json!({ "lights": self.all.iter().zip(&now).map(|(l, n)| json!([l.name, n.0, n.1])).collect::<Vec<_>>() })))
    }
    fn start(&mut self) -> io::Result<()> { Ok(()) }
    fn paint(&mut self, tones: &Tones, time: f32) -> io::Result<()> {
        let many = self.all.len();
        for (k, l) in self.all.iter().enumerate() {
            let way = if many > 1 { k as f32 / (2 * many) as f32 } else { 0.0 };
            let words = if self.color {
                let c = tones.led(way, time).map(|v| (v as u32 * l.top + 127) / 255);
                match &l.ink {
                    Ink::One(at, n) => { let mut v = vec![0; *n]; for p in 0..3 { v[at[p]] = c[p] } v.iter().map(u32::to_string).collect::<Vec<_>>().join(" ") }
                    _ => c.map(|v| v.to_string()).join(" "),
                }
            } else {
                if tones.still || self.base[k] == 0 { continue }
                let high = self.base[k].max(l.top.min(2));
                ((high as f32 * tones.flow(0.0, time)).round() as u32).max(1).to_string()
            };
            if words == self.last[k] { continue }
            if self.color { Lights::ink(l, &words)? } else { Lights::set(l, words.parse().unwrap_or(1))? }
            self.last[k] = words;
        }
        Ok(())
    }
    fn dark(&mut self) -> io::Result<()> {
        self.all.iter().try_for_each(|l| if matches!(l.ink, Ink::Three(_)) { Lights::ink(l, "0 0 0") } else { Lights::set(l, 0) })
    }
    fn give(&mut self, was: &Value) -> io::Result<()> {
        for v in was["lights"].as_array().into_iter().flatten() {
            let Some(l) = self.all.iter().find(|l| v[0] == l.name.as_str()) else { continue };
            let (level, words) = (v[1].as_u64().unwrap_or(0) as u32, v[2].as_str().unwrap_or(""));
            if l.ink != Ink::None && self.color && !words.is_empty() { Lights::ink(l, words)? }
            if !matches!(l.ink, Ink::Three(_)) && Lights::level(l) != level { Lights::set(l, level)? }
        }
        Ok(())
    }
    // The firmware of a notebook answers slowly; a controller does not.
    fn every(&self) -> Duration { Duration::from_millis(if self.color && self.all[0].hid { 80 } else { 200 }) }
}
