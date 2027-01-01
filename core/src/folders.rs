// What the file manager reads: the files of a folder already in order, and every change in it as it happens; how large things
// are; the disks; which programs open a file. With no words it stays beside the window and answers through its input, asleep
// in between. All that changes something is in files.rs.
use crate::files::{bins, whence};
use crate::util::{capture, emit, which};
use serde_json::{Value, json};
use std::cmp::Ordering;
use std::collections::HashSet;
use std::ffi::{CString, OsString};
use std::os::unix::ffi::OsStrExt;
use std::os::unix::fs::{FileTypeExt, MetadataExt};
use std::path::{Path, PathBuf};
use std::process::Command;
use std::time::{Duration, Instant};

const DIR: u32 = 1;
const LINK: u32 = 2;
const BROKEN: u32 = 4;
const RUNS: u32 = 8;
const SHUT: u32 = 16;
const EMPTY: u32 = 32;

// ---- order: as a person counts, 2 before 10, and with the accents beside their letters
#[derive(PartialEq, Eq, PartialOrd, Ord, Clone)]
enum Bit { Number(u128), Word(String) }
fn plain(c: char) -> char {
    match c {
        'à'..='å' => 'a', 'ç' => 'c', 'è'..='ë' => 'e', 'ì'..='ï' => 'i', 'ñ' => 'n', 'ò'..='ö' | 'ø' => 'o', 'ù'..='ü' => 'u', 'ý' | 'ÿ' => 'y',
        'ā' | 'ă' | 'ą' => 'a', 'ć' | 'č' => 'c', 'ď' | 'đ' => 'd', 'ē' | 'ė' | 'ę' | 'ě' => 'e', 'ğ' => 'g', 'ī' | 'ı' => 'i', 'ł' => 'l', 'ń' | 'ň' => 'n', 'ō' | 'ő' => 'o', 'ř' => 'r', 'ś' | 'š' | 'ş' => 's', 'ť' | 'ţ' => 't', 'ū' | 'ů' | 'ű' => 'u', 'ź' | 'ż' | 'ž' => 'z',
        c => c,
    }
}
fn key(name: &str) -> Vec<Bit> {
    let mut out: Vec<Bit> = Vec::new();
    for c in name.chars().flat_map(char::to_lowercase) {
        match (c.to_digit(10), out.last_mut()) {
            (Some(d), Some(Bit::Number(n))) => *n = n.saturating_mul(10).saturating_add(d as u128),
            (Some(d), _) => out.push(Bit::Number(d as u128)),
            (None, Some(Bit::Word(w))) => w.push(plain(c)),
            (None, _) => out.push(Bit::Word(plain(c).to_string())),
        }
    }
    out
}

const SHELVES: [(&str, &str); 8] = [
    ("images", " png jpg jpeg webp gif bmp svg avif ico psd kra xcf heic tif tiff raw dng cr2 nef arw jxl "),
    ("documents", " pdf doc docx odt rtf md txt rst log epub djvu "),
    ("sheets", " xls xlsx ods csv tsv ppt pptx odp "),
    ("music", " mp3 flac wav ogg opus m4a aac "),
    ("videos", " mp4 mkv webm mov avi m4v "),
    ("code", " js mjs ts tsx jsx py rs go c h cpp hpp cs java kt dart lua rb php qml sh bash zsh sql html css scss json toml yaml yml ini conf xml "),
    ("packed", " zip 7z rar gz xz zst tar tgz bz2 "),
    ("programs", " appimage deb rpm exe msi apk iso img dmg desktop "),
];
fn ending(name: &str) -> String {
    name.rfind('.').filter(|i| *i > 0).map_or(String::new(), |i| name[i + 1..].to_lowercase())
}
fn shelf(name: &str) -> usize {
    let e = format!(" {} ", ending(name));
    SHELVES.iter().position(|s| e.len() > 2 && s.1.contains(&e)).unwrap_or(SHELVES.len())
}

#[derive(Clone, PartialEq)]
struct Row {
    name: String,
    flags: u32,
    size: u64,
    time: i64,
    /// Only in the trash: where it lies, where it came from and when it went.
    bin: Option<(String, String, i64)>,
}
impl Row {
    fn dir(&self) -> bool {
        self.flags & DIR != 0
    }
    fn json(&self) -> Value {
        match &self.bin {
            Some((path, from, gone)) => json!([self.name, self.flags, self.size, self.time, path, from, gone]),
            None => json!([self.name, self.flags, self.size, self.time]),
        }
    }
}

