// lights: the lights the computer can reach, whoever made them, and the light of the assistant on them while it works.
// `list` tells what there is and what each one can do; `follow` follows the edge of the assistant until it is told to stop,
// and then every device gets back exactly what it had. What it had is written down before anything is touched, so that
// `return` can still give it back after a crash.
mod pretend;
mod layout;
mod hid;
mod lamps;
mod leds;
mod openrgb;
mod net;
mod rounds;
mod via;

use crate::util::{emit, home, read, save};
use hid::{Node, Raw};
use serde_json::{Value, json};
use std::io;
use std::os::fd::AsRawFd;
use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, AtomicI32, Ordering};
use std::time::{Duration, Instant};

/// Left with something to give back: a keyboard that sleeps cannot hear it.
const PENDING: i32 = 4;

/// One device whose light can be taken and given back.
pub trait Lamp {
    /// What it has now, to be given back later. None when it is dark: then it stays dark.
    fn look(&mut self) -> io::Result<Option<Value>>;
    fn start(&mut self) -> io::Result<()>;
    fn paint(&mut self, tones: &Tones, time: f32) -> io::Result<()>;
    fn dark(&mut self) -> io::Result<()>;
    fn give(&mut self, was: &Value) -> io::Result<()>;
    fn every(&self) -> Duration;
    /// Keeps what was painted on it until something else comes.
    fn holds(&self) -> bool { true }
}

// ---- the light of the edge, as the shader of the assistant draws it

pub struct Tones { three: [[f32; 3]; 3], pub still: bool }

impl Tones {
    fn of(words: &[&str], still: bool) -> Option<Tones> {
        let mut three = [[0.0; 3]; 3];
        for (k, w) in words.iter().enumerate().take(3) {
            let w = w.trim_start_matches('#');
            let n = u32::from_str_radix(w.get(w.len().checked_sub(6)?..)?, 16).ok()?;
            three[k] = [16, 8, 0].map(|s| (n >> s & 255) as f32 / 255.0);
        }
        (words.len() == 3).then_some(Tones { three, still })
    }
    /// How strong it is at a point of the way around, once each half turn.
    fn flow(&self, way: f32, time: f32) -> f32 {
        if self.still { 1.0 } else { 0.62 + 0.38 * (std::f32::consts::TAU * (way - 2.0 * time)).cos() }
    }
    fn mix(&self, way: f32, time: f32) -> [f32; 3] {
        let w = [0.0, 1.0 / 3.0, 2.0 / 3.0].map(|k| (0.5 + 0.5 * (std::f32::consts::TAU * (way + time - k)).cos()).powf(1.5));
        [0, 1, 2].map(|c| (0..3).map(|k| self.three[k][c] * w[k]).sum::<f32>() / (w[0] + w[1] + w[2]))
    }
    /// For a lamp, whose power grows in a straight line: the same number that looks right on a screen looks washed out there.
    fn led(&self, way: f32, time: f32) -> [u8; 3] {
        let k = self.flow(way, time);
        full(self.mix(way, time)).map(|v| (v * k * 255.0).round() as u8)
    }
    fn pure(&self, which: usize) -> [u8; 3] { full(self.three[which]).map(|v| (v * 255.0).round() as u8) }
    /// The same as hue and strength of colour, from 0 to 255 each.
    fn wheel(&self, way: f32, time: f32) -> [u8; 2] {
        let [r, g, b] = full(self.mix(way, time));
        let (high, low) = (r.max(g).max(b), r.min(g).min(b));
        let d = high - low;
        if d <= 0.0 { return [0, 0] }
        let h = if high == r { ((g - b) / d).rem_euclid(6.0) } else if high == g { (b - r) / d + 2.0 } else { (r - g) / d + 4.0 };
        [(h / 6.0 * 256.0) as u8, (d / high * 255.0).round() as u8]
    }
}
/// In straight light, with the strongest of the three at its most.
fn full(c: [f32; 3]) -> [f32; 3] {
    let l = c.map(|v| if v <= 0.04045 { v / 12.92 } else { ((v + 0.055) / 1.055).powf(2.4) });
    let high = l[0].max(l[1]).max(l[2]);
    if high <= 0.0 { [1.0; 3] } else { l.map(|v| v / high) }
}

// ---- where things are kept

/// A rehearsal keeps its state next to its own file, never with the real one.
fn state() -> PathBuf { std::env::var_os("SKERRY_LIGHTS").map_or_else(|| base().join("skerry/lights"), |f| PathBuf::from(f).with_extension("state")) }
fn base() -> PathBuf { std::env::var_os("XDG_STATE_HOME").filter(|s| !s.is_empty()).map_or_else(|| PathBuf::from(home()).join(".local/state"), PathBuf::from) }
/// The pretend devices, when there are any: then nothing real is looked at, let alone touched.
fn pretend() -> Option<PathBuf> {
    std::env::var_os("SKERRY_LIGHTS").map(PathBuf::from).or_else(|| Some(state().join("pretend.json"))).filter(|p| p.is_file())
}
fn put_out() -> PathBuf { state().join("dark") }
fn lit() -> bool { !put_out().exists() }

fn kept(id: &str) -> PathBuf { state().join(format!("{id}.json")) }
fn note(id: &str, was: &Value) -> io::Result<()> {
    std::fs::create_dir_all(state())?;
    save(&kept(id), was.to_string().as_bytes(), ".new")
}

// ---- what there is

