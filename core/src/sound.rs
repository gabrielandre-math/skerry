// sound <event> <folder of the sounds>: decides whether what happened is worth a sound, plays it and ends.
//   look                      takes note of how things are now, so that the first change has a before
//   sample <folder> [name]   what somebody asked to hear, whatever the rules say
//   stop                      ends a ring or a sample
// How loud, which tone and which moments come from the settings; silence, calls and recordings are respected here.
use crate::files::unquote;
use crate::util::{home, read, save};
use serde_json::Value;
use std::io::Write;
use std::os::fd::AsRawFd;
use std::os::unix::fs::DirBuilderExt;
use std::os::unix::process::CommandExt;
use std::path::Path;
use std::process::{Command, Stdio};
use std::sync::atomic::{AtomicBool, Ordering};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

/// What belongs together in the settings, and how much of it may sound: group, its moments, the least seconds between
/// two, the most in a minute, and whether silence takes it.
const GROUPS: &[(&str, &[&str], f64, usize, bool)] = &[
    ("notices", &["notice", "attention", "error", "success"], 1.5, 4, true),
    ("people", &["message", "message-sent", "email", "mention", "call"], 1.5, 6, true),
    ("agenda", &["reminder", "event", "timer", "alarm"], 1.0, 8, false),
    ("assistant", &["assistant-listens", "assistant-answers", "assistant-done", "assistant-needs"], 1.2, 5, true),
    ("files", &["trash", "trash-in", "copy"], 0.6, 10, false),
    ("capture", &["shot", "record-start", "record-stop"], 0.3, 20, false),
    ("devices", &["device", "device-out", "charger", "battery"], 1.2, 5, false),
    ("session", &["welcome", "lock", "unlock"], 0.3, 10, false),
    ("focus", &["focus-on", "focus-off", "theme"], 0.5, 8, false),
    // What one's own hand did. A call silences it, as silence does.
    ("touch", &["snap", "limit"], 0.08, 240, true),
    ("volume", &["volume"], 0.06, 2000, false),
];
/// Off until somebody wants them.
const SHY: &[&str] = &["volume"];
/// What is heard over a call or a recording all the same: it is about it, or cannot wait.
const OVER: &[&str] = &["assistant-listens", "record-start", "record-stop", "alarm", "timer"];

fn group(event: &str) -> Option<&'static (&'static str, &'static [&'static str], f64, usize, bool)> {
    GROUPS.iter().find(|g| g.1.contains(&event))
}

fn names(dir: &str) -> impl Iterator<Item = std::fs::DirEntry> {
    std::fs::read_dir(dir).into_iter().flatten().flatten()
}

fn now() -> f64 {
    SystemTime::now().duration_since(UNIX_EPOCH).unwrap_or_default().as_secs_f64()
}

fn recent(t: SystemTime, seconds: f64) -> bool {
    SystemTime::now().duration_since(t).unwrap_or(Duration::ZERO).as_secs_f64() < seconds
}

fn runtime() -> String {
    std::env::var("XDG_RUNTIME_DIR").unwrap_or_else(|_| "/tmp".into())
}

struct Notes { dir: String, trash: String }

impl Notes {
    /// What was noted last time, and the new note in its place.
    fn before(&self, name: &str, now: &str) -> Option<String> {
        let path = format!("{}/sound-{name}", self.dir);
        let old = std::fs::read(&path).ok().map(|b| String::from_utf8_lossy(&b).into_owned());
        let _ = save(Path::new(&path), now.as_bytes());
        old
    }

    /// Where the first things in the trash came from; nothing when it is empty.
    fn thrown(&self) -> String {
        names(&format!("{}/files", self.trash)).take(60).map(|e| {
            let info = std::fs::read(format!("{}/info/{}.trashinfo", self.trash, e.file_name().to_string_lossy())).unwrap_or_default();
            info.split(|c| *c == b'\n').find_map(|l| l.strip_prefix(b"Path=")).map_or_else(|| "?".into(), |p| unquote(p).to_string_lossy().into_owned())
        }).collect::<Vec<_>>().join("\n")
    }