fn look(path: &Path, name: String) -> Option<Row> {
    let own = path.symlink_metadata().ok()?;
    let link = own.file_type().is_symlink();
    let m = if link { path.metadata().ok() } else { Some(own.clone()) };
    let mut flags = if link { LINK } else { 0 };
    match &m {
        Some(m) if m.is_dir() => flags |= DIR,
        Some(m) if m.is_file() && m.mode() & 0o111 != 0 => flags |= RUNS,
        None => flags |= BROKEN,
        _ => {}
    }
    let m = m.unwrap_or(own);
    // Only what is not of this person can be closed to them, short of a mode that says so: asking about each would be slow.
    let mine = m.uid() == unsafe { libc::getuid() };
    if (!mine || m.mode() & 0o400 == 0) && unsafe { libc::access(crate::util::cpath(path).as_ptr(), libc::R_OK | if m.is_dir() { libc::X_OK } else { 0 }) } != 0 {
        flags |= SHUT;
    }
    let size = if m.is_file() { m.len() } else { 0 };
    Some(Row { name, flags, size, time: m.mtime() * 1000 + m.mtime_nsec() / 1_000_000, bin: None })
}

#[derive(Clone, Default, PartialEq)]
struct Want { path: PathBuf, hidden: bool, sort: String, reversed: bool, group: String }

fn midnight(days: i64) -> i64 {
    unsafe {
        let now = libc::time(std::ptr::null_mut());
        let mut t: libc::tm = std::mem::zeroed();
        libc::localtime_r(&now, &mut t);
        (t.tm_hour, t.tm_min, t.tm_sec) = (0, 0, 0);
        t.tm_mday -= days as i32;
        t.tm_isdst = -1;
        libc::mktime(&mut t) as i64 * 1000
    }
}
fn year(ms: i64) -> i64 {
    unsafe {
        let mut t: libc::tm = std::mem::zeroed();
        libc::localtime_r(&(ms / 1000), &mut t);
        t.tm_year as i64 + 1900
    }
}
/// The date a note of the trash has, in local time.
fn when(note: &str) -> i64 {
    let n: Vec<i32> = note.split(|c: char| !c.is_ascii_digit()).filter_map(|p| p.parse().ok()).collect();
    if n.len() < 6 { return 0; }
    unsafe {
        let mut t: libc::tm = std::mem::zeroed();
        (t.tm_year, t.tm_mon, t.tm_mday, t.tm_hour, t.tm_min, t.tm_sec, t.tm_isdst) = (n[0] - 1900, n[1] - 1, n[2], n[3], n[4], n[5], -1);
        libc::mktime(&mut t) as i64 * 1000
    }
}

fn of_trash() -> Vec<Row> {
    let mut out = Vec::new();
    for b in bins() {
        for e in std::fs::read_dir(b.join("files")).into_iter().flatten().map_while(Result::ok) {
            let mut note: OsString = e.file_name();
            note.push(".trashinfo");
            let note = b.join("info").join(note);
            let from = whence(&b, &note);
            let name = from.as_ref().and_then(|f| f.file_name()).map_or_else(|| e.file_name().to_string_lossy().into_owned(), |n| n.to_string_lossy().into_owned());
            let Some(mut r) = look(&e.path(), name) else { continue };
            let gone = crate::util::read(&note.to_string_lossy()).lines().find_map(|l| l.strip_prefix("DeletionDate=").map(when)).unwrap_or(0);
            r.bin = Some((e.path().to_string_lossy().into_owned(), from.and_then(|f| f.parent().map(|p| p.to_string_lossy().into_owned())).unwrap_or_default(), gone));
            out.push(r);
        }
    }
    out
}

/// Marks the folders with nothing in them, as far as it can be known at once: a slow disk is not kept waiting for it.
fn mark_empty(at: &Path, rows: &mut [Row]) {
    let began = Instant::now();
    for r in rows.iter_mut().filter(|r| r.dir() && r.flags & SHUT == 0).take(400) {
        if began.elapsed() > Duration::from_millis(30) { break; }
        if std::fs::read_dir(at.join(&r.name)).is_ok_and(|mut l| l.next().is_none()) { r.flags |= EMPTY; }
    }
}