#[derive(Clone, Copy, PartialEq, Default)]
enum Maker { Via, Lamps, Remote, Light, Net, Pretend, #[default] Nobody }

/// `does` is how it follows: picture by picture, through an effect of its own, only in strength, only on and off, or not at
/// all. What keeps its colour in a memory that wears out is only switched. `reach` is how finely it can be lit, and `whole` the thing that it is, however it was found.
#[derive(Default)]
struct Device { id: String, name: String, kind: &'static str, does: &'static str, reach: &'static str, why: &'static str, maker: Maker, dev: String, whole: String, vid: u32, more: Value }

impl Device {
    /// Followed without being asked for. Not what is in another room.
    fn usual(&self) -> bool { self.maker != Maker::Net && self.more["usual"] != false }
    fn follows(&self) -> bool { !matches!(self.does, "nothing" | "switch") }
    fn tell(&self) -> Value {
        let mut v = json!({ "id": self.id, "name": self.name, "kind": self.kind, "does": self.does, "reach": self.reach, "why": self.why, "usual": self.usual() });
        if self.why == "access" { v["vendor"] = json!(format!("{:04x}", self.vid)) }
        for (k, x) in self.more.as_object().into_iter().flatten() { v[k] = x.clone() }
        v
    }
    /// When the same thing is found twice, whoever can do more with it keeps it.
    fn rank(&self) -> u8 { match self.does { "frames" => 4, "effect" => 3, "level" => 2, "switch" => 1, _ => 0 } }
    fn open(&self) -> io::Result<Box<dyn Lamp>> {
        Ok(match self.maker {
            Maker::Via => Box::new(via::Via::new(Box::new(Raw::open(&self.dev)?))?),
            Maker::Lamps => { let n = hid::nodes().into_iter().find(|n| n.dev == self.dev).ok_or(io::ErrorKind::NotFound)?; Box::new(lamps::Lamps::new(Box::new(Raw::open(&self.dev)?), &n.shape)?) }
            Maker::Remote => { let mut s = server()?; let e = remotes(&mut s)?.into_iter().find(|(id, _)| *id == self.id).ok_or(io::ErrorKind::NotFound)?.1; Box::new(openrgb::Remote::new(s, e)) }
            Maker::Light => Box::new(leds::Lights::new(&self.dev)?),
            Maker::Net => Box::new(net::Strip::new(&net::known().into_iter().find(|d| d["id"] == self.id.as_str()).ok_or(io::ErrorKind::NotFound)?)?),
            Maker::Pretend => Box::new(pretend::Pretend::new(pretend().ok_or(io::ErrorKind::NotFound)?, &self.id)),
            Maker::Nobody => return Err(io::ErrorKind::Unsupported.into()),
        })
    }
}

fn server() -> io::Result<openrgb::Server> { openrgb::Server::at(openrgb::door()?) }
/// Each with a name of its own that lasts: the place in the list moves when something is plugged in.
fn remotes(s: &mut openrgb::Server) -> io::Result<Vec<(String, openrgb::Entry)>> {
    let mut all: Vec<(String, openrgb::Entry)> = Vec::new();
    for e in s.all()? {
        let one = format!("openrgb-{}", plain(&e.name));
        let same = all.iter().filter(|(id, _)| *id == one || id.strip_prefix(&one).is_some_and(|r| r.starts_with("--"))).count();
        all.push((if same == 0 { one } else { format!("{one}--{}", same + 1) }, e));
    }
    Ok(all)
}
/// Makers whose devices often have lights that nobody but OpenRGB knows how to reach.
const LIT: [u32; 20] = [0x1B1C, 0x1532, 0x046D, 0x1038, 0x0951, 0x03F0, 0x1E71, 0x0B05, 0x1462, 0x0CF2, 0x1044, 0x048D, 0x264A, 0x2516, 0x1E7D, 0x2433, 0x26CE, 0x1770, 0x3842, 0x0416];

/// Only letters, numbers and dashes: it also names a file.
fn plain(s: &str) -> String { s.chars().map(|c| if c.is_ascii_alphanumeric() { c.to_ascii_lowercase() } else { '-' }).collect() }

const KINDS: [&str; 20] = ["keyboard", "mouse", "mat", "headset", "stand", "pad", "tablet", "board", "memory", "graphics", "cooler", "strip", "light", "speaker", "storage", "case", "microphone", "monitor", "net", "other"];

fn devices() -> Vec<Device> {
    if let Some(p) = pretend() {
        let all: Value = serde_json::from_str(&read(&p.to_string_lossy())).unwrap_or_default();
        let of = |v: &Value, k: &str, from: &[&'static str]| from.iter().find(|w| v[k] == **w).copied().unwrap_or("");
        return all["devices"].as_array().into_iter().flatten().map(|d| {
            let does = of(d, "does", &["frames", "effect", "level", "switch", "nothing"]);
            let reach = of(d, "reach", &["key", "zone", "one", "level", "switch"]);
            Device {
                id: plain(d["id"].as_str().unwrap_or("x")), name: d["name"].as_str().unwrap_or("").into(), kind: of(d, "kind", &KINDS), does,
                reach: if reach.is_empty() { match does { "frames" => "zone", "effect" => "one", "level" => "level", "switch" => "switch", _ => "" } } else { reach },
                why: of(d, "why", &["mute", "access", "server"]), maker: if d["does"] == "nothing" { Maker::Nobody } else { Maker::Pretend }, vid: 0x1234, more: d["more"].clone(), ..Default::default()
            }
        }).collect();
    }
    let mut all: Vec<Device> = Vec::new();
    let nodes = hid::nodes();
    let served = server().and_then(|mut s| remotes(&mut s)).ok();
    for group in nodes.chunk_by(|a, b| a.whole == b.whole) {
        let parts: Vec<&Node> = group.iter().collect();
        let first = parts[0];
        let keyboard = hid::is_keyboard(&parts);
        let id = |maker: &str| {
            let one = format!("{maker}-{:04x}-{:04x}", first.vid, first.pid);
            let same = all.iter().filter(|d| d.id.starts_with(&one)).count();
            if same == 0 { one } else { format!("{one}-{}", same + 1) }
        };
        let mut found = Device { id: id("hid"), name: first.name.clone(), kind: hid::kind(&parts), does: "nothing", why: "mute", dev: first.dev.clone(), whole: first.whole.clone(), vid: first.vid, ..Default::default() };
        if let Some(n) = parts.iter().find(|n| n.shape.has(hid::LAMPS)) {
            (found.id, found.dev, found.maker) = (id("lamps"), n.dev.clone(), Maker::Lamps);
            if !n.open { found.why = "access" } else if let Ok((count, kind)) = Raw::open(&n.dev).and_then(|r| lamps::about(Box::new(r), &n.shape)) {
                (found.does, found.why) = ("frames", "");
                if !kind.is_empty() { found.kind = kind }
                found.reach = if count < 2 { "one" } else if found.kind == "keyboard" && count > 40 { "key" } else { "zone" };
            }
        } else if let Some(n) = parts.iter().find(|n| n.shape.has(hid::VIA)) {
            (found.id, found.dev, found.maker, found.kind) = (id("via"), n.dev.clone(), Maker::Via, "keyboard");
            if !n.open { found.why = "access" } else if let Ok(mut v) = Raw::open(&n.dev).and_then(|r| via::Via::new(Box::new(r))) {
                if v.group.is_some() { (found.does, found.reach, found.why) = if v.group == Some(1) { ("level", "level", "") } else { ("frames", "one", "") } }
                found.more = json!({ "light": v.group.is_some(), "color": v.group.is_some_and(|g| g != 1), "layers": if definition(first.vid, first.pid).is_some() || v.tells() { v.layers() } else { 0 } });
            }
        } else if served.is_none() && LIT.contains(&first.vid) {
            found.why = "server";
        } else if !keyboard {
            continue;
        }
        all.push(found);
    }
    for g in leds::groups() {
        let first = &g[0];
        let parts: Vec<&Node> = nodes.iter().filter(|n| n.whole == first.whole).collect();
        let (does, reach) = leds::can(&g);
        // The name of one that is part of the computer is its place in it, and that is all it is called.
        let named = parts.first().map(|n| n.name.clone()).unwrap_or_default();
        let kind = if first.keys { "keyboard" } else if first.hid { hid::kind(&parts) } else { "light" };
        let mut more = json!({ "own": named.is_empty() });
        // With its permission, the colour too.
        if leds::shut(&g) && let Some(l) = glob(&first.name) { more["led"] = json!(l) }
        add(&mut all, Device { id: format!("light-{}", plain(&glob(&first.name).unwrap_or_else(|| first.name.clone()))), name: named, kind, does, reach, why: if does == "nothing" { "access" } else { "" }, maker: Maker::Light, dev: first.name.clone(), whole: first.whole.clone(), more, ..Default::default() });
    }
    // The keyboard of a notebook is not on the list of the others, and without a light of its own it is still one.
    if !all.iter().any(|d| d.kind == "keyboard" && d.more["own"] == true) && matches!(read(&hid::sys().join("class/dmi/id/chassis_type").to_string_lossy()).trim(), "8" | "9" | "10" | "14" | "31" | "32") {
        all.push(Device { id: "own".into(), kind: "keyboard", does: "nothing", why: "mute", more: json!({ "own": true }), ..Default::default() });
    }
    for (id, e) in served.into_iter().flatten().filter(|(_, e)| !e.kind().is_empty()) {
        let path = e.place.trim_start_matches("HID: ").to_string();
        let mut whole = nodes.iter().find(|n| n.dev == path).map(|n| n.whole.clone()).unwrap_or_default();
        // The keyboard of this very notebook, reached by a way that is not HID.
        if whole.is_empty() && e.kind() == "keyboard" && let Some(own) = all.iter().find(|d| d.kind == "keyboard" && d.more["own"] == true) { whole = if own.whole.is_empty() { own.id.clone() } else { own.whole.clone() } }
        let wears = e.wears() && e.can().0 != "nothing";
        let (does, reach) = if wears { ("switch", "switch") } else { e.can() };
        add(&mut all, Device { id, name: e.name.clone(), kind: e.kind(), does, reach, why: if does == "nothing" { "mute" } else { "" }, maker: Maker::Remote, dev: e.place.clone(), whole, more: if wears { json!({ "wears": true }) } else { json!({}) }, ..Default::default() });
    }
    for d in net::known().iter().filter(|d| d["there"] == true) {
        let text = |k: &str| d[k].as_str().unwrap_or("").to_string();
        let ip = text("at").rsplit_once(':').map(|(a, _)| a.to_string()).unwrap_or_default();
        // The one that OpenRGB was told about is its own.
        if all.iter().any(|o| o.maker == Maker::Remote && o.dev.split(|c: char| !c.is_ascii_digit() && c != '.').any(|w| w == ip)) { continue }
        all.push(Device { id: text("id"), name: text("name"), kind: "net", does: "frames", reach: if d["count"] == 1 { "one" } else { "zone" }, maker: Maker::Net, ..Default::default() });
    }
    all
}

/// One thing, one owner, however many ways lead to it.
fn add(all: &mut Vec<Device>, d: Device) {
    match all.iter_mut().find(|o| !d.whole.is_empty() && (o.whole == d.whole || o.id == d.whole)) {
        // What only OpenRGB has to say about one that is there without a light is not news.
        Some(o) if o.rank() >= d.rank() => {}
        Some(o) => *o = Device { more: if d.more["own"].is_null() && o.more["own"] == true { json!({ "own": true }) } else { d.more.clone() }, ..d },
        None => all.push(d),
    }
}

/// The name of a light in the rules of udev, where the number of the input changes. None when there is anything odd in it:
/// it is going to be part of a command that the person runs as the administrator.
fn glob(name: &str) -> Option<String> {
    if !name.chars().all(|c| c.is_ascii_alphanumeric() || "_:.-".contains(c)) { return None }
    let rest = name.strip_prefix("input").map(|r| r.trim_start_matches(|c: char| c.is_ascii_digit()));
    Some(rest.filter(|r| r.starts_with(':')).map_or_else(|| name.to_string(), |r| format!("input*{r}")))
}

fn told() -> Value {
    json!({ "on": lit(), "switch": "own", "server": server().is_ok(), "devices": devices().iter().map(Device::tell).collect::<Vec<_>>() })
}


/// What the maker says about a keyboard: the file that its configurator uses, put by the person in our folder.
fn definition(vid: u32, pid: u32) -> Option<Value> {
    let hex = |v: &Value| v.as_str().and_then(|s| u32::from_str_radix(s.trim_start_matches("0x").trim_start_matches("0X"), 16).ok());
    std::fs::read_dir(format!("{}/.config/omarchy/skerry/keyboards", home())).ok()?.flatten().filter_map(|e| serde_json::from_str::<Value>(&read(&e.path().to_string_lossy())).ok()).find(|d| hex(&d["vendorId"]) == Some(vid) && hex(&d["productId"]) == Some(pid))
}

// ---- following

static STOP: AtomicBool = AtomicBool::new(false);
static CHILD: AtomicI32 = AtomicI32::new(0);

extern "C" fn stop(_: i32) {
    STOP.store(true, Ordering::Relaxed);
    let c = CHILD.load(Ordering::Relaxed);
    if c > 0 { unsafe { libc::kill(c, libc::SIGTERM); } }
}
const ENDS: [i32; 3] = [libc::SIGTERM, libc::SIGINT, libc::SIGHUP];
fn listen() {
    unsafe {
        let mut a: libc::sigaction = std::mem::zeroed();
        a.sa_sigaction = stop as *const () as libc::sighandler_t;
        for s in ENDS { libc::sigaction(s, &a, std::ptr::null_mut()); }
        // Whoever asked for this is gone: the lights go back.
        libc::prctl(libc::PR_SET_PDEATHSIG, libc::SIGTERM);
    }
}

/// One at a time: whoever comes next waits for the lights to be given back.
fn turn(wait: Duration) -> Option<std::fs::File> {
    std::fs::create_dir_all(state()).ok()?;
    let f = std::fs::OpenOptions::new().create(true).truncate(false).write(true).open(state().join("turn")).ok()?;
    let end = Instant::now() + wait;
    while unsafe { libc::flock(f.as_raw_fd(), libc::LOCK_EX | libc::LOCK_NB) } != 0 {
        if Instant::now() >= end || STOP.load(Ordering::Relaxed) { return None }
        std::thread::sleep(Duration::from_millis(100));
    }
    Some(f)
}

/// Gives back whatever an earlier one left. False when something is still to be given.
fn give_back() -> bool {
    let left: Vec<String> = std::fs::read_dir(state()).into_iter().flatten().flatten().filter_map(|e| e.file_name().to_string_lossy().strip_suffix(".json").map(String::from)).filter(|n| n != "pretend").collect();
    if left.is_empty() { return true }
    let mut all = true;
    for d in devices().iter().filter(|d| left.contains(&d.id)) {
        let was: Value = serde_json::from_str(&read(&kept(&d.id).to_string_lossy())).unwrap_or_default();
        match d.open().and_then(|mut l| { if d.maker != Maker::Pretend { l.look()?; } l.give(&was) }) {
            Ok(()) => { let _ = std::fs::remove_file(kept(&d.id)); }
            Err(e) => { eprintln!("lights: {}: {e}", d.id); all = false }
        }
    }
    all
}

/// Tells when the person's own button changes, without asking over and over.
struct Watch(i32);
impl Watch {
    fn new() -> Watch {
        let fd = unsafe { libc::inotify_init1(libc::IN_NONBLOCK | libc::IN_CLOEXEC) };
        let own = pretend().and_then(|p| p.parent().map(PathBuf::from)).unwrap_or_else(state);
        let _ = std::fs::create_dir_all(state());
        for dir in [state(), own] {
            if let Ok(c) = std::ffi::CString::new(dir.to_string_lossy().as_bytes()) { unsafe { libc::inotify_add_watch(fd, c.as_ptr(), libc::IN_MOVED_TO | libc::IN_CLOSE_WRITE) }; }
        }
        Watch(fd)
    }
    /// Sleeps until the time is over, the button changes or somebody asks to stop. The signals only come in here.
    fn rest(&self, time: Option<Duration>) {
        let mut p = libc::pollfd { fd: self.0, events: libc::POLLIN, revents: 0 };
        let t = time.map(|t| libc::timespec { tv_sec: t.as_secs() as _, tv_nsec: t.subsec_nanos() as _ });
        unsafe {
            let mut none: libc::sigset_t = std::mem::zeroed();
            libc::sigemptyset(&mut none);
            if libc::ppoll(&mut p, 1, t.as_ref().map_or(std::ptr::null(), |t| t), &none) > 0 {
                self.clear();
            }
        }
    }
    fn clear(&self) {
        let mut b = [0u8; 4096];
        while unsafe { libc::read(self.0, b.as_mut_ptr().cast(), b.len()) } > 0 {}
    }
}

fn follow(tones: &Tones, out: &[String], also: &[String]) -> i32 {
    unsafe {
        let mut s: libc::sigset_t = std::mem::zeroed();
        libc::sigemptyset(&mut s);
        for e in ENDS { libc::sigaddset(&mut s, e); }
        libc::sigprocmask(libc::SIG_BLOCK, &s, std::ptr::null_mut());
    }
    let Some(_mine) = turn(Duration::from_secs(12)) else { return 1 };
    if !lit() { return 0 }
    let _ = std::fs::create_dir_all(state());
    // What an earlier one left goes back first: this one may be over before it gets to all of them.
    if std::fs::read_dir(state()).into_iter().flatten().flatten().any(|e| e.file_name().to_string_lossy().ends_with(".json") && e.file_name() != "pretend.json") { give_back(); }
    let wanted = |d: &&Device| !out.contains(&d.id) && (d.usual() || also.contains(&d.id));
    let all = devices();
    let mut lamps: Vec<(String, Box<dyn Lamp>, Duration)> = Vec::new();
    for d in all.iter().filter(wanted).filter(|d| d.follows() && d.maker != Maker::Nobody) {
        let begun = d.open().and_then(|mut l| {
            let Some(was) = l.look()? else { return Ok(None) };
            note(&d.id, &was)?;
            if let Err(e) = l.start() {
                if l.give(&was).is_ok() { let _ = std::fs::remove_file(kept(&d.id)); }
                return Err(e);
            }
            Ok(Some(l))
        });
        match begun {
            Ok(Some(l)) => lamps.push((d.id.clone(), l, Duration::ZERO)),
            Ok(None) => {}
            Err(e) => eprintln!("lights: {}: {e}", d.id),
        }
    }
    let on: Vec<String> = lamps.iter().map(|l| l.0.clone()).collect();
    emit(&json!({ "following": on }));
    let began = Instant::now();
    let watch = Watch::new();
    if !on.is_empty() {
        // The light starts where the edge rests.
        while !STOP.load(Ordering::Relaxed) && lit() {
            let now = began.elapsed();
            lamps.retain_mut(|(id, l, due)| {
                if now < *due { return true }
                // One that forgets is told again even when nothing moves.
                *due = now.saturating_add(if !tones.still { l.every() } else if l.holds() { Duration::MAX } else { Duration::from_secs(1) });
                let done = l.paint(tones, 0.12 + now.as_secs_f32() / 5.2);
                if let Err(e) = &done { eprintln!("lights: {id}: {e}") }
                done.is_ok()
            });
            let next = lamps.iter().map(|l| l.2).min().filter(|n| *n < Duration::MAX);
            watch.rest(next.map(|n| n.saturating_sub(began.elapsed()).max(Duration::from_millis(5))));
        }
    }
    for (id, l, _) in &mut lamps {
        let was: Value = serde_json::from_str(&read(&kept(id).to_string_lossy())).unwrap_or_default();
        match l.give(&was) {
            Ok(()) => { let _ = std::fs::remove_file(kept(id)); }
            Err(e) => eprintln!("lights: {id}: {e}"),
        }
    }
    if on.iter().any(|id| kept(id).exists()) { PENDING } else { 0 }
}

/// The one that works has another looking after it: if it dies halfway, what it took is given back at once.
fn guarded(tones: &Tones, out: &[String], also: &[String]) -> i32 {
    listen();
    let me = unsafe { libc::getpid() };
    let pid = unsafe { libc::fork() };
    if pid == 0 {
        CHILD.store(0, Ordering::Relaxed);
        listen();
        if unsafe { libc::getppid() } != me { return 1 }
        return follow(tones, out, also);
    }
    if pid < 0 { return follow(tones, out, also) }
    CHILD.store(pid, Ordering::Relaxed);
    if STOP.load(Ordering::Relaxed) { unsafe { libc::kill(pid, libc::SIGTERM); } }
    let mut how = 0;
    while unsafe { libc::waitpid(pid, &mut how, 0) } < 0 && io::Error::last_os_error().kind() == io::ErrorKind::Interrupted {}
    CHILD.store(0, Ordering::Relaxed);
    if libc::WIFEXITED(how) { return libc::WEXITSTATUS(how) }
    STOP.store(false, Ordering::Relaxed);
    if turn(Duration::from_secs(12)).is_some_and(|_t| give_back()) { 0 } else { PENDING }
}

// ---- the switch for all of them

fn switch(on: bool) -> i32 {
    if on == lit() { return 0 }
    let _ = std::fs::create_dir_all(state());
    // Whoever follows sees this, gives the lights back and leaves.
    if on { let _ = std::fs::remove_file(put_out()); } else if std::fs::write(put_out(), "").is_err() { return 1 }
    let Some(_mine) = turn(Duration::from_secs(14)) else { return 1 };
    if on { return if give_back() { 0 } else { PENDING } }
    // What hangs on the wall of the house is not put out from here.
    for d in devices().iter().filter(|d| d.does != "nothing" && d.maker != Maker::Net) {
        let done = d.open().and_then(|mut l| {
            let Some(was) = l.look()? else { return Ok(()) };
            note(&d.id, &was)?;
            // The ones that need it are taken first; for the others the effect they have simply goes out.
            if matches!(d.maker, Maker::Lamps | Maker::Remote) { l.start()? }
            l.dark()
        });
        if let Err(e) = done { eprintln!("lights: {}: {e}", d.id) }
    }
    0
}

// ---- the controls of a keyboard with open firmware

fn board(id: &str) -> io::Result<(via::Via, u32, u32)> {
    let d = devices().into_iter().find(|d| d.id == id && d.maker == Maker::Via).ok_or(io::ErrorKind::NotFound)?;
    let n = hid::nodes().into_iter().find(|n| n.dev == d.dev).ok_or(io::ErrorKind::NotFound)?;
    Ok((via::Via::new(Box::new(Raw::open(&d.dev)?))?, n.vid, n.pid))
}
fn control(words: &[&str]) -> io::Result<Value> {
    let bad = || io::Error::from(io::ErrorKind::InvalidInput);
    let n = |s: &str| s.parse::<u8>().map_err(|_| bad());
    if let Some(f) = pretend() { return pretend::Pretend::new(f, words.get(1).ok_or_else(bad)?).control(words).ok_or_else(bad) }
    match words {
        ["light", id] => board(id)?.0.now(),
        ["light", id, how] => { board(id)?.0.choose(&serde_json::from_str(how)?)?; Ok(json!({ "ok": true })) }
        ["keys", id, layer] => {
            let (mut v, vid, pid) = board(id)?;
            let mut keys = via::drawing(&definition(vid, pid).or_else(|| v.definition()).ok_or(io::ErrorKind::NotFound)?);
            for k in keys.iter_mut().filter(|k| k["row"].is_u64()) {
                let at = |w: &str| k[w].as_u64().unwrap_or(0) as u8;
                let (row, column) = (at("row"), at("column"));
                k["does"] = v.key(n(layer)?, row, column)?;
                k["base"] = if *layer == "0" { k["does"].clone() } else { v.key(0, row, column)? };
            }
            Ok(json!({ "keys": keys }))
        }
        ["key", id, layer, row, column, does] => { board(id)?.0.set_key(n(layer)?, n(row)?, n(column)?, &serde_json::from_str(does)?)?; Ok(json!({ "ok": true })) }
        _ => Err(bad()),
    }
}

/// The drawing of a keyboard, from whoever knows best: itself, its maker, what is known of it, the person, and last a guess.
fn drawing(id: &str, size: Option<layout::Size>, kind: Option<layout::Kind>) -> io::Result<Value> {
    let d = devices().into_iter().find(|d| d.id == id && d.kind == "keyboard").ok_or(io::ErrorKind::NotFound)?;
    let used = layout::layout(&d.name);
    let codes = |keys: &[Value]| keys.iter().filter_map(|k| k["code"].as_i64()).map(|c| c as i32).collect::<std::collections::HashSet<_>>();
    let exact = |keys: Vec<Value>, from: &str| { let (size, kind) = layout::closest(&codes(&keys)); layout::tell(keys, Some(size), kind, from, &used) };
    match d.maker {
        Maker::Via if d.why != "access" => if let Ok(mut v) = Raw::open(&d.dev).and_then(|r| via::Via::new(Box::new(r))) {
            let all = hid::nodes();
            let n = all.iter().find(|n| n.dev == d.dev).ok_or(io::ErrorKind::NotFound)?;
            if let Some((def, from)) = definition(n.vid, n.pid).map(|f| (f, "file")).or_else(|| v.definition().map(|f| (f, "keyboard"))) {
                let mut keys = via::drawing(&def);
                for k in &mut keys {
                    let at = |w: &str| k[w].as_u64().map(|n| n as u8);
                    let does = match (at("row"), at("column")) { (Some(r), Some(c)) => v.key(0, r, c).unwrap_or_default(), _ => Value::Null };
                    k["code"] = json!(if does[0] == "key" && does[1].as_array().is_some_and(|a| a.len() == 1) { does[1][0].as_i64().unwrap_or(0) } else { 0 });
                    if does[0] == "fn" { k["fn"] = json!(true) }
                }
                if !keys.is_empty() { return Ok(exact(keys, from)) }
            }
        },
        Maker::Lamps if d.why != "access" => {
            let all = hid::nodes();
            let n = all.iter().find(|n| n.dev == d.dev).ok_or(io::ErrorKind::NotFound)?;
            if let Ok(l) = Raw::open(&d.dev).and_then(|r| lamps::Lamps::new(Box::new(r), &n.shape)) {
                let keys = layout::from_lamps(&l.spots());
                if keys.len() > 40 { return Ok(exact(layout::plain_keys(&keys), "keyboard")) }
            }
        }
        Maker::Remote => if let Ok(e) = server().and_then(|mut s| remotes(&mut s)) {
            let keys = e.iter().find(|e| e.0 == d.id).map(|e| openrgb::keys(&e.1.lamps)).unwrap_or_default();
            if !keys.is_empty() { let (size, kind) = layout::closest(&keys); return Ok(layout::tell(layout::plain_keys(&layout::usual(size, kind)), Some(size), kind, "keyboard", &used)) }
        },
        Maker::Pretend => if let Some(k) = pretend().and_then(|f| pretend::Pretend::new(f, id).control(&["keys", id, "0"])) {
            let mut keys = k["keys"].as_array().cloned().unwrap_or_default();
            for k in &mut keys { k["code"] = if k["base"][0] == "key" { k["base"][1][0].clone() } else { json!(0) }; if k["base"][0] == "fn" { k["fn"] = json!(true) } }
            return Ok(exact(keys, "keyboard"));
        },
        _ => {}
    }
    let all = hid::nodes();
    let whole = all.iter().find(|n| n.dev == d.dev).map(|n| n.whole.clone());
    let parts: Vec<&Node> = all.iter().filter(|n| Some(&n.whole) == whole.as_ref()).collect();
    let likely = layout::guess(&d.name, &parts, d.more["own"] == true);
    let (a, b) = (size.unwrap_or(likely.0), kind.unwrap_or(likely.1));
    Ok(layout::tell(layout::plain_keys(&layout::usual(a, b)), Some(a), b, if size.is_some() { "person" } else { "guess" }, &used))
}

pub fn run(args: &[String]) -> i32 {
    let words: Vec<&str> = args.iter().map(String::as_str).collect();
    let list = |name: &str| words.iter().position(|w| *w == name).and_then(|k| words.get(k + 1)).map(|v| v.split(',').filter(|s| !s.is_empty()).map(String::from).collect::<Vec<_>>()).unwrap_or_default();
    match words.as_slice() {
        ["list"] => { emit(&told()); 0 }
        ["watch", rest @ ..] => rounds::run(rest.contains(&"--net")),
        ["follow", a, b, c, ..] => match Tones::of(&[a, b, c], words.contains(&"--still")) {
            Some(t) => guarded(&t, &list("--without"), &list("--with")),
            None => 2,
        },
        ["return"] => {
            // The lights that were put out on purpose are not something left behind.
            if put_out().exists() { return 0 }
            let Some(_mine) = turn(Duration::ZERO) else { return 0 };
            if give_back() { 0 } else { PENDING }
        }
        ["on"] => switch(true),
        ["off"] => switch(false),
        ["drawing", id, rest @ ..] => match drawing(id, rest.first().and_then(|s| layout::size(s)), rest.get(1).and_then(|s| layout::kind(s))) {
            Ok(v) => { emit(&v); 0 }
            Err(e) => { emit(&json!({ "error": e.to_string() })); 1 }
        },
        ["light" | "keys" | "key", ..] => match control(&words) {
            Ok(v) => { emit(&v); 0 }
            Err(e) => { emit(&json!({ "error": e.to_string() })); 1 }
        },
        _ => {
            eprintln!("usage: lights list | watch [--net] | follow <color> <color> <color> [--still] [--without a,b] [--with a,b] | return | on | off | drawing <id> [size] [kind] | light <id> [json] | keys <id> <layer> | key <id> <layer> <row> <column> <json>");
            2
        }
    }
}

#[cfg(test)]
mod tests {
    use super::hid::{Shape, Way, Wire, get};
    use super::*;
    use std::cell::RefCell;
    use std::rc::Rc;

    fn tones() -> Tones { Tones::of(&["#7aa7ff", "#a07aff", "#7affe4"], false).unwrap() }

    /// A keyboard with open firmware: what is in use, and what it would come back with after the power goes.
    #[derive(Clone, Default)]
    struct Board { now: Rc<RefCell<[u8; 5]>>, saved: Rc<RefCell<[u8; 5]>>, keys: Rc<RefCell<Vec<u16>>>, old: bool }
    impl Wire for Board {
        fn set(&mut self, _: &[u8]) -> io::Result<()> { unreachable!() }
        fn get(&mut self, _: &mut [u8]) -> io::Result<()> { unreachable!() }
        fn talk(&mut self, out: &[u8], back: &mut [u8], mine: &dyn Fn(&[u8]) -> bool) -> io::Result<()> {
            assert!(out.len() == 33 && out[0] == 0);
            back.copy_from_slice(&out[1..]);
            let c = &out[1..];
            // The place of a value, and where its bytes come.
            let (at, v) = if self.old { (c[1].checked_sub(0x80), 2) } else { ((c[1] == 3).then(|| c[2].wrapping_sub(1)), 3) };
            match c[0] {
                1 => (back[1], back[2]) = if self.old { (0, 10) } else { (0, 12) },
                7 | 8 => match at.filter(|k| *k < 4) {
                    None => back[0] = 0xFF,
                    Some(k) => {
                        let mut now = self.now.borrow_mut();
                        for n in 0..if k == 3 { 2 } else { 1 } {
                            if c[0] == 7 { now[k as usize + n] = c[v + n] } else { back[v + n] = now[k as usize + n] }
                        }
                    }
                },
                9 => *self.saved.borrow_mut() = *self.now.borrow(),
                0x04 => back[4..6].copy_from_slice(&self.keys.borrow()[c[3] as usize].to_be_bytes()),
                0x05 => self.keys.borrow_mut()[c[3] as usize] = u16::from_be_bytes([c[4], c[5]]),
                0x11 => back[1] = 4,
                _ => back[0] = 0xFF,
            }
            assert!(mine(back));
            Ok(())
        }
    }

    #[test]
    fn open_firmware_gets_its_light_back_and_saves_nothing() {
        for old in [false, true] {
            let b = Board { old, ..Default::default() };
            let mine = [180, 7, 90, 33, 210];
            (*b.now.borrow_mut(), *b.saved.borrow_mut()) = (mine, mine);
            let mut v = via::Via::new(Box::new(b.clone())).unwrap();
            assert_eq!(v.group, Some(if old { 2 } else { 3 }));
            let was = v.look().unwrap().unwrap();
            v.start().unwrap();
            for t in 0..20 { v.paint(&tones(), t as f32 / 20.0).unwrap(); }
            assert!(b.now.borrow()[1] == 1 && *b.now.borrow() != mine);
            v.give(&was).unwrap();
            assert_eq!((*b.now.borrow(), *b.saved.borrow()), (mine, mine));
            // Another effect chosen halfway is not undone.
            v.start().unwrap();
            b.now.borrow_mut()[1] = 9;
            v.give(&was).unwrap();
            assert_eq!(b.now.borrow()[1], 9);
            b.now.borrow_mut()[0] = 0;
            assert!(v.look().unwrap().is_none());
        }
    }

    #[test]
    fn keys_say_the_same_both_ways() {
        for (version, k, says) in [(12, 0x04, json!(["key", [4]])), (12, 0x0306, json!(["key", [224, 225, 6]])), (12, 0x1204, json!(["key", [229, 4]])), (12, 0x5221, json!(["fn", 1])), (11, 0x5102, json!(["fn", 2])), (12, 0xAE, json!(["media", 205])), (12, 0, json!(["off"])), (12, 1, json!(["clear"])), (12, 0x7703, json!(["macro", 3, 0])), (12, 0x7E40, json!(["other", "0x7E40"]))] {
            assert_eq!(via::told(version, k), says);
            assert_eq!(via::code(version, &says), Some(k));
        }
        assert_eq!(via::code(12, &json!(["key", [224, 229, 4]])), None);
        let b = Board { keys: Rc::new(RefCell::new(vec![4, 5])), ..Default::default() };
        let mut v = via::Via::new(Box::new(b.clone())).unwrap();
        v.set_key(0, 0, 1, &json!(["key", [225, 7]])).unwrap();
        assert_eq!((b.keys.borrow()[1], v.key(0, 0, 1).unwrap(), v.layers()), (0x0207, json!(["key", [225, 7]]), 4));
    }

    #[test]
    fn a_drawing_comes_from_the_definition() {
        let d = json!({ "layouts": { "keymap": [["0,0", { "x": 0.5 }, "0,1", "0,2\n\n\n\n\n\n\n\n\ne0"], [{ "y": 0.25, "w": 1.5 }, "1,0", { "w": 2 }, "1,1\n\n\n0,0", { "w": 2 }, "1,2\n\n\n0,1"]] } });
        let k = via::drawing(&d);
        assert_eq!((k.len(), &k[2]["knob"], &k[2]["column"]), (5, &json!(true), &json!(2)));
        assert_eq!((&k[1]["x"], &k[3]["y"], &k[3]["w"], &k[4]["x"]), (&json!(1.5), &json!(1.25), &json!(1.5), &json!(1.5)));
    }

    /// The report descriptor of a small array of lamps, with the six reports of the standard.
    fn description() -> Vec<u8> {
        let mut d = vec![0x05, 0x59, 0x09, 0x01, 0xA1, 0x01];
        let mut group = |usage: u8, report: u8, parts: &[(&[u8], u8, u8)]| {
            d.extend([0x85, report, 0x09, usage, 0xA1, 0x02]);
            for (usages, bits, count) in parts {
                for u in *usages { d.extend([0x09, *u]) }
                d.extend([0x15, 0x00, 0x75, *bits, 0x95, *count, 0xB1, 0x02]);
            }
            d.push(0xC0);
        };
        group(0x02, 1, &[(&[3], 16, 1), (&[4, 5, 6, 7, 8], 32, 5)]);
        group(0x20, 2, &[(&[0x21], 16, 1)]);
        group(0x22, 3, &[(&[0x21], 16, 1), (&[0x23, 0x24, 0x25, 0x27, 0x26], 32, 5), (&[0x28, 0x29, 0x2A, 0x2B, 0x2C, 0x2D], 8, 6)]);
        let four = [0x51, 0x52, 0x53, 0x54].repeat(8);
        group(0x50, 4, &[(&[3, 0x55], 8, 2), (&[0x21], 16, 8), (&four, 8, 32)]);
        group(0x60, 5, &[(&[0x55], 8, 1), (&[0x61, 0x62], 16, 2), (&[0x51, 0x52, 0x53, 0x54], 8, 4)]);
        group(0x70, 6, &[(&[0x71], 8, 1)]);
        d.push(0xC0);
        d
    }
    #[derive(Clone, Default)]
    struct Array { alone: Rc<RefCell<bool>>, asked: Rc<RefCell<u16>>, colors: Rc<RefCell<Vec<[u8; 4]>>>, frames: Rc<RefCell<u32>> }
    impl Wire for Array {
        fn talk(&mut self, _: &[u8], _: &mut [u8], _: &dyn Fn(&[u8]) -> bool) -> io::Result<()> { unreachable!() }
        fn set(&mut self, r: &[u8]) -> io::Result<()> {
            match r[0] {
                2 => *self.asked.borrow_mut() = u16::from_le_bytes([r[1], r[2]]),
                4 => {
                    assert_eq!(r.len(), 51);
                    for k in 0..r[1] as usize {
                        let id = u16::from_le_bytes([r[3 + 2 * k], r[4 + 2 * k]]) as usize;
                        self.colors.borrow_mut()[id].copy_from_slice(&r[19 + 4 * k..23 + 4 * k]);
                    }
                    if r[2] & 1 == 1 { *self.frames.borrow_mut() += 1 }
                }
                6 => *self.alone.borrow_mut() = r[1] == 1,
                _ => panic!("{r:?}"),
            }
            Ok(())
        }
        fn get(&mut self, r: &mut [u8]) -> io::Result<()> {
            let long = |r: &mut [u8], at: usize, v: u32| r[at..at + 4].copy_from_slice(&v.to_le_bytes());
            match r[0] {
                1 => { r[1] = 20; long(r, 3, 400_000); long(r, 7, 100_000); long(r, 15, 1); long(r, 19, 33_000) }
                3 => {
                    let id = *self.asked.borrow() as u32;
                    r[1] = id as u8;
                    long(r, 3, (id % 10) * 40_000 + 20_000);
                    long(r, 7, (id / 10) * 50_000 + 25_000);
                    r[23..27].copy_from_slice(&[255, 255, 255, 1]);
                }
                _ => panic!(),
            }
            Ok(())
        }
    }

    #[test]
    fn lamps_are_lit_one_by_one_and_left_alone_again() {
        let s = Shape::of(&description());
        assert!(s.has(hid::LAMPS));
        assert_eq!((s.blank(Way::Feature, 1).len(), s.blank(Way::Feature, 3).len(), s.blank(Way::Feature, 6).len()), (23, 29, 2));
        let a = Array { alone: Rc::new(RefCell::new(true)), colors: Rc::new(RefCell::new(vec![[0; 4]; 20])), ..Default::default() };
        let mut l = lamps::Lamps::new(Box::new(a.clone()), &s).unwrap();
        assert_eq!((l.kind, l.every()), (1, Duration::from_millis(50)));
        let was = l.look().unwrap().unwrap();
        l.start().unwrap();
        assert!(!*a.alone.borrow());
        l.paint(&tones(), 0.2).unwrap();
        // Twenty lamps in groups of eight are one picture, and the light goes around: the two ends differ.
        assert_eq!(*a.frames.borrow(), 1);
        assert!(a.colors.borrow().iter().all(|c| c[3] == 1 && c[..3] != [0; 3]) && a.colors.borrow()[0] != a.colors.borrow()[19]);
        l.give(&was).unwrap();
        assert!(*a.alone.borrow());
    }

    #[test]
    fn values_sit_where_the_description_says() {
        let s = Shape::of(&[0x05, 0x59, 0x09, 0x01, 0xA1, 0x01, 0x85, 0x07, 0x75, 0x03, 0x95, 0x01, 0xB1, 0x03, 0x09, 0x21, 0x75, 0x0A, 0xB1, 0x02, 0xC0]);
        let f = s.find(hid::LAMPS, 0x0059_0021, 0).unwrap();
        assert_eq!((f.at, f.bits, f.report), (3, 10, 7));
        let mut b = s.blank(Way::Feature, 7);
        hid::put(&mut b, f, 0x2A5);
        assert_eq!((b.len(), get(&b, f), b[1] & 7), (3, 0x2A5, 0));
    }

    #[test]
    fn a_mouse_that_says_it_types_is_not_a_keyboard() {
        let node = |d: &[u8]| Node { dev: String::new(), vid: 1, pid: 1, name: String::new(), whole: String::new(), part: 0, shape: Shape::of(d), open: true };
        let mouse = node(&[0x05, 1, 9, 6, 0xA1, 1, 5, 7, 0x19, 0xE0, 0x29, 0xE7, 0x15, 0, 0x25, 1, 0x75, 1, 0x95, 8, 0x81, 2, 0xC0]);
        let real = node(&[0x05, 1, 9, 6, 0xA1, 1, 5, 8, 0x19, 1, 0x29, 5, 0x15, 0, 0x25, 1, 0x75, 1, 0x95, 5, 0x91, 2, 0xC0]);
        assert!(!hid::is_keyboard(&[&mouse]) && hid::is_keyboard(&[&real]));
    }

    #[test]
    fn a_server_that_is_running_gets_the_same_effect_back() {
        use std::io::{Read, Write};
        let door = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
        let address = door.local_addr().unwrap();
        let served = std::thread::spawn(move || {
            let (mut s, _) = door.accept().unwrap();
            let mut heard: Vec<(u32, Vec<u8>)> = Vec::new();
            loop {
                let mut head = [0u8; 16];
                if s.read_exact(&mut head).is_err() { return heard }
                let n = |k: usize| u32::from_le_bytes(head[k..k + 4].try_into().unwrap());
                let mut body = vec![0; n(12) as usize];
                s.read_exact(&mut body).unwrap();
                let answer = match n(8) { 40 => Some(4u32.to_le_bytes().to_vec()), 0 => Some(1u32.to_le_bytes().to_vec()), 1 => Some(openrgb::pretend::body(5, &[("Direct", 32, 1), ("Wave", 1, 3)], 1, &[1, 2, 3, 4])), _ => None };
                if let Some(a) = answer {
                    let mut b = b"ORGB".to_vec();
                    for v in [0, n(8), a.len() as u32] { b.extend(v.to_le_bytes()) }
                    b.extend(a);
                    s.write_all(&b).unwrap();
                } else { heard.push((n(8), body)) }
            }
        });
        let mut s = openrgb::Server::at(address).unwrap();
        let e = s.all().unwrap().remove(0);
        assert!(e.can() == ("frames", "zone") && !e.wears() && e.name == "Test Board" && e.place == "HID: /dev/hidraw99");
        let mut l = openrgb::Remote::new(s, e);
        let was = l.look().unwrap().unwrap();
        l.start().unwrap();
        l.paint(&tones(), 0.3).unwrap();
        l.give(&was).unwrap();
        drop(l);
        let heard = served.join().unwrap();
        assert_eq!(heard.iter().map(|h| h.0).collect::<Vec<_>>(), [50, 1101, 1050, 1101]);
        let (light, back) = (&heard[2].1, &heard[3].1);
        assert!(light.len() == 22 && light[..4] == 22u32.to_le_bytes() && light[4] == 4);
        // Size, which effect, and then the block that described it, byte for byte.
        let all = openrgb::pretend::body(5, &[("Direct", 32, 1), ("Wave", 1, 3)], 1, &[1, 2, 3, 4]);
        assert!(back[..4] == (back.len() as u32).to_le_bytes() && back[4..8] == 1u32.to_le_bytes());
        assert!(all.windows(back.len() - 8).any(|w| w == &back[8..]) && back[10..14] == *b"Wave");
    }


    #[test]
    fn only_what_may_have_a_light_wakes_the_watch() {
        assert!(rounds::matters(b"libudev\0\xfe\xedACTION=add\0SUBSYSTEM=hidraw\0DEVNAME=/dev/hidraw3\0"));
        assert!(!rounds::matters(b"ACTION=change\0SUBSYSTEM=power_supply\0NAME=SUBSYSTEM=leds2\0"));
    }

    #[test]
    fn a_name_that_goes_to_a_command_has_nothing_odd_in_it() {
        assert_eq!(glob("input12:rgb:indicator").as_deref(), Some("input*:rgb:indicator"));
        assert_eq!(glob("rgb:kbd_backlight").as_deref(), Some("rgb:kbd_backlight"));
        for bad in ["x'; rm -rf ~ #", "a b", "a\"b", "$(id)", "a*b"] { assert_eq!(glob(bad), None) }
    }

    #[test]
    fn colours_are_the_ones_of_the_edge() {
        let t = Tones::of(&["#7aa7ff", "#7aa7ff", "#7aa7ff"], false).unwrap();
        assert_eq!(t.pure(0), [50, 99, 255]);
        assert_eq!(t.led(0.0, 0.0), [50, 99, 255]);
        assert!(t.led(0.0, 0.25)[2] < 70);
        assert!(Tones::of(&["#fff", "x", "#000000"], false).is_none() && Tones::of(&["#ff102030"; 3], false).is_some());
        let [h, s] = t.wheel(0.0, 0.0);
        assert!((h as i32 - 160).abs() < 4 && s > 200);
    }

    #[test]
    fn the_name_says_the_size() {
        use layout::{Size::*, by_name};
        for (name, size) in [("5075B Plus", Some(S75)), ("2.4G Wireless Keyboard", None), ("GK61", Some(S60)), ("RK84 RGB", Some(S75)), ("Keychron K8", None), ("MOD 3098B", Some(S96)), ("ACR TKL", Some(Tkl)), ("5108S", Some(Full)), ("K380 Multi-Device", None), ("KB104", Some(Full)), ("HS Receiver 8K", None), ("Ajazz AK680", None), ("ZOOM65", Some(S65))] {
            assert_eq!(by_name(name), size, "{name}");
        }
    }

    #[test]
    fn the_usual_ones_have_their_keys_and_none_on_top_of_another() {
        use layout::{Kind::*, Size::*, closest, usual};
        let counts = [(S60, 61), (S65, 68), (S75, 83), (Tkl, 87), (S96, 98), (Full, 104)];
        for (size, n) in counts { assert_eq!(usual(size, Ansi).len(), n, "{size:?}"); }
        for (kind, n) in [(Ansi, 104), (Iso, 105), (Abnt, 106)] { assert_eq!(usual(Full, kind).len(), n); }
        for size in [S60, S65, S75, Tkl, S96, Full, Lap] {
            for kind in [Ansi, Iso, Abnt, Jis] {
                let all = usual(size, kind);
                let codes: std::collections::HashSet<i32> = all.iter().map(|k| k.code).collect();
                assert_eq!(codes.len(), all.len(), "{size:?} {kind:?} repeats a key");
                if size != Lap { assert_eq!(closest(&codes), (size, kind)); }
                for (n, a) in all.iter().enumerate() {
                    // The lower half of an Enter stands for the whole of it.
                    let boxes = |k: &layout::Key| { let mut b = vec![[k.x, k.y, k.w, k.h]]; if let Some(m) = k.more { b.push([k.x + m[0], k.y + m[1], m[2], m[3]]) } b };
                    for b in &all[n + 1..] {
                        for p in boxes(a) { for q in boxes(b) {
                            let over = p[0] + 0.01 < q[0] + q[2] && q[0] + 0.01 < p[0] + p[2] && p[1] + 0.01 < q[1] + q[3] && q[1] + 0.01 < p[1] + p[3];
                            assert!(!over, "{size:?} {kind:?}: {a:?} {b:?}");
                        } }
                    }
                }
            }
        }
    }

    #[test]
    fn lamps_give_back_the_keyboard_they_are_in() {
        use layout::{Kind::*, Size::*, closest, from_lamps, usual};
        for (size, kind) in [(S65, Ansi), (S75, Ansi), (Tkl, Ansi), (S60, Ansi), (Full, Ansi)] {
            // One lamp under the middle of each key, as the standard has them, in thousandths of a millimeter.
            let real: Vec<layout::Key> = usual(size, kind).into_iter().filter(|k| k.code > 0 && k.h == 1.0).collect();
            let spots: Vec<(i32, f32, f32)> = real.iter().map(|k| (k.code, (k.x + k.w / 2.0) * 19050.0 + 7000.0, (k.y + 0.5) * 19050.0 + 9000.0)).collect();
            let found = from_lamps(&spots);
            assert_eq!(found.len(), real.len());
            for k in &found {
                let r = real.iter().find(|r| r.code == k.code).unwrap();
                assert!((r.x - k.x).abs() < 0.06 && (r.y - k.y).abs() < 0.06 && (r.w - k.w).abs() < 0.06, "{size:?}: {r:?} {k:?}");
            }
            assert_eq!(closest(&found.iter().map(|k| k.code).collect()), (size, kind));
        }
    }

    /// One that keeps its definition inside, as Vial does.
    struct Packed(Vec<u8>);
    impl Wire for Packed {
        fn set(&mut self, _: &[u8]) -> io::Result<()> { unreachable!() }
        fn get(&mut self, _: &mut [u8]) -> io::Result<()> { unreachable!() }
        fn talk(&mut self, out: &[u8], back: &mut [u8], mine: &dyn Fn(&[u8]) -> bool) -> io::Result<()> {
            let c = &out[1..];
            back.copy_from_slice(c);
            match (c[0], c[1]) {
                (1, _) => back[2] = 9,
                (0xFE, 0) => { back.fill(0); back[0] = 6; back[4..12].copy_from_slice(&[7; 8]) }
                (0xFE, 1) => { back.fill(0); back[..4].copy_from_slice(&(self.0.len() as u32).to_le_bytes()) }
                (0xFE, 2) => { back.fill(0); let at = u32::from_le_bytes(c[2..6].try_into().unwrap()) as usize * 32; let part = &self.0[at..self.0.len().min(at + 32)]; back[..part.len()].copy_from_slice(part) }
                _ => back[0] = 0xFF,
            }
            assert!(mine(back));
            Ok(())
        }
    }
    #[test]
    fn a_keyboard_that_knows_itself_is_drawn_as_it_says() {
        use std::io::Write;
        let def = br#"{"matrix":{"rows":2,"cols":3},"layouts":{"keymap":[["0,0",{"x":1},"0,0\n\n\n\n\n\n\n\n\ne","0,1\n\n\n\n\n\n\n\n\ne"],[{"w":1.25,"h":2,"w2":1.5,"h2":1,"x2":-0.25},"1,0"],[{"r":15,"rx":4,"ry":1},"1,1"]]}}"#;
        let mut c = std::process::Command::new("xz").arg("-c").stdin(std::process::Stdio::piped()).stdout(std::process::Stdio::piped()).spawn().unwrap();
        c.stdin.take().unwrap().write_all(def).unwrap();
        let mut v = via::Via::new(Box::new(Packed(c.wait_with_output().unwrap().stdout))).unwrap();
        assert!(v.tells());
        let keys = via::drawing(&v.definition().unwrap());
        assert_eq!(keys.len(), 4);
        assert_eq!((&keys[1]["knob"], &keys[1]["x"], keys[1].get("row")), (&json!(true), &json!(2.0), None));
        assert_eq!(keys[2]["more"], json!([-0.25, 0.0, 1.5, 1.0]));
        assert_eq!((&keys[3]["lean"], &keys[3]["x"], &keys[3]["y"]), (&json!([15.0, 4.0, 1.0]), &json!(4.0), &json!(1.0)));
        // One with the same channel and nothing inside says so, and it is left at that.
        assert!(via::Via::new(Box::new(Board::default())).unwrap().definition().is_none());
    }

    #[test]
    fn letters_are_the_ones_of_the_layout() {
        let br = layout::letters("br", "");
        assert_eq!((&br["4"], &br["51"], &br["52"], &br["30"], &br["135"]), (&json!(["A"]), &json!(["Ç"]), &json!(["~", "^"]), &json!(["1", "!"]), &json!(["/", "?"])));
        assert_eq!(layout::letters("fr", "")["4"], json!(["Q"]));
        assert_eq!(layout::letters("us", "")["51"], json!([";", ":"]));
    }
}