    /// Emptied, or with something more in it.
    fn trashed(&self) -> Option<&'static str> {
        let count = names(&format!("{}/files", self.trash)).count();
        let had = self.before("trash-n", &count.to_string()).and_then(|n| n.parse::<usize>().ok());
        let old = self.before("trash", &self.thrown()).unwrap_or_default();
        // Things put back where they were also leave the trash empty, and in silence.
        if count == 0 && !old.is_empty() {
            return (!old.split('\n').any(|p| p.starts_with('/') && Path::new(p).symlink_metadata().is_ok())).then_some("trash");
        }
        had.is_some_and(|n| count > n).then_some("trash-in")
    }

    fn plugged(&self) -> Option<&'static str> {
        let now = names("/sys/bus/usb/devices").filter(|e| !e.file_name().to_string_lossy().contains(':')).count();
        let old: usize = self.before("device", &now.to_string())?.parse().ok()?;
        if now > old { Some("device") } else if now < old { Some("device-out") } else { None }
    }

    fn pictured(&self) -> Option<&'static str> {
        let dir = std::env::var("OMARCHY_SCREENSHOT_DIR").ok().filter(|s| !s.is_empty()).unwrap_or_else(|| format!("{}/Pictures/Screenshots", home()));
        let (when, name) = names(&dir).filter_map(|e| Some((std::fs::metadata(e.path()).ok()?.modified().ok()?, e.file_name().to_string_lossy().into_owned()))).max_by_key(|(t, _)| *t)?;
        (recent(when, 3.0) && self.before("shot", &name).as_deref() != Some(&name)).then_some("shot")
    }

    /// The recording of the screen that began or ended. One that takes the sound of the computer begins in silence.
    fn filmed(&self) -> Option<&'static str> {
        let pid = read(&format!("{}/omarchy-screenrecord-pid", runtime())).trim().to_string();
        let line = if pid.is_empty() { String::new() } else { read(&format!("/proc/{pid}/cmdline")) };
        let old = self.before("recording", if line.is_empty() { "" } else { &pid }).unwrap_or_default();
        match (old.is_empty(), line.is_empty()) {
            (true, false) if !line.split('\0').any(|a| a == "-a") => Some("record-start"),
            (false, true) => Some("record-stop"),
            _ => None,
        }
    }

    /// Once for each session, while it is still coming up.
    fn arrived(&self) -> Option<&'static str> {
        let mark = format!("{}/sound-welcome", self.dir);
        if Path::new(&mark).exists() {
            return None;
        }
        let _ = std::fs::write(&mark, "");
        let who = std::env::var("HYPRLAND_INSTANCE_SIGNATURE").ok()?;
        let began = std::fs::metadata(format!("{}/hypr/{who}/hyprland.lock", runtime())).and_then(|m| m.modified()).ok()?;
        recent(began, 90.0).then_some("welcome")
    }

    /// The notice that comes along with another sound says nothing, and whoever repeats itself is heard a few times only.
    /// What was held back counts too: it takes a quiet minute to be heard again.
    fn room(&self, event: &str, pool: &str, gap: f64, most: usize) -> bool {
        let path = format!("{}/sound-pace", self.dir);
        let Ok(file) = std::fs::OpenOptions::new().create(true).truncate(false).read(true).write(true).open(&path) else { return true };
        unsafe { libc::flock(file.as_raw_fd(), libc::LOCK_EX) };
        let (t, text) = (now(), read(&path));
        let (good, kept) = paced(&text, event, pool, gap, most, t);
        let _ = std::fs::write(&path, kept);
        good
    }
}

/// Each line: when, which group, whether it was heard.
fn paced(text: &str, event: &str, pool: &str, gap: f64, most: usize, t: f64) -> (bool, String) {
    let past: Vec<(f64, &str, bool)> = text.lines().filter_map(|l| { let mut w = l.split(' '); Some((w.next()?.parse().ok()?, w.next()?, w.next()? == "1")) }).filter(|p| t - p.0 < 60.0 && p.0 <= t + 1.0).collect();
    let near = past.iter().any(|p| p.2 && t - p.0 < if event == "notice" { 1.5 } else if p.1 == pool { gap } else { 0.0 });
    let good = !near && past.iter().filter(|p| p.1 == pool).count() < most;
    let mut kept = past.iter().skip(past.len().saturating_sub(40)).map(|p| format!("{:.3} {} {}\n", p.0, p.1, u8::from(p.2))).collect::<String>();
    kept += &format!("{t:.3} {pool} {}\n", u8::from(good));
    (good, kept)
}