/// The rows in order, and how many go under each title.
fn listing(w: &Want) -> Result<(Vec<Row>, Vec<(String, usize)>), &'static str> {
    let trash = w.path == bins()[0].join("files");
    let mut rows = if trash { of_trash() } else {
        let list = std::fs::read_dir(&w.path).map_err(|e| match e.raw_os_error() { Some(libc::EACCES | libc::EPERM) => "denied", Some(libc::ENOENT) => "missing", Some(libc::ENOTDIR) => "file", _ => "other" })?;
        list.map_while(Result::ok).filter_map(|e| {
            let name = e.file_name();
            if !w.hidden && name.as_bytes().first() == Some(&b'.') { return None; }
            look(&e.path(), name.to_string_lossy().into_owned())
        }).collect()
    };
    if !trash { mark_empty(&w.path, &mut rows); }
    let days = [midnight(0), midnight(1), midnight(6), midnight(30)];
    let date = |r: &Row| r.bin.as_ref().map_or(r.time, |b| b.2);
    let rank = |r: &Row| -> (i64, String) {
        match w.group.as_str() {
            "kind" => if r.dir() { (-1, "folders".into()) } else { let s = shelf(&r.name); (s as i64, SHELVES.get(s).map_or("other", |s| s.0).into()) },
            "size" => if r.dir() { (-1, "folders".into()) } else { let n = [1u64 << 30, 100 << 20, 10 << 20, 1 << 20, 1].iter().position(|s| r.size >= *s).unwrap_or(5); (n as i64, ["huge", "large", "medium", "small", "tiny", "none"][n].into()) },
            "date" => {
                let t = date(r);
                match days.iter().position(|d| t >= *d) { Some(n) => (n as i64, ["today", "yesterday", "week", "month"][n].into()), None => (9999 - year(t), year(t).to_string()) }
            }
            "name" => { let c = r.name.trim_start_matches('.').chars().flat_map(char::to_lowercase).next().map(plain).unwrap_or('#'); if c.is_alphabetic() { (c as i64, c.to_uppercase().to_string()) } else { (0, "#".into()) } }
            _ => (0, String::new()),
        }
    };
    let mut keyed: Vec<((i64, String), Vec<Bit>, String, Row)> = rows.drain(..).map(|r| (rank(&r), key(&r.name), if w.sort == "type" { ending(&r.name) } else { String::new() }, r)).collect();
    keyed.sort_by(|a, b| {
        let (x, y) = (&a.3, &b.3);
        let fixed = a.0.cmp(&b.0).then(y.dir().cmp(&x.dir()));
        let own = match w.sort.as_str() {
            "date" => y.time.cmp(&x.time),
            "size" => y.size.cmp(&x.size),
            "type" => a.2.cmp(&b.2),
            "gone" => date(y).cmp(&date(x)),
            "from" => x.bin.as_ref().map(|b| &b.1).cmp(&y.bin.as_ref().map(|b| &b.1)),
            _ => Ordering::Equal,
        }.then_with(|| a.1.cmp(&b.1)).then_with(|| x.name.cmp(&y.name)).then_with(|| x.bin.as_ref().map(|b| &b.0).cmp(&y.bin.as_ref().map(|b| &b.0)));
        fixed.then(if w.reversed { own.reverse() } else { own })
    });
    let mut parts: Vec<(String, usize)> = Vec::new();
    if !w.group.is_empty() {
        for k in &keyed {
            match parts.last_mut() { Some(p) if p.0 == k.0.1 => p.1 += 1, _ => parts.push((k.0.1.clone(), 1)) }
        }
    }
    Ok((keyed.into_iter().map(|k| k.3).collect(), parts))
}

// ---- beside the window
struct Watch { fd: i32, dir: i32, bin: i32, devs: i32 }
impl Watch {
    fn on(&self, p: &Path, mask: u32) -> i32 {
        unsafe { libc::inotify_add_watch(self.fd, crate::util::cpath(p).as_ptr(), mask) }
    }
}
const COMES: u32 = libc::IN_CREATE | libc::IN_DELETE | libc::IN_MOVED_FROM | libc::IN_MOVED_TO;

fn serve() -> i32 {
    let mut w = Watch { fd: unsafe { libc::inotify_init1(libc::IN_NONBLOCK | libc::IN_CLOEXEC) }, dir: -1, bin: -1, devs: -1 };
    let files = bins()[0].join("files");
    w.bin = w.on(&files, COMES);
    w.devs = w.on(Path::new("/dev/disk/by-uuid"), COMES);
    let mounts = CString::new("/proc/self/mounts").map_or(-1, |c| unsafe { libc::open(c.as_ptr(), libc::O_RDONLY | libc::O_CLOEXEC) });
    let (mut want, mut last, mut parts): (Want, Vec<Row>, Vec<(String, usize)>) = Default::default();
    let (mut due, mut first, mut said, mut space): (Option<Instant>, Option<Instant>, Option<usize>, Option<Instant>) = (None, None, None, None);
    let mut bin_due = Some(Instant::now());
    let mut heard: Vec<u8> = Vec::new();
    loop {
        let next = [due, bin_due, space].into_iter().flatten().min();
        let wait = next.map_or(-1, |t| t.saturating_duration_since(Instant::now()).as_millis() as i32 + 1);
        let mut p = [
            libc::pollfd { fd: 0, events: libc::POLLIN, revents: 0 },
            libc::pollfd { fd: w.fd, events: libc::POLLIN, revents: 0 },
            libc::pollfd { fd: mounts, events: libc::POLLPRI, revents: 0 },
        ];
        unsafe { libc::poll(p.as_mut_ptr(), p.len() as libc::nfds_t, wait) };
        let now = Instant::now();
        if p[0].revents != 0 {
            let mut b = [0u8; 8192];
            let n = unsafe { libc::read(0, b.as_mut_ptr().cast(), b.len()) };
            if n <= 0 { return 0; }
            heard.extend(&b[..n as usize]);
            while let Some(i) = heard.iter().position(|c| *c == b'\n') {
                let line: Vec<u8> = heard.drain(..=i).collect();
                let Ok(q) = serde_json::from_slice::<Value>(&line) else { continue };
                if q["disks"] == true { space = Some(now); }
                if q["trash"] == true { bin_due = Some(now); }
                // What was put in a folder of this one is no change here, and still shows.
                if q["look"] == true && !want.path.as_os_str().is_empty() { due = Some(now); }
                let Some(path) = q["path"].as_str() else { continue };
                let word = |k: &str| q[k].as_str().unwrap_or("").to_string();
                let new = Want { path: path.into(), hidden: q["hidden"] == true, sort: word("sort"), reversed: q["reversed"] == true, group: word("group") };
                if new.path != want.path || q["again"] == true {
                    if w.dir >= 0 { unsafe { libc::inotify_rm_watch(w.fd, w.dir) }; }
                    // The one of the trash is already there, and a folder has one watch only.
                    w.dir = if new.path == files { -1 } else { w.on(&new.path, COMES | libc::IN_ATTRIB | libc::IN_MODIFY | libc::IN_CLOSE_WRITE | libc::IN_DELETE_SELF | libc::IN_MOVE_SELF) };
                }
                want = new;
                (due, first) = (None, None);
                match listing(&want) {
                    Ok((rows, p)) => {
                        if !tell(&want, &rows, &p) { return 0; }
                        (last, parts) = (rows, p);
                    }
                    Err(code) => {
                        last.clear();
                        if !emit(&json!({ "path": path, "code": code })) { return 0; }
                    }
                }
            }
        }
        if p[1].revents != 0 {
            let mut b = [0u8; 65536];
            loop {
                let n = unsafe { libc::read(w.fd, b.as_mut_ptr().cast(), b.len()) };
                if n <= 0 { break; }
                let mut i = 0;
                while i + 16 <= n as usize {
                    let at = |k: usize| u32::from_ne_bytes([b[i + k], b[i + k + 1], b[i + k + 2], b[i + k + 3]]);
                    let (wd, mask, len) = (at(0) as i32, at(4), at(12) as usize);
                    i += 16 + len;
                    if mask & libc::IN_Q_OVERFLOW != 0 { due = Some(now); continue; }
                    if wd == w.devs { space = Some(now + Duration::from_millis(700)); continue; }
                    if wd == w.bin { bin_due = Some(now + Duration::from_millis(80)); if want.path != files { continue; } }
                    else if wd != w.dir || mask & libc::IN_IGNORED != 0 { continue; }
                    // A file that only grows is read again now and then; anything else almost at once, but never without a rest.
                    let quick = mask & !(libc::IN_MODIFY | libc::IN_ISDIR) != 0;
                    let from = *first.get_or_insert(now);
                    let t = if quick { (now + Duration::from_millis(50)).min(from + Duration::from_millis(250)) } else { from + Duration::from_millis(900) };
                    due = Some(if quick { t } else { due.map_or(t, |d| d.min(t)) });
                }
            }
        }
        if p[2].revents != 0 { space = Some(now + Duration::from_millis(150)); }
        let now = Instant::now();
        if due.is_some_and(|t| t <= now) {
            (due, first) = (None, None);
            match listing(&want) {
                Ok((rows, p)) => {
                    let same = rows.len() == last.len() && p == parts && rows.iter().zip(&last).all(|(a, b)| a.name == b.name && a.dir() == b.dir() && a.bin.as_ref().map(|x| &x.0) == b.bin.as_ref().map(|x| &x.0));
                    let ok = if same {
                        let new: Vec<Value> = rows.iter().zip(&last).enumerate().filter(|(_, (a, b))| a != b).map(|(i, (a, _))| json!([i, a.json()])).collect();
                        new.is_empty() || emit(&json!({ "path": want.path.to_string_lossy(), "patch": new }))
                    } else { tell(&want, &rows, &p) };
                    if !ok { return 0; }
                    (last, parts) = (rows, p);
                }
                Err(code) => { last.clear(); if !emit(&json!({ "path": want.path.to_string_lossy(), "code": code })) { return 0; } }
            }
        }
        if bin_due.is_some_and(|t| t <= now) {
            bin_due = None;
            if w.bin < 0 { w.bin = w.on(&files, COMES); }
            let n = bins().iter().map(|b| std::fs::read_dir(b.join("files")).map_or(0, |l| l.count())).sum();
            if said != Some(n) { said = Some(n); if !emit(&json!({ "trash": n })) { return 0; } }
        }
        if space.is_some_and(|t| t <= now) {
            space = None;
            // A trash that did not exist when the window opened does by now.
            if w.bin < 0 { bin_due = Some(now); }
            // A disk that does not answer must not hold the files.
            std::thread::spawn(|| emit(&json!({ "disks": disks() })));
        }
    }
}
fn tell(w: &Want, rows: &[Row], parts: &[(String, usize)]) -> bool {
    emit(&json!({ "path": w.path.to_string_lossy(), "rows": rows.iter().map(Row::json).collect::<Vec<_>>(), "parts": parts }))
}