/// Which sound a notification deserves, from who sent it and what it is.
fn told(e: &Value) -> Option<&'static str> {
    let word = |k: &str| e[k].as_str().unwrap_or("").to_lowercase();
    let who = [word("app"), word("appIcon"), word("source")].join(" ");
    let (title, body) = (word("summary"), word("body"));
    let all = format!("{title} {body}");
    let has = |s: &str, l: &[&str]| l.iter().any(|w| s.contains(w));
    if e["urgency"].as_i64() == Some(0) {
        return None;
    }
    if has(&word("glyph"), &["\u{f00ed}"]) {
        return Some("event");
    }
    if has(&word("glyph"), &["\u{f088c}"]) || has(&who, &["calendar", "agenda", "reminder"]) || has(&body, &["calendar.google.com"]) {
        return Some("reminder");
    }
    if has(&who, &["thunderbird", "geary", "evolution", "mailspring", "betterbird", "protonmail", "hey"]) || has(&body, &["mail.google.com", "app.hey.com", "outlook.live.com", "outlook.office.com"]) {
        return Some("email");
    }
    if has(&who, &["whatsapp", "zapzap", "telegram", "signal", "discord", "vesktop", "slack", "element", "teams", "messages", "zulip", "mattermost", "fractal", "messenger"])
        || has(&body, &["web.whatsapp.com", "discord.com", "messages.google.com", "app.slack.com", "web.telegram.org", "teams.microsoft.com", "messenger.com"]) {
        if has(&all, &["incoming call", "is calling", "calling you", "incoming video", "chamada recebida", "chamada de", "está ligando", "te ligando", "ligação de"]) { // pt
            return Some("call");
        }
        return Some(if has(&all, &["mentioned you", "mencionou você", "te mencionou", "marcou você"]) { "mention" } else { "message" }); // pt
    }
    Some(if e["urgency"].as_i64() == Some(2) { "attention" } else { "notice" })
}

fn board() -> String {
    format!("{}/.local/state/omarchy/notifications", home())
}

/// The cards on the screen: key, when it came, and the card.
fn cards() -> Vec<(String, f64, Value)> {
    let all: Value = serde_json::from_str(&read(&format!("{}/live.json", board()))).unwrap_or_default();
    all.as_array().into_iter().flatten().map(|e| (e["key"].to_string(), e["ts"].as_f64().unwrap_or(0.0), e.clone())).collect()
}

/// Whether somebody is on a call or recording: a program that takes what a microphone hears, or one that films.
fn engaged(dump: &Value) -> bool {
    let Some(all) = dump.as_array() else { return false };
    let prop = |o: &Value, k: &str| o["info"]["props"][k].as_str().unwrap_or("").to_string();
    let class = |id: &Value| all.iter().find(|o| o["id"] == *id).map(|o| (prop(o, "media.class"), format!("{} {} {}", prop(o, "application.process.binary"), prop(o, "application.name"), prop(o, "node.name")).to_lowercase())).unwrap_or_default();
    all.iter().filter(|o| o["type"] == "PipeWire:Interface:Link" && o["info"]["state"] == "active").any(|l| {
        let ((from, _), (to, who)) = (class(&l["info"]["output-node-id"]), class(&l["info"]["input-node-id"]));
        // Whoever only draws a level is not listening.
        to == "Stream/Input/Audio" && !["quickshell", "cava", "pavucontrol"].iter().any(|n| who.contains(n))
            && (from.starts_with("Audio/Source") || ["obs", "gpu-screen-recorder", "wf-recorder", "kooha", "simplescreenrecorder"].iter().any(|n| who.contains(n)))
    })
}

static STOP: AtomicBool = AtomicBool::new(false);
extern "C" fn stop(_: libc::c_int) {
    STOP.store(true, Ordering::Relaxed);
}