// ---- how large
/// Every file counted once, however many names it has, told as it goes.
fn weigh(paths: Vec<PathBuf>, mut more: Value) -> i32 {
    let (mut files, mut dirs, mut size, mut disk, mut shut) = (0u64, 0u64, 0u64, 0u64, 0u64);
    let (mut seen, mut queue, mut last) = (HashSet::new(), paths, Instant::now());
    let mut line = |files: u64, dirs: u64, size: u64, disk: u64, shut: u64, done: bool| {
        for (k, v) in [("files", files), ("folders", dirs), ("size", size), ("disk", disk), ("shut", shut)] { more[k] = v.into(); }
        more["done"] = done.into();
        emit(&more)
    };
    while let Some(p) = queue.pop() {
        let Ok(m) = p.symlink_metadata() else { continue };
        if m.is_dir() {
            dirs += 1;
            match std::fs::read_dir(&p) { Ok(l) => queue.extend(l.map_while(Result::ok).map(|e| e.path())), Err(_) => shut += 1 }
        } else {
            files += 1;
            if m.nlink() > 1 && !seen.insert((m.dev(), m.ino())) { continue; }
            size += m.len();
        }
        disk += m.blocks() * 512;
        if last.elapsed() > Duration::from_millis(160) {
            last = Instant::now();
            if !line(files, dirs, size, disk, shut, false) { return 0; }
        }
    }
    line(files, dirs, size, disk, shut, true);
    0
}

// ---- looking for a name
fn simple(s: &str) -> String {
    s.chars().flat_map(char::to_lowercase).map(plain).collect()
}
/// Every name under a folder that has all these words, the nearest first, told as they are found. Capitals and accents are the same.
fn find(top: &str, words: &str, hidden: bool) -> i32 {
    const MOST: usize = 1500;
    let words: Vec<String> = simple(words).split_whitespace().map(str::to_string).collect();
    let (mut level, mut out, mut n, mut last) = (vec![PathBuf::from(top)], Vec::new(), 0, Instant::now());
    let end = Instant::now() + Duration::from_secs(25);
    while !level.is_empty() {
        let mut next = Vec::new();
        for d in level {
            for e in std::fs::read_dir(&d).into_iter().flatten().map_while(Result::ok) {
                let name = e.file_name().to_string_lossy().into_owned();
                if !hidden && name.starts_with('.') { continue; }
                let plain = simple(&name);
                if words.iter().all(|w| plain.contains(w)) && let Some(r) = look(&e.path(), name.clone()) {
                    out.push(json!([r.name, r.flags, r.size, r.time, e.path().to_string_lossy()]));
                    n += 1;
                }
                if e.file_type().is_ok_and(|t| t.is_dir()) && !["node_modules", ".git", "proc", "sys"].contains(&name.as_str()) { next.push(e.path()); }
                if n >= MOST || (!out.is_empty() && last.elapsed() > Duration::from_millis(120)) {
                    last = Instant::now();
                    if !emit(&json!({ "rows": std::mem::take(&mut out) })) { return 0; }
                }
                if n >= MOST { emit(&json!({ "done": true, "more": true })); return 0; }
            }
            if Instant::now() > end { emit(&json!({ "rows": out, "done": true, "more": true })); return 0; }
        }
        level = next;
    }
    emit(&json!({ "rows": out, "done": true, "more": false }));
    0
}

// ---- what a thing is
fn name_of(id: u32, group: bool) -> String {
    let file = crate::util::read(if group { "/etc/group" } else { "/etc/passwd" });
    file.lines().map(|l| l.split(':').collect::<Vec<_>>()).find(|f| f.get(2).is_some_and(|n| n.parse() == Ok(id))).map_or(id.to_string(), |f| f[0].to_string())
}
fn mime(paths: &[String]) -> Vec<String> {
    let Some((_, o, _)) = capture(Command::new("gio").args(["info", "-a", "standard::content-type", "--"]).args(paths), Duration::from_secs(5)) else { return Vec::new() };
    String::from_utf8_lossy(&o).lines().filter_map(|l| l.trim().strip_prefix("standard::content-type: ").map(str::to_string)).collect()
}
fn card(path: &str) -> Value {
    let p = Path::new(path);
    let Ok(own) = p.symlink_metadata() else { return json!({ "ok": false }) };
    let m = p.metadata().unwrap_or_else(|_| own.clone());
    let born = m.created().ok().and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok()).map_or(0, |d| d.as_millis() as u64);
    json!({
        "ok": true, "mode": m.mode() & 0o7777, "owner": name_of(m.uid(), false), "group": name_of(m.gid(), true), "mine": m.uid() == unsafe { libc::getuid() },
        "modified": m.mtime() * 1000, "opened": m.atime() * 1000, "created": born, "size": m.len(), "disk": m.blocks() * 512, "dir": m.is_dir(),
        "link": if own.file_type().is_symlink() { std::fs::read_link(p).map_or(String::new(), |l| l.to_string_lossy().into_owned()) } else { String::new() },
        "special": m.file_type().is_fifo() || m.file_type().is_socket() || m.file_type().is_block_device() || m.file_type().is_char_device(),
        "mime": mime(&[path.to_string()]).pop().unwrap_or_default(),
    })
}
/// The programs that open all of these, the usual one first.
fn programs(paths: &[String]) -> Value {
    let mut kinds: Vec<String> = Vec::new();
    for m in mime(&paths[..paths.len().min(200)]) { if !kinds.contains(&m) { kinds.push(m); } }
    let (mut usual, mut all): (Vec<String>, Option<Vec<String>>) = (Vec::new(), None);
    for k in kinds.iter().take(8) {
        let Some((_, o, _)) = capture(Command::new("gio").env("LC_ALL", "C.UTF-8").args(["mime", k]), Duration::from_secs(5)) else { continue };
        let said = String::from_utf8_lossy(&o).into_owned();
        let mut own: Vec<String> = Vec::new();
        if let Some(d) = said.lines().next().and_then(|l| l.rsplit(": ").next()).filter(|d| d.ends_with(".desktop")) { usual.push(d.into()); own.push(d.into()); }
        for l in said.lines().filter(|l| l.starts_with('\t')) { let l = l.trim().to_string(); if !own.contains(&l) { own.push(l); } }
        all = Some(match all { None => own, Some(a) => a.into_iter().filter(|x| own.contains(x)).collect() });
    }
    let one = usual.first().filter(|d| usual.iter().all(|x| x == *d)).cloned().unwrap_or_default();
    json!({ "mime": kinds, "usual": one, "apps": all.unwrap_or_default() })
}