#[repr(C)]
struct Info { frames: i64, rate: i32, channels: i32, format: i32, sections: i32, seekable: i32 }

/// The whole file in two channels, read by the library that pw-play itself reads files with.
fn samples(file: &str) -> Option<(Vec<f32>, i32)> {
    unsafe {
        let lib = libc::dlopen(c"libsndfile.so.1".as_ptr(), libc::RTLD_NOW);
        if lib.is_null() {
            return None;
        }
        let find = |n: &std::ffi::CStr| Some(libc::dlsym(lib, n.as_ptr())).filter(|p| !p.is_null());
        let open: extern "C" fn(*const libc::c_char, i32, *mut Info) -> *mut libc::c_void = std::mem::transmute(find(c"sf_open")?);
        let take: extern "C" fn(*mut libc::c_void, *mut f32, i64) -> i64 = std::mem::transmute(find(c"sf_readf_float")?);
        let close: extern "C" fn(*mut libc::c_void) -> i32 = std::mem::transmute(find(c"sf_close")?);
        let mut i: Info = std::mem::zeroed();
        let f = open(crate::util::cpath(Path::new(file)).as_ptr(), 0x10, &mut i);
        if f.is_null() {
            return None;
        }
        let good = i.channels == 2 && i.frames > 0 && i.frames < 48000 * 120;
        let mut v = vec![0f32; if good { i.frames as usize * 2 } else { 0 }];
        let n = if good { take(f, v.as_mut_ptr(), i.frames) } else { 0 };
        close(f);
        v.truncate(n.max(0) as usize * 2);
        (!v.is_empty()).then_some((v, i.rate))
    }
}

/// Who rings or plays a sample now. There is only one.
fn hush(dir: &str) {
    let path = format!("{dir}/sound-loop");
    if let Ok(pid) = read(&path).trim().parse::<i32>() {
        let who = read(&format!("/proc/{pid}/comm"));
        if pid > 1 && pid != std::process::id() as i32 && ["pw-play", "pw-cat", "skerry-core"].contains(&who.trim()) {
            unsafe { libc::kill(pid, libc::SIGTERM) };
        }
    }
    let _ = std::fs::remove_file(path);
}

fn player(level: f64) -> Command {
    let mut c = Command::new("pw-cat");
    c.args(["--playback", "--media-role=Notification", &format!("--volume={level:.3}"), "--properties={ application.name = \"System sounds\" application.id = \"skerry-sound\" node.name = \"skerry-sound\" }"]);
    c
}

/// A file that goes round without a seam, until the card that called for it is gone, somebody stops it, or `long`.
fn ring(file: &str, level: f64, long: f64, grows: bool, dir: &str, answered: bool) -> Option<()> {
    let (data, rate) = samples(file)?;
    unsafe { libc::signal(libc::SIGTERM, stop as *const () as libc::sighandler_t) };
    let mut child = player(level).args(["--raw", "--format=f32", &format!("--rate={rate}"), "--channels=2", "--latency=60ms", "-"]).stdin(Stdio::piped()).stderr(Stdio::null()).spawn().ok()?;
    let _ = std::fs::write(format!("{dir}/sound-loop"), std::process::id().to_string());
    let mut pipe = child.stdin.take()?;
    unsafe { libc::signal(libc::SIGPIPE, libc::SIG_IGN); libc::fcntl(pipe.as_raw_fd(), libc::F_SETPIPE_SZ, 32768) };
    let (began, start, rate) = (Instant::now(), now(), rate as f64);
    let (mut at, mut done, mut card, mut looked, mut end) = (0usize, 0f64, None::<String>, 0f64, long - 0.35);
    let step = (rate * 0.02) as usize;
    loop {
        if STOP.load(Ordering::Relaxed) {
            end = end.min(done);
        }
        // The card of a call or of a timer that went away was answered.
        if answered && done - looked > 0.4 {
            looked = done;
            let all = cards();
            match &card {
                None => card = all.iter().filter(|c| (c.1 - start).abs() < 3.0).map(|c| c.0.clone()).next_back(),
                Some(k) if !all.iter().any(|c| c.0 == *k) => end = end.min(done),
                _ => {}
            }
        }
        if done > end + 0.35 {
            break;
        }
        let mut out = Vec::with_capacity(step * 8);
        for i in 0..step {
            let t = done + i as f64 / rate;
            let up = if grows { 0.35 + 0.65 * (t / 7.0).min(1.0) } else { 1.0 };
            let down = (1.0 - (t - end) / 0.35).clamp(0.0, 1.0);
            for c in 0..2 {
                out.extend_from_slice(&(data[at + c] * (up * down * down) as f32).to_le_bytes());
            }
            at = (at + 2) % data.len();
        }
        if pipe.write_all(&out).is_err() {
            break;
        }
        done += step as f64 / rate;
        // The pipe sets the pace; if it does not, the clock does.
        if done - began.elapsed().as_secs_f64() > 1.0 {
            std::thread::sleep(Duration::from_millis(20));
        }
    }
    drop(pipe);
    let _ = child.wait();
    if read(&format!("{dir}/sound-loop")).trim() == std::process::id().to_string() {
        let _ = std::fs::remove_file(format!("{dir}/sound-loop"));
    }
    Some(())
}