// ---- disks
fn room(path: &str) -> Option<(u64, u64)> {
    unsafe {
        let mut s: libc::statvfs = std::mem::zeroed();
        (libc::statvfs(CString::new(path).ok()?.as_ptr(), &mut s) == 0).then(|| (s.f_blocks * s.f_frsize, s.f_bavail * s.f_frsize))
    }
}
fn flat(list: &Value, above: &str, out: &mut Vec<(Value, String)>) {
    for d in list.as_array().into_iter().flatten() {
        let own = d["path"].as_str().unwrap_or("").to_string();
        let top = if above.is_empty() { own } else { above.to_string() };
        flat(&d["children"], &top, out);
        out.push((d.clone(), top));
    }
}
/// The disk of the system, those the person has mounted, and those that could be.
fn disks() -> Vec<Value> {
    let list = capture(Command::new("lsblk").args(["-J", "-b", "-o", "PATH,TYPE,SIZE,RM,HOTPLUG,FSTYPE,LABEL,PARTLABEL,PARTTYPENAME,MOUNTPOINTS,MODEL,TRAN"]), Duration::from_secs(6)).and_then(|o| serde_json::from_slice::<Value>(&o.1).ok()).unwrap_or_default();
    let (mut all, mut out, mut seen) = (Vec::new(), Vec::new(), HashSet::new());
    flat(&list["blockdevices"], "", &mut all);
    let open = |p: &str| ["/run/media/", "/mnt", "/media/"].iter().any(|h| p.starts_with(h));
    for (d, top) in &all {
        let word = |k: &str| d[k].as_str().unwrap_or("");
        let (dev, fs) = (word("path"), word("fstype"));
        if fs.is_empty() || ["swap", "LVM2_member", "linux_raid_member", "crypto_LUKS", "zfs_member", "squashfs"].contains(&fs) || !seen.insert(dev.to_string()) { continue; }
        let at: Vec<&str> = d["mountpoints"].as_array().into_iter().flatten().filter_map(Value::as_str).collect();
        let root = at.contains(&"/");
        let path = if root { Some("/") } else { at.iter().copied().find(|p| open(p)) };
        let plug = d["hotplug"] == true || d["rm"] == true || word("tran") == "usb" || all.iter().any(|(x, _)| x["path"] == top.as_str() && (x["hotplug"] == true || x["tran"] == "usb"));
        let part = word("parttypename");
        // What the system keeps for itself is not a place to go.
        if path.is_none() && (!at.is_empty() || part.contains("EFI") || part.contains("reserved") || part.contains("recovery") || part.contains("BIOS") || word("type") == "loop") { continue; }
        let (size, free) = path.and_then(room).map_or((d["size"].as_u64().unwrap_or(0), None), |r| (r.0, Some(r.1)));
        let label = [word("label"), word("partlabel")].into_iter().find(|l| !l.is_empty() && *l != "Basic data partition").unwrap_or("");
        out.push(json!({ "dev": dev, "name": label, "size": size, "free": free, "path": path, "plug": plug && !root, "root": root, "kind": fs, "rom": word("type") == "rom" }));
    }
    // Without the list there is still the disk of the system.
    if !out.iter().any(|d| d["root"] == true) { let (size, free) = room("/").unwrap_or((0, 0)); out.push(json!({ "dev": "", "name": "", "size": size, "free": free, "path": "/", "plug": false, "root": true, "kind": "", "rom": false })); }
    out.sort_by_key(|d| (d["root"] != true, d["path"].is_null(), d["dev"].as_str().unwrap_or("").to_string()));
    out
}
fn udisks(args: &[&str]) -> Result<String, Value> {
    if !which("udisksctl") { return Err(json!({ "ok": false, "code": "noudisks" })); }
    // Long: it may be asking for the password.
    let (ok, o, e) = capture(Command::new("udisksctl").args(args).env("LC_ALL", "C.UTF-8"), Duration::from_secs(120)).unwrap_or_default();
    let said = String::from_utf8_lossy(if ok { &o } else { &e }).trim().to_string();
    if ok { return Ok(said); }
    let low = said.to_lowercase();
    let code = if low.contains("busy") { "busy" } else if low.contains("dismissed") || low.contains("authorized") { "denied" } else if low.contains("hibernat") || low.contains("unclean") || low.contains("dirty") { "asleep" } else { "other" };
    Err(json!({ "ok": false, "code": code, "error": said.rsplit(": ").next().unwrap_or("") }))
}
fn disk(op: &str, dev: &str) -> Value {
    let r = match op {
        "mount" => udisks(&["mount", "-b", dev]).map(|s| json!({ "ok": true, "path": s.split_once(" at ").map_or("", |p| p.1).trim_end_matches('.') })),
        "unmount" => udisks(&["unmount", "-b", dev]).map(|_| json!({ "ok": true })),
        // Everything of the same stick, and then its power.
        _ => {
            let list = capture(Command::new("lsblk").args(["-J", "-b", "-o", "PATH,TYPE,MOUNTPOINTS"]), Duration::from_secs(6)).and_then(|o| serde_json::from_slice::<Value>(&o.1).ok()).unwrap_or_default();
            let mut all = Vec::new();
            flat(&list["blockdevices"], "", &mut all);
            let top = all.iter().find(|(d, _)| d["path"] == dev).map_or(dev.to_string(), |d| d.1.clone());
            let held = all.iter().filter(|(d, t)| *t == top && d["mountpoints"].as_array().is_some_and(|m| m.iter().any(Value::is_string)));
            held.map(|(d, _)| udisks(&["unmount", "-b", d["path"].as_str().unwrap_or("")]).map(|_| ())).collect::<Result<(), _>>()
                .and_then(|_| if all.iter().any(|(d, _)| d["path"] == top.as_str() && d["type"] == "rom") { Ok(String::new()) } else { udisks(&["power-off", "-b", &top]) }).map(|_| json!({ "ok": true }))
        }
    };
    r.unwrap_or_else(|e| e)
}

pub fn run(args: &[OsString]) -> i32 {
    let words: Vec<String> = args.iter().map(|a| a.to_string_lossy().into_owned()).collect();
    let rest = words.get(1..).unwrap_or(&[]);
    let line = match words.first().map(String::as_str) {
        None => return serve(),
        Some("size") => return weigh(args[1..].iter().map(PathBuf::from).collect(), json!({})),
        // Only how many, for the picture of it in the dock.
        Some("trash") if !rest.is_empty() => json!(bins().iter().filter_map(|b| std::fs::read_dir(b.join("files")).ok()).map(Iterator::count).sum::<usize>()),
        Some("trash") => {
            let all: Vec<PathBuf> = bins().iter().flat_map(|b| std::fs::read_dir(b.join("files")).into_iter().flatten().map_while(Result::ok).map(|e| e.path()).collect::<Vec<_>>()).collect();
            let n = all.len();
            return weigh(all, json!({ "items": n }));
        }
        Some("find") if rest.len() >= 2 => return find(&rest[0], &rest[1], rest.len() > 2),
        // The folders inside one, for the address and the path at the top.
        Some("children") if !rest.is_empty() => {
            let w = Want { path: PathBuf::from(&rest[0]), hidden: rest.len() > 1, ..Default::default() };
            json!(listing(&w).map_or(Vec::new(), |l| l.0.into_iter().filter(Row::dir).map(|r| r.name).collect::<Vec<_>>()))
        }
        Some("list") if !rest.is_empty() => json!(listing(&Want { path: PathBuf::from(&rest[0]), hidden: true, ..Default::default() }).map_or(Vec::new(), |l| l.0.iter().map(Row::json).collect::<Vec<_>>())),
        Some("card") if !rest.is_empty() => card(&rest[0]),
        Some("programs") if !rest.is_empty() => programs(rest),
        Some("disks") => json!(disks()),
        Some(op @ ("mount" | "unmount" | "eject")) if rest.len() == 1 => disk(op, &rest[0]),
        _ => {
            eprintln!("folders [size <path>... | trash [count] | find <folder> <words> [hidden] | children <folder> [hidden] | list <folder> | card <path> | programs <path>... | disks | mount|unmount|eject <device>]");
            return 1;
        }
    };
    emit(&line);
    0
}

#[cfg(test)]
mod order {
    use super::*;
    #[test]
    fn counts_like_a_person() {
        let mut l = vec!["photo 10", "Photo 2", "éclair", "eclair 2", "zebra", "über", "photo 1"];
        l.sort_by_key(|n| key(n));
        assert_eq!(l, ["éclair", "eclair 2", "photo 1", "Photo 2", "photo 10", "über", "zebra"]);
        assert!(ending(".bashrc").is_empty() && ending("a.TAR") == "tar" && SHELVES[shelf("x.PNG")].0 == "images" && shelf("x") == SHELVES.len());
    }
    #[test]
    fn groups_keep_their_order() {
        let top = std::env::temp_dir().join(format!("skerry-list-{}", std::process::id()));
        std::fs::create_dir_all(top.join("z")).unwrap();
        for n in ["b.txt", "a.png", "c.mp3", ".hidden"] { std::fs::write(top.join(n), n).unwrap(); }
        let w = Want { path: top.clone(), group: "kind".into(), ..Default::default() };
        let (rows, parts) = listing(&w).ok().unwrap();
        assert_eq!(rows.iter().map(|r| r.name.as_str()).collect::<Vec<_>>(), ["z", "a.png", "b.txt", "c.mp3"]);
        assert_eq!(parts.iter().map(|p| p.0.as_str()).collect::<Vec<_>>(), ["folders", "images", "documents", "music"]);
        assert!(listing(&Want { path: top.join("nothing"), ..Default::default() }).is_err_and(|c| c == "missing"));
        let _ = std::fs::remove_dir_all(top);
    }
}