pub fn run(args: &[String]) -> i32 {
    let data = std::env::var("XDG_DATA_HOME").unwrap_or_else(|_| format!("{}/.local/share", home()));
    let n = Notes { dir: format!("{}/skerry", runtime()), trash: format!("{data}/Trash") };
    let _ = std::fs::DirBuilder::new().recursive(true).mode(0o700).create(&n.dir);
    let (event, folder, which) = match args {
        [e] if e == "stop" => { hush(&n.dir); return 0 }
        [e, f] => (e.as_str(), f, ""),
        [e, f, w] if !w.contains("..") => (e.as_str(), f, w.as_str()),
        _ => {
            eprintln!("sound: look|stop|sample|notice|trash|device|shot|recording|<sound> <folder of the sounds> [name]");
            return 1;
        }
    };
    let prefs = crate::repair::prefs();
    let level = prefs["soundLevel"].as_f64().unwrap_or(0.8).clamp(0.0, 1.0).powi(2);
    let pick = |key: &str, other: &str, place: &str| {
        let name = prefs[key].as_str().filter(|s| !s.contains('/') && Path::new(&format!("{folder}/{place}/{s}.flac")).exists()).unwrap_or(other);
        format!("{place}/{name}")
    };
    let file = |event: &str| match event { "notice" => pick("soundTone", "pebble", "notices"), "call" => pick("soundRing", "veranda", "rings"), _ => event.into() };
    let play = |path: &str| {
        let e = player(level).arg(path).exec();
        eprintln!("sound: pw-cat: {e}");
        1
    };

    if event == "sample" {
        hush(&n.dir);
        let name = if which.is_empty() { file("notice") } else { which.into() };
        let path = format!("{folder}/{name}.flac");
        if name.starts_with("rings/") || name == "alarm" || name == "timer" {
            // One turn, and out softly.
            let long = samples(&path).map_or(4.0, |(d, r)| d.len() as f64 / 2.0 / r as f64);
            return if ring(&path, level, long + 0.3, false, &n.dir, false).is_some() { 0 } else { play(&path) };
        }
        let _ = std::fs::write(format!("{}/sound-loop", n.dir), std::process::id().to_string());
        return play(&path);
    }

    let event = match event {
        "look" => { (n.trashed(), n.plugged(), n.pictured(), n.filmed()); n.arrived() }
        "trash" => n.trashed(),
        "device" => n.plugged(),
        "shot" => n.pictured(),
        "recording" => n.filmed(),
        // The card that was just put up says what it is; one that leaves no trace is a plain notice.
        "notice" => match cards().into_iter().rfind(|c| (now() - c.1).abs() < 3.0) { Some(c) => told(&c.2), None => Some("notice") },
        other => GROUPS.iter().flat_map(|g| g.1).find(|e| **e == other).copied(),
    };
    let Some(event) = event else { return 0 };
    let Some(&(pool, _, gap, most, hushed)) = group(event) else { return 1 };
    let off = prefs["soundOff"].as_array().map_or(SHY.contains(&pool), |l| l.iter().any(|o| o == pool));
    if prefs["sounds"] != true || off || level < 0.0001 {
        return 0;
    }
    if hushed && serde_json::from_str::<Value>(&read(&format!("{}/quiet.json", board()))).is_ok_and(|q| q["dnd"] == true) {
        return 0;
    }
    if !n.room(event, pool, gap, most) {
        return 0;
    }
    if !OVER.contains(&event) && crate::util::capture(&mut Command::new("pw-dump"), Duration::from_secs(2)).is_some_and(|(_, o, _)| engaged(&serde_json::from_slice(&o).unwrap_or_default())) {
        return 0;
    }
    let path = format!("{folder}/{}.flac", file(event));
    if ["call", "alarm", "timer"].contains(&event) {
        hush(&n.dir);
        return if ring(&path, level, if event == "timer" { 20.0 } else { 40.0 }, true, &n.dir, true).is_some() { 0 } else { play(&path) };
    }
    play(&path)
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn a_notice_is_told_by_who_sent_it() {
        let t = |v: Value| told(&v);
        assert_eq!(t(json!({"app": "kitty", "summary": "Done", "urgency": 1})), Some("notice"));
        assert_eq!(t(json!({"app": "omasnap", "urgency": 0})), None);
        assert_eq!(t(json!({"app": "Discord", "summary": "Ana mentioned you", "urgency": 1})), Some("mention"));
        assert_eq!(t(json!({"app": "Google Chrome", "summary": "Ana", "body": "web.whatsapp.com\n\nHi", "urgency": 1})), Some("message"));
        assert_eq!(t(json!({"app": "Telegram", "summary": "Ana", "body": "Incoming call", "urgency": 2})), Some("call"));
        assert_eq!(t(json!({"app": "x", "glyph": "\u{f00ed}", "urgency": 1})), Some("event"));
        assert_eq!(t(json!({"app": "x", "glyph": "\u{f088c}", "urgency": 1})), Some("reminder"));
        assert_eq!(t(json!({"app": "disk", "summary": "Full", "urgency": 2})), Some("attention"));
    }

    #[test]
    fn who_repeats_itself_is_heard_a_few_times() {
        let (mut text, mut heard) = (String::new(), 0);
        for i in 0..40 {
            let (good, kept) = paced(&text, "notice", "notices", 1.5, 4, 1000.0 + 5.0 * i as f64);
            heard += usize::from(good);
            text = kept;
        }
        assert_eq!(heard, 4);
        assert!(paced(&text, "notice", "notices", 1.5, 4, 1000.0 + 5.0 * 39.0 + 61.0).0);
        // Together with another sound it says nothing, and the other way round it does.
        let (_, kept) = paced("", "shot", "capture", 0.3, 20, 10.0);
        assert!(!paced(&kept, "notice", "notices", 1.5, 4, 10.5).0);
        let (_, kept) = paced("", "notice", "notices", 1.5, 4, 10.0);
        assert!(paced(&kept, "shot", "capture", 0.3, 20, 10.1).0);
    }

    #[test]
    fn a_call_is_noticed_and_a_level_meter_is_not() {
        let node = |id: i32, class: &str, who: &str| json!({"id": id, "type": "PipeWire:Interface:Node", "info": {"props": {"media.class": class, "application.name": who}}});
        let link = |a: i32, b: i32| json!({"id": 99, "type": "PipeWire:Interface:Link", "info": {"state": "active", "output-node-id": a, "input-node-id": b}});
        let (mic, out) = (node(1, "Audio/Source", ""), node(2, "Audio/Sink", ""));
        assert!(engaged(&json!([mic, node(3, "Stream/Input/Audio", "Discord"), link(1, 3)])));
        assert!(!engaged(&json!([mic, node(3, "Stream/Input/Audio", "quickshell"), link(1, 3)])));
        assert!(!engaged(&json!([out, node(3, "Stream/Input/Audio", "cava"), link(2, 3)])));
        assert!(engaged(&json!([out, node(3, "Stream/Input/Audio", "OBS"), link(2, 3)])));
    }
}
