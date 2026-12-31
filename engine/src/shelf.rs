//! The library and the themes that point to it.
//!
//! Everything that comes in is kept once, in ~/.local/share/skerry-wallpapers: a photograph, and for a video also loops/<same name>.mp4
//! beside it. Each theme gets a link in ~/.config/omarchy/backgrounds/<theme>, which Omarchy itself reads. library.json says where each
//! one came from, who made it and under which licence. Removing means the trash; what came with a theme is only hidden.
use crate::{Fail, Res, done, fail, look::{self, Look, Palette}, media, net, say};
use serde_json::{Map, Value, json};
use std::{
    collections::{HashMap, HashSet},
    env, fs,
    hash::{DefaultHasher, Hash, Hasher},
    io::{Read, Write},
    os::{fd::AsRawFd, unix::fs::{MetadataExt, symlink}},
    path::{Path, PathBuf},
    process::Command,
    sync::OnceLock,
    time::{Duration, SystemTime, UNIX_EPOCH},
};

pub const STILLS: &[&str] = &["jpg", "jpeg", "png", "webp", "bmp", "gif"];
pub const VIDEOS: &[&str] = &["mp4", "m4v", "mov", "webm", "mkv", "avi", "ogv", "ogg", "3gp"];
const OTHERS: &[&str] = &["heic", "heif", "avif", "tif", "tiff", "jxl"];
/// Below this the picture looks soft at its own size. Measured on the 32 scenes of our themes: it points out 2 of them as they are,
/// 22 of the same scenes blurred by an enlargement of two times and 31 by one of three.
pub const SOFT: f64 = 50.0;

// ---- places
fn var(k: &str, or: &str) -> PathBuf {
    env::var_os(k).filter(|v| !v.is_empty()).map_or_else(|| home().join(or), PathBuf::from)
}
pub fn home() -> PathBuf {
    env::var_os("HOME").map(PathBuf::from).unwrap_or_default()
}
pub fn config() -> PathBuf {
    var("XDG_CONFIG_HOME", ".config").join("omarchy")
}
pub fn cache() -> PathBuf {
    var("XDG_CACHE_HOME", ".cache").join("skerry/wallpapers")
}
pub fn library() -> PathBuf {
    var("XDG_DATA_HOME", ".local/share").join("skerry-wallpapers")
}
fn mine(theme: &str) -> PathBuf {
    config().join("backgrounds").join(theme)
}
fn current_dir() -> PathBuf {
    home().join(".local/state/omarchy/current")
}
fn remembered() -> PathBuf {
    home().join(".local/state/omarchy/theme-backgrounds")
}
fn theme_roots() -> [PathBuf; 2] {
    [config().join("themes"), env::var_os("OMARCHY_PATH").map_or_else(|| PathBuf::from("/usr/share/omarchy"), PathBuf::from).join("themes")]
}
fn ext(p: &Path) -> String {
    p.extension().and_then(|e| e.to_str()).unwrap_or("").to_lowercase()
}
fn stem(p: &Path) -> String {
    p.file_stem().unwrap_or_default().to_string_lossy().into_owned()
}
fn name_of(p: &Path) -> String {
    p.file_name().unwrap_or_default().to_string_lossy().into_owned()
}
fn text(p: impl AsRef<Path>) -> String {
    fs::read_to_string(p).unwrap_or_default().trim().to_string()
}
fn put(p: &Path, s: &str) -> Res<()> {
    fs::create_dir_all(p.parent().unwrap())?;
    let new = p.with_file_name(format!(".{}-{}", std::process::id(), name_of(p)));
    fs::write(&new, s)?;
    Ok(fs::rename(new, p)?)
}
/// A name for what was worked out from a file, while the file stays the same.
pub fn mark(p: &Path) -> String {
    let mut h = DefaultHasher::new();
    let m = fs::metadata(p);
    (fs::canonicalize(p).unwrap_or(p.into()), m.as_ref().map_or(0, |m| m.len()), m.map_or(0, |m| m.mtime_nsec() + m.mtime())).hash(&mut h);
    format!("{:016x}", h.finish())
}
/// The screens that are on.
pub fn screens() -> &'static [(u32, u32)] {
    static ALL: OnceLock<Vec<(u32, u32)>> = OnceLock::new();
    ALL.get_or_init(|| {
        let mut c = media::tool("hyprctl");
        c.args(["monitors", "-j"]);
        media::output(c, 2).and_then(|o| serde_json::from_slice::<Vec<Value>>(&o).ok()).unwrap_or_default().iter().filter_map(|m| {
            let (w, h) = (m["width"].as_u64()? as u32, m["height"].as_u64()? as u32);
            Some(if m["transform"].as_u64().unwrap_or(0) % 2 == 1 { (h, w) } else { (w, h) })
        }).collect()
    })
}
/// How many times it has to be enlarged to cover the screen that asks the most.
pub fn grow(w: f64, h: f64) -> f64 {
    if w < 1.0 || h < 1.0 {
        return 1.0;
    }
    (screens().iter().map(|(a, b)| (*a as f64 / w).max(*b as f64 / h)).fold(0.0, f64::max) * 100.0).round() / 100.0
}

// ---- themes
pub fn current() -> String {
    text(current_dir().join("theme.name"))
}
fn colours(theme: &str) -> HashMap<String, String> {
    let file = theme_roots().iter().map(|r| r.join(theme).join("colors.toml")).find(|f| f.is_file()).unwrap_or_default();
    text(file).lines().filter_map(|l| {
        let (k, v) = l.split_once('=')?;
        Some((k.trim().to_string(), v.trim().trim_matches('"').to_string()))
    }).collect()
}
pub fn palette(theme: &str) -> Option<Palette> {
    let c = colours(theme);
    Some(Palette { back: look::hex(c.get("background")?)?, accent: look::hex(c.get("accent")?)? })
}
fn theme_ids() -> Vec<String> {
    let mut all: Vec<String> = theme_roots().iter().filter_map(|r| fs::read_dir(r).ok()).flatten().flatten().map(|e| e.file_name().to_string_lossy().into_owned()).filter(|t| theme_roots().iter().any(|r| r.join(t).join("colors.toml").is_file())).collect();
    all.sort();
    all.dedup();
    all
}
pub fn themes() -> Res<()> {
    let all: Vec<Value> = theme_ids().iter().map(|t| {
        let c = colours(t);
        let get = |k: &str, or: &str| c.get(k).cloned().unwrap_or(or.into());
        json!({ "id": t, "name": title(t), "ours": t.starts_with("skerry-"), "back": get("background", "#202020"), "accent": get("accent", "#888888") })
    }).collect();
    say(json!({ "current": current(), "themes": all }));
    Ok(())
}

// ---- names
/// A file name as a person would write it: "1-mountain-range" is "Mountain range".
pub fn pretty(s: &str) -> String {
    let cut = s.trim_start_matches(|c: char| c.is_ascii_digit());
    let base = if cut.len() < s.len() && cut.starts_with(['-', '_', ' ']) { cut } else { s };
    let t = base.replace(['-', '_'], " ").split_whitespace().collect::<Vec<_>>().join(" ");
    let mut c = t.chars();
    c.next().map_or(s.into(), |f| f.to_uppercase().chain(c).collect())
}
fn title(theme: &str) -> String {
    theme.split('-').map(pretty).collect::<Vec<_>>().join(" ")
}
/// Without what breaks an address or a line of text.
pub fn clean(s: &str) -> String {
    let t: String = s.chars().map(|c| if c.is_control() || "/\\#%?\"'*<>|:$`".contains(c) { ' ' } else { c }).collect();
    let t = t.split_whitespace().collect::<Vec<_>>().join(" ");
    t.trim_matches(['.', ' ', '-']).chars().take(70).collect::<String>().trim().to_string()
}
/// A name taken by neither a photograph nor a video.
fn free(dir: &Path, want: &str) -> String {
    let taken: HashSet<String> = [dir.to_path_buf(), dir.join("loops")].iter().filter_map(|d| fs::read_dir(d).ok()).flatten().flatten().map(|e| stem(&e.path()).to_lowercase()).collect();
    let want = if want.is_empty() { "paper" } else { want };
    (1..).map(|n| if n == 1 { want.to_string() } else { format!("{want} ({n})") }).find(|s| !taken.contains(&s.to_lowercase())).unwrap()
}

// ---- what is known about each one
struct Shelf {
    v: Value,
    _lock: Option<fs::File>,
}
fn lock(name: &str, wait: bool) -> Res<Option<fs::File>> {
    fs::create_dir_all(library())?;
    let f = fs::OpenOptions::new().create(true).truncate(false).write(true).open(library().join(name))?;
    let how = libc::LOCK_EX | if wait { 0 } else { libc::LOCK_NB };
    Ok((unsafe { libc::flock(f.as_raw_fd(), how) } == 0).then_some(f))
}
impl Shelf {
    fn read() -> Shelf {
        let mut v = serde_json::from_str(&text(library().join("library.json"))).unwrap_or(json!({}));
        for k in ["items", "themes", "gone"] {
            if !v[k].is_object() {
                v[k] = json!({});
            }
        }
        Shelf { v, _lock: None }
    }
    /// To change it, one at a time.
    fn edit() -> Res<Shelf> {
        let l = lock(".lock", true)?;
        Ok(Shelf { _lock: l, ..Shelf::read() })
    }
    fn save(&self) -> Res<()> {
        put(&library().join("library.json"), &(serde_json::to_string_pretty(&self.v).unwrap() + "\n"))
    }
    fn items(&self) -> &Map<String, Value> {
        self.v["items"].as_object().unwrap()
    }
    fn list(&self, theme: &str, what: &str) -> Vec<String> {
        self.v["themes"][theme][what].as_array().map(|a| a.iter().filter_map(|x| x.as_str().map(String::from)).collect()).unwrap_or_default()
    }
}
fn wants(item: &Value, theme: &str) -> bool {
    let has = |k: &str| item[k].as_array().is_some_and(|a| a.iter().any(|t| t == theme));
    if item["everywhere"] == true { !has("except") } else { has("themes") }
}

/// Each theme's folder holds a link for each one meant for it, and nothing that points to what is gone.
fn link(s: &Shelf) -> Res<()> {
    let lib = library();
    for t in theme_ids() {
        let d = mine(&t);
        let wanted: Vec<(&str, bool)> = s.items().values().filter(|i| wants(i, &t)).filter_map(|i| Some((i["file"].as_str()?, i["video"] == true))).collect();
        let ours = |p: &Path| fs::read_link(p).ok().filter(|to| to.starts_with(&lib));
        let mut here: HashMap<String, String> = HashMap::new();
        for e in fs::read_dir(&d).into_iter().flatten().flatten() {
            if let Some(to) = ours(&e.path()) {
                let f = name_of(&to);
                if to.exists() && wanted.iter().any(|w| w.0 == f) && !here.contains_key(&f) {
                    here.insert(f, stem(&e.path()));
                } else {
                    fs::remove_file(e.path())?;
                }
            }
        }
        for e in fs::read_dir(d.join("loops")).into_iter().flatten().flatten() {
            if let Some(to) = ours(&e.path())
                && !(to.exists() && here.iter().any(|(f, l)| stem(Path::new(f)) == stem(&to) && *l == stem(&e.path())))
            {
                fs::remove_file(e.path())?;
            }
        }
        for (f, video) in wanted {
            let from = lib.join(f);
            if !from.is_file() {
                continue;
            }
            let at = match here.get(f) {
                Some(l) => l.clone(),
                None => {
                    fs::create_dir_all(&d)?;
                    let l = free(&d, &stem(&from));
                    symlink(&from, d.join(format!("{l}.{}", from.extension().unwrap_or_default().to_string_lossy())))?;
                    l
                }
            };
            let turn = d.join("loops").join(format!("{at}.mp4"));
            if video && fs::symlink_metadata(&turn).is_err() {
                fs::create_dir_all(d.join("loops"))?;
                symlink(lib.join("loops").join(format!("{}.mp4", stem(&from))), turn)?;
            }
        }
    }
    Ok(())
}

// ---- what a place shows
#[derive(Clone)]
pub struct Entry {
    pub key: String,
    pub path: PathBuf,
    pub video: Option<PathBuf>,
}
fn pictures(d: &Path) -> Vec<PathBuf> {
    let mut all: Vec<PathBuf> = fs::read_dir(d).into_iter().flatten().flatten().map(|e| e.path()).filter(|p| (STILLS.contains(&ext(p).as_str()) || VIDEOS.contains(&ext(p).as_str())) && !name_of(p).starts_with('.') && p.is_file()).collect();
    all.sort();
    all
}
fn turn_of(p: &Path) -> Option<PathBuf> {
    if VIDEOS.contains(&ext(p).as_str()) {
        return Some(p.into());
    }
    Some(p.parent()?.join("loops").join(format!("{}.mp4", stem(p)))).filter(|v| v.is_file())
}
fn entries(s: &Shelf, place: &str) -> Vec<Entry> {
    let mut all: Vec<Entry> = vec![];
    if place == "library" {
        let mut items: Vec<_> = s.items().iter().collect();
        items.sort_by_key(|(_, i)| std::cmp::Reverse(i["added"].as_u64()));
        for (id, i) in items {
            let path = library().join(i["file"].as_str().unwrap_or("?"));
            all.push(Entry { key: format!("a:{id}"), video: turn_of(&path), path });
        }
        return all;
    }
    let ids: HashMap<&str, &String> = s.items().iter().filter_map(|(id, i)| Some((i["file"].as_str()?, id))).collect();
    for p in pictures(&mine(place)) {
        let kept = fs::read_link(&p).ok().filter(|t| t.starts_with(library())).and_then(|t| ids.get(name_of(&t).as_str()).copied());
        all.push(Entry { key: kept.map_or_else(|| format!("s:{}", name_of(&p)), |id| format!("a:{id}")), video: turn_of(&p), path: p });
    }
    let own: Vec<PathBuf> = if place == current() { vec![current_dir().join("theme/backgrounds")] } else { theme_roots().iter().map(|r| r.join(place).join("backgrounds")).collect() };
    let mut seen = HashSet::new();
    for p in own.iter().flat_map(|d| pictures(d)) {
        if seen.insert(name_of(&p)) {
            all.push(Entry { key: format!("t:{}", name_of(&p)), video: turn_of(&p), path: p });
        }
    }
    let saved: HashMap<String, usize> = s.list(place, "order").into_iter().enumerate().map(|(i, k)| (k, i + 1)).collect();
    if !saved.is_empty() {
        // What is new comes first when the user put it there and last when the theme brought it.
        all.sort_by_key(|e| saved.get(&e.key).copied().unwrap_or(if e.key.starts_with("t:") { usize::MAX } else { 0 }));
    }
    all
}
fn find(s: &Shelf, place: &str, key: &str) -> Res<Entry> {
    entries(s, place).into_iter().find(|e| e.key == key).ok_or(Fail("gone", key.into()))
}
fn used() -> PathBuf {
    let now = fs::canonicalize(current_dir().join("background")).unwrap_or_default();
    // A lighter form made for this computer (`skerry level`) counts as the picture it came from.
    let forms = home().join(".local/state/skerry/paper");
    let from = now.strip_prefix(&forms).ok().and_then(|r| {
        let mut parts = r.components();
        fs::read_to_string(forms.join(parts.next()?).join(parts.next()?).join("from")).ok()
    });
    from.and_then(|t| fs::canonicalize(t.trim_end()).ok()).unwrap_or(now)
}
fn is_used(e: &Entry, now: &Path) -> bool {
    [Some(&e.path), e.video.as_ref()].into_iter().flatten().any(|p| fs::canonicalize(p).is_ok_and(|p| p == now))
}

/// Size, rate and length of what is not in the library, remembered while the file stays the same.
fn facts(all: &[&Entry]) -> HashMap<String, Value> {
    let at = cache().join("measures.json");
    let old: Map<String, Value> = serde_json::from_str(&text(&at)).unwrap_or_default();
    let mut out: HashMap<String, Value> = HashMap::new();
    let mut new: Vec<(&Entry, String)> = vec![];
    for e in all {
        let k = mark(e.video.as_ref().unwrap_or(&e.path));
        match old.get(&k) {
            Some(v) => drop(out.insert(e.key.clone(), v.clone())),
            None => new.push((e, k)),
        }
    }
    if new.is_empty() {
        return out;
    }
    let made: Vec<(String, String, Value)> = std::thread::scope(|t| {
        let jobs: Vec<_> = new.chunks(new.len().div_ceil(4)).map(|part| t.spawn(move || part.iter().map(|(e, k)| {
            let f = e.video.as_ref().unwrap_or(&e.path);
            let bytes = fs::metadata(f).map_or(0, |m| m.len()) + if f != &e.path { fs::metadata(&e.path).map_or(0, |m| m.len()) } else { 0 };
            let v = if e.video.is_some() {
                media::probe(f).map_or(json!({ "w": 0, "h": 0, "bytes": bytes }), |m| json!({ "w": m.w, "h": m.h, "fps": (m.rate() * 100.0).round() / 100.0, "length": (m.length * 100.0).round() / 100.0, "bytes": bytes }))
            } else {
                let (w, h) = image::ImageReader::open(f).and_then(|r| r.with_guessed_format()).ok().and_then(|r| r.into_dimensions().ok()).unwrap_or((0, 0));
                json!({ "w": w, "h": h, "bytes": bytes })
            };
            (e.key.clone(), k.clone(), v)
        }).collect::<Vec<_>>())).collect();
        jobs.into_iter().filter_map(|j| j.join().ok()).flatten().collect()
    });
    let mut all = if old.len() > 2000 { Map::new() } else { old };
    for (key, k, v) in made {
        all.insert(k, v.clone());
        out.insert(key, v);
    }
    let _ = put(&at, &Value::Object(all).to_string());
    out
}

/// Who made a picture or a video that came with a theme: credits.json beside its "backgrounds", by file name.
fn credit(p: &Path) -> Value {
    let known: Value = p.parent().and_then(Path::parent).and_then(|d| serde_json::from_str(&text(d.join("credits.json"))).ok()).unwrap_or_default();
    known[stem(p)].clone()
}

pub fn list(place: &str) -> Res<()> {
    let s = Shelf::read();
    if place != "library" && !theme_ids().iter().any(|t| t == place) {
        return fail("gone");
    }
    link(&s)?;
    let all = entries(&s, place);
    let outside: Vec<&Entry> = all.iter().filter(|e| !e.key.starts_with("a:")).collect();
    let measured = facts(&outside);
    let (now, hidden) = (used(), s.list(place, "hidden"));
    let items: Vec<Value> = all.iter().map(|e| {
        let item = e.key.strip_prefix("a:").map_or(&Value::Null, |id| &s.v["items"][id]);
        let f = if item.is_null() { measured.get(&e.key).unwrap_or(&Value::Null) } else { &item["facts"] };
        let (w, h) = (f["w"].as_f64().unwrap_or(0.0), f["h"].as_f64().unwrap_or(0.0));
        let only_video = e.video.as_ref() == Some(&e.path);
        json!({
            "key": e.key, "path": e.path, "video": e.video, "name": item["name"].as_str().map_or_else(|| pretty(&stem(&e.path)), String::from),
            "face": if only_video { media::poster(&e.path, &mark(&e.path), 960) } else { Some(e.path.clone()) }, "stamp": fs::metadata(&e.path).map_or(0, |m| m.mtime()),
            "w": w, "h": h, "fps": f["fps"], "length": f["length"].as_f64().unwrap_or(0.0), "bytes": f["bytes"], "seam": f["seam"], "faded": f["faded"],
            "soft": f["detail"].as_f64().is_some_and(|d| d < SOFT), "grow": grow(w, h), "used": is_used(e, &now), "hidden": hidden.contains(&e.key),
            "origin": if item.is_null() { credit(&e.path) } else { item["origin"].clone() }, "everywhere": item["everywhere"] == true, "themes": item["themes"], "except": item["except"], "added": item["added"],
        })
    }).collect();
    let bytes: u64 = s.items().values().filter_map(|i| i["facts"]["bytes"].as_u64()).sum();
    say(json!({ "place": place, "items": items, "bytes": bytes, "count": s.items().len(), "screen": screens().iter().max_by_key(|s| s.0 * s.1) }));
    Ok(())
}
/// What `skerry paper` goes through, in order: the paths of the theme in use, each ended by NUL.
pub fn queue() -> Res<()> {
    let s = Shelf::read();
    let t = current();
    let hidden = s.list(&t, "hidden");
    let mut o = std::io::stdout().lock();
    for e in entries(&s, &t).iter().filter(|e| !hidden.contains(&e.key)) {
        o.write_all(e.path.as_os_str().as_encoded_bytes())?;
        o.write_all(b"\0")?;
    }
    Ok(())
}

// ---- coming in
struct Desk(PathBuf);
impl Desk {
    fn new() -> Res<Desk> {
        sweep();
        let d = library().join(format!(".preparo-{}", std::process::id()));
        fs::create_dir_all(&d)?;
        Ok(Desk(d))
    }
}
impl Drop for Desk {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}
/// What was left half way by one that was stopped.
pub fn sweep() {
    for e in fs::read_dir(library()).into_iter().flatten().flatten() {
        if let Some(pid) = e.file_name().to_string_lossy().strip_prefix(".preparo-").and_then(|p| p.parse::<i32>().ok())
            && unsafe { libc::kill(pid, 0) } != 0
        {
            let _ = fs::remove_dir_all(e.path());
        }
    }
}
/// One conversion at a time, however many windows ask.
fn turn() -> Res<Option<fs::File>> {
    match lock(".turn", false)? {
        Some(l) => Ok(Some(l)),
        None => {
            say(json!({ "stage": "queue", "done": 0 }));
            lock(".turn", true)
        }
    }
}
fn now() -> Duration {
    SystemTime::now().duration_since(UNIX_EPOCH).unwrap_or_default()
}

fn keep(place: &str, name: &str, still: &Path, video: Option<&Path>, facts: Value, origin: Value, words: &str, remark: &str) -> Res<()> {
    let lib = library();
    fs::create_dir_all(lib.join("loops"))?;
    let seen = Look::of(still).map(|l| l.json());
    let mut s = Shelf::edit()?;
    let file = free(&lib, &clean(name));
    if let Some(v) = video {
        fs::rename(v, lib.join("loops").join(format!("{file}.mp4")))?;
    }
    let file = format!("{file}.{}", ext(still));
    fs::rename(still, lib.join(&file))?;
    let id = format!("{:x}", now().as_micros());
    let key = format!("a:{id}");
    let themes: Vec<&str> = if place == "library" || place == "all" { vec![] } else { vec![place] };
    let before: Vec<String> = if themes.is_empty() { vec![] } else { entries(&s, place).into_iter().map(|e| e.key).collect() };
    s.v["items"][&id] = json!({ "name": pretty(&clean(name)), "file": file, "video": video.is_some(), "added": now().as_secs(), "everywhere": place == "all", "themes": themes, "origin": origin, "words": words, "facts": facts, "look": seen });
    if !themes.is_empty() {
        s.v["themes"][place]["order"] = std::iter::once(key.clone()).chain(before).collect();
    }
    s.save()?;
    link(&s)?;
    say(json!({ "ok": true, "key": key, "remark": remark, "facts": facts, "grow": grow(facts["w"].as_f64().unwrap_or(0.0), facts["h"].as_f64().unwrap_or(0.0)), "soft": facts["detail"].as_f64().is_some_and(|d| d < SOFT), "undo": ["delete", key] }));
    Ok(())
}
fn known(place: &str) -> Res<()> {
    if place == "library" || place == "all" || theme_ids().iter().any(|t| t == place) { Ok(()) } else { fail("gone") }
}

pub fn import(place: &str, file: &str) -> Res<()> {
    known(place)?;
    let p = PathBuf::from(file);
    let e = ext(&p);
    if !p.is_file() {
        return fail("gone");
    }
    if ![STILLS, VIDEOS, OTHERS].iter().any(|k| k.contains(&e.as_str())) {
        return fail("kind");
    }
    media::quietly();
    let _turn = turn()?;
    let desk = Desk::new()?;
    let name = stem(&p);
    let origin = json!({ "source": "file", "path": p });
    if VIDEOS.contains(&e.as_str()) || e == "gif" && media::probe(&p).is_ok_and(|m| m.length >= 0.4) {
        let m = media::prepare(&p, &desk.0, false)?;
        return keep(place, &name, &m.still, Some(&m.video), m.facts, origin, &name, m.remark);
    }
    say(json!({ "stage": "measure", "done": 0 }));
    let (at, im) = photograph(&p, &e, &desk.0)?;
    let facts = json!({ "w": im.width(), "h": im.height(), "bytes": fs::metadata(&at)?.len(), "detail": look::detail_of(&im).round() as u32 });
    keep(place, &name, &at, None, facts, origin, &name, "")
}
/// A photograph goes in as it is, unless a telephone saved it lying down or the desktop does not open its format.
fn photograph(p: &Path, e: &str, desk: &Path) -> Res<(PathBuf, image::DynamicImage)> {
    use image::{ImageDecoder, metadata::Orientation};
    if OTHERS.contains(&e) {
        let at = desk.join("f.jpg");
        let mut c = media::tool("magick");
        let mut from = p.as_os_str().to_owned();
        from.push("[0]");
        c.args(["-limit", "memory", "2GiB", "-limit", "time", "60"]).arg(from).args(["-auto-orient", "-quality", "95"]).arg(&at);
        media::output(c, 70).ok_or(Fail("read", String::new()))?;
        let im = look::open(&at).ok_or(Fail("read", String::new()))?;
        return Ok((at, im));
    }
    let how = image::ImageReader::open(p)?.with_guessed_format()?.into_decoder().map_err(|e| Fail("read", e.to_string()))?.orientation().unwrap_or(Orientation::NoTransforms);
    let mut im = look::open(p).ok_or(Fail("read", String::new()))?;
    if how == Orientation::NoTransforms {
        let at = desk.join(format!("f.{e}"));
        fs::copy(p, &at)?;
        return Ok((at, im));
    }
    im.apply_orientation(how);
    let at = desk.join("f.jpg");
    let mut out = std::io::BufWriter::new(fs::File::create(&at)?);
    image::codecs::jpeg::JpegEncoder::new_with_quality(&mut out, 95).encode_image(&im.to_rgb8()).map_err(|e| Fail("other", e.to_string()))?;
    out.flush()?;
    Ok((at, im))
}

/// One that a search found: brought here, cut to its best part and made for these screens.
pub fn fetch(place: &str, r: Value) -> Res<()> {
    known(place)?;
    media::quietly();
    let _turn = turn()?;
    let desk = Desk::new()?;
    let raw = desk.0.join("fetched");
    net::download(&r, &raw)?;
    let m = media::prepare(&raw, &desk.0, true)?;
    let _ = fs::remove_file(&raw);
    let get = |k: &str| r[k].as_str().unwrap_or("").to_string();
    let origin = json!({ "source": get("source"), "title": get("title"), "author": get("author"), "license": get("license"), "license_url": get("license_url"), "page": get("page"), "id": get("id") });
    let words = format!("{} {}", get("title"), get("words"));
    keep(place, &get("title"), &m.still, Some(&m.video), m.facts, origin, &words, m.remark)
}

// ---- for the search
/// The words and the look of one of them, to find others like it.
pub fn portrait(place: &str, key: &str) -> Res<(String, Look)> {
    let s = Shelf::read();
    let e = find(&s, place, key)?;
    let item = key.strip_prefix("a:").map_or(&Value::Null, |id| &s.v["items"][id]);
    let words = format!("{} {}", item["name"].as_str().map_or_else(|| pretty(&stem(&e.path)), String::from), item["words"].as_str().unwrap_or(""));
    let face = if e.video.as_ref() == Some(&e.path) { media::poster(&e.path, &mark(&e.path), 960).unwrap_or_default() } else { e.path };
    let l = Look::read(&item["look"]).or_else(|| Look::of(&face)).ok_or(Fail("read", String::new()))?;
    Ok((words, l))
}
/// What came from a source is not offered again.
pub fn already() -> HashSet<String> {
    Shelf::read().items().values().map(|i| format!("{}:{}", i["origin"]["source"].as_str().unwrap_or(""), i["origin"]["id"].as_str().unwrap_or(""))).collect()
}

// ---- going out
/// The one on the screen leaves it before it goes.
fn give_way(s: &Shelf, e: &Entry) -> Res<()> {
    if !is_used(e, &used()) {
        return Ok(());
    }
    let t = current();
    let hidden = s.list(&t, "hidden");
    let me = fs::canonicalize(&e.path)?;
    let Some(next) = entries(s, &t).into_iter().find(|o| !hidden.contains(&o.key) && fs::canonicalize(&o.path).is_ok_and(|p| p != me)) else { return fail("last") };
    let _ = Command::new(home().join(".local/bin/skerry")).arg("paper").arg(&next.path).output();
    for _ in 0..80 {
        if !is_used(e, &used()) {
            return Ok(());
        }
        std::thread::sleep(Duration::from_millis(100));
    }
    fail("last")
}
/// The day and the hour, as the trash writes them.
fn stamp() -> String {
    let t = now().as_secs() as libc::time_t;
    let mut d: libc::tm = unsafe { std::mem::zeroed() };
    unsafe { libc::localtime_r(&t, &mut d) };
    format!("{:04}-{:02}-{:02}T{:02}:{:02}:{:02}", d.tm_year + 1900, d.tm_mon + 1, d.tm_mday, d.tm_hour, d.tm_min, d.tm_sec)
}
/// The desktop's own trash, by its rules: a note of where the file was, written first, and then the file itself.
fn bin(p: &Path) -> std::io::Result<()> {
    let at = var("XDG_DATA_HOME", ".local/share").join("Trash");
    for d in ["files", "info"] {
        fs::create_dir_all(at.join(d))?;
    }
    let (name, tail) = (stem(p), p.extension().map(|e| format!(".{}", e.to_string_lossy())).unwrap_or_default());
    let mut n = 1;
    let (note, to) = loop {
        let f = if n == 1 { format!("{name}{tail}") } else { format!("{name}.{n}{tail}") };
        let to = at.join("files").join(&f);
        let note = at.join("info").join(format!("{f}.trashinfo"));
        if fs::symlink_metadata(&to).is_err() && fs::OpenOptions::new().write(true).create_new(true).open(&note).is_ok() {
            break (note, to);
        }
        n += 1;
        if n > 10_000 {
            return Err(std::io::ErrorKind::AlreadyExists.into());
        }
    };
    let path: String = p.as_os_str().as_encoded_bytes().iter().map(|b| if b.is_ascii_alphanumeric() || b"/-_.~".contains(b) { (*b as char).to_string() } else { format!("%{b:02X}") }).collect();
    let r = fs::write(&note, format!("[Trash Info]\nPath={path}\nDeletionDate={}\n", stamp())).and_then(|_| fs::rename(p, to));
    if r.is_err() {
        let _ = fs::remove_file(note);
    }
    r
}
fn trash(all: &[&Path]) -> Res<()> {
    for p in all {
        // Another disk has a trash of its own, which the desktop knows how to find.
        if bin(p).is_ok() {
            continue;
        }
        let o = Command::new("gio").args(["trash", "--"]).arg(p).output()?;
        if !o.status.success() {
            return Err(Fail("trash", String::from_utf8_lossy(&o.stderr).into()));
        }
    }
    Ok(())
}
fn untrash(p: &Path) -> Res<()> {
    let info = var("XDG_DATA_HOME", ".local/share").join("Trash/info");
    let mut best: Option<(String, PathBuf)> = None;
    for e in fs::read_dir(&info)?.flatten() {
        let t = text(e.path());
        let get = |k: &str| t.lines().find_map(|l| l.strip_prefix(k)).unwrap_or("").to_string();
        if Path::new(&unescape(&get("Path="))) == p && best.as_ref().is_none_or(|b| get("DeletionDate=") >= b.0) {
            best = Some((get("DeletionDate="), e.path()));
        }
    }
    let (_, at) = best.ok_or(Fail("gone", name_of(p)))?;
    if fs::symlink_metadata(p).is_ok() {
        return Err(Fail("taken", name_of(p)));
    }
    fs::rename(info.parent().unwrap().join("files").join(stem(&at)), p)?;
    Ok(fs::remove_file(at)?)
}
fn unescape(s: &str) -> String {
    let b = s.as_bytes();
    let (mut o, mut i) = (vec![], 0);
    while i < b.len() {
        match (b[i] == b'%').then(|| s.get(i + 1..i + 3).and_then(|h| u8::from_str_radix(h, 16).ok())).flatten() {
            Some(v) => (o.push(v), i += 3).1,
            None => (o.push(b[i]), i += 1).1,
        }
    }
    String::from_utf8_lossy(&o).into_owned()
}

pub fn remove(place: &str, key: &str) -> Res<()> {
    let (kind, rest) = key.split_once(':').unwrap_or(("", ""));
    if place == "library" {
        return erase(key);
    }
    let mut s = Shelf::edit()?;
    let e = find(&s, place, key)?;
    match kind {
        "t" => {
            drop(s);
            hide(place, key, true)
        }
        "a" => {
            if place == current() {
                give_way(&s, &e)?;
            }
            let i = &mut s.v["items"][rest];
            let before = json!({ "everywhere": i["everywhere"], "themes": i["themes"], "except": i["except"] }).to_string();
            if i["everywhere"] == true {
                let mut all = i["except"].as_array().cloned().unwrap_or_default();
                all.push(json!(place));
                i["except"] = json!(all);
            } else {
                i["themes"] = i["themes"].as_array().map(|a| a.iter().filter(|t| *t != place).cloned().collect()).unwrap_or(json!([]));
            }
            s.save()?;
            link(&s)?;
            say(json!({ "ok": true, "what": "theme", "undo": ["in", key, before] }));
            Ok(())
        }
        _ => {
            give_way(&s, &e)?;
            let mut all = vec![e.path.as_path()];
            all.extend(e.video.as_deref().filter(|v| *v != e.path));
            trash(&all)?;
            say(json!({ "ok": true, "what": "trash", "undo": std::iter::once("back".to_string()).chain(all.iter().map(|p| p.to_string_lossy().into_owned())).collect::<Vec<_>>() }));
            Ok(())
        }
    }
}
/// Off the computer, to the trash, and out of every theme.
pub fn erase(key: &str) -> Res<()> {
    let mut s = Shelf::edit()?;
    let e = find(&s, "library", key)?;
    let id = &key[2..];
    give_way(&s, &e)?;
    let mut all = vec![e.path.as_path()];
    all.extend(e.video.as_deref());
    trash(&all)?;
    let item = s.v["items"].as_object_mut().unwrap().shift_remove(id).unwrap_or_default();
    s.v["gone"][id] = item;
    // What is needed to bring one back is kept for the last fifty.
    let gone = s.v["gone"].as_object_mut().unwrap();
    for k in gone.keys().take(gone.len().saturating_sub(50)).cloned().collect::<Vec<_>>() {
        gone.shift_remove(&k);
    }
    s.save()?;
    link(&s)?;
    say(json!({ "ok": true, "what": "trash", "undo": ["back", key] }));
    Ok(())
}
pub fn back(all: &[&str]) -> Res<()> {
    let mut s = Shelf::edit()?;
    for k in all {
        let Some(id) = k.strip_prefix("a:") else {
            untrash(Path::new(k))?;
            continue;
        };
        let item = s.v["gone"][id].clone();
        let file = library().join(item["file"].as_str().ok_or(Fail("gone", id.into()))?);
        untrash(&file)?;
        if item["video"] == true {
            untrash(&library().join("loops").join(format!("{}.mp4", stem(&file))))?;
        }
        s.v["gone"].as_object_mut().unwrap().shift_remove(id);
        s.v["items"][id] = item;
    }
    s.save()?;
    link(&s)?;
    done(json!([]))
}

// ---- arranging
pub fn hide(theme: &str, key: &str, on: bool) -> Res<()> {
    let mut s = Shelf::edit()?;
    if on && theme == current() {
        give_way(&s, &find(&s, theme, key)?)?;
    }
    let mut all = s.list(theme, "hidden");
    all.retain(|k| k != key);
    if on {
        all.push(key.into());
    }
    s.v["themes"][theme]["hidden"] = json!(all);
    s.save()?;
    say(json!({ "ok": true, "what": if on { "hidden" } else { "" }, "undo": [if on { "show" } else { "hide" }, theme, key] }));
    Ok(())
}
pub fn order(theme: &str, keys: &[&str]) -> Res<()> {
    let mut s = Shelf::edit()?;
    let before: Vec<String> = ["order".to_string(), theme.to_string()].into_iter().chain(entries(&s, theme).into_iter().map(|e| e.key)).collect();
    s.v["themes"][theme]["order"] = json!(keys);
    s.save()?;
    done(json!(before))
}
/// In which themes one of the library appears: {"everywhere", "themes", "except"}.
pub fn put_in(key: &str, how: &str) -> Res<()> {
    let how: Value = serde_json::from_str(how).map_err(|e| Fail("other", e.to_string()))?;
    let mut s = Shelf::edit()?;
    let e = find(&s, "library", key)?;
    let id = &key[2..];
    let before = { let i = &s.v["items"][id]; json!({ "everywhere": i["everywhere"], "themes": i["themes"], "except": i["except"] }).to_string() };
    let list = |k: &str| how[k].as_array().map(|a| a.iter().filter(|t| t.is_string()).cloned().collect::<Vec<_>>()).unwrap_or_default();
    let mut next = s.v["items"][id].clone();
    next["everywhere"] = json!(how["everywhere"] == true);
    next["themes"] = json!(list("themes"));
    next["except"] = json!(list("except"));
    if wants(&s.v["items"][id], &current()) && !wants(&next, &current()) {
        give_way(&s, &e)?;
    }
    s.v["items"][id] = next;
    s.save()?;
    link(&s)?;
    done(json!(["in", key, before]))
}
pub fn rename(key: &str, name: &str) -> Res<()> {
    let mut s = Shelf::edit()?;
    let e = find(&s, "library", key)?;
    let id = &key[2..];
    let name = clean(name);
    if name.is_empty() {
        return fail("name");
    }
    let old = s.v["items"][id]["name"].as_str().unwrap_or("").to_string();
    if name == old {
        return done(json!([]));
    }
    let on = is_used(&e, &used()).then(|| fs::canonicalize(current_dir().join("background")).unwrap_or_default());
    // Only the letters changed size: the file keeps its name.
    let new = if name.to_lowercase() == stem(&e.path).to_lowercase() { stem(&e.path) } else { free(&library(), &name) };
    let still = library().join(format!("{new}.{}", ext(&e.path)));
    fs::rename(&e.path, &still)?;
    let video = e.video.as_ref().map(|_| library().join("loops").join(format!("{new}.mp4")));
    if let (Some(a), Some(b)) = (&e.video, &video) {
        fs::rename(a, b)?;
    }
    // The desktop, and what each theme opens with, follow the file.
    if let Some(on) = on {
        let l = current_dir().join(format!(".paper-{}", std::process::id()));
        symlink(video.as_ref().filter(|_| on == e.video.clone().unwrap_or_default()).unwrap_or(&still), &l)?;
        fs::rename(l, current_dir().join("background"))?;
    }
    s.v["items"][id]["name"] = json!(name);
    s.v["items"][id]["file"] = json!(name_of(&still));
    s.save()?;
    let gone: Vec<(PathBuf, PathBuf)> = fs::read_dir(remembered()).into_iter().flatten().flatten().map(|f| (f.path(), PathBuf::from(text(f.path())))).filter(|(_, to)| fs::read_link(to).is_ok_and(|t| t == e.path)).collect();
    link(&s)?;
    for (f, to) in gone {
        put(&f, &(to.with_file_name(name_of(&still)).to_string_lossy().into_owned() + "\n"))?;
    }
    done(json!(["name", key, old]))
}
/// The theme comes with this one the next time it is put on.
pub fn opens_with(theme: &str, key: &str) -> Res<()> {
    let e = find(&Shelf::read(), theme, key)?;
    let before = text(remembered().join(theme));
    let to = if key.starts_with("t:") { current_dir().join("theme/backgrounds").join(name_of(&e.path)) } else { e.path };
    put(&remembered().join(theme), &(to.to_string_lossy().into_owned() + "\n"))?;
    say(json!({ "ok": true, "what": "open", "undo": ["remember", theme, before] }));
    Ok(())
}
pub fn remember(theme: &str, path: &str) -> Res<()> {
    known(theme)?;
    if path.is_empty() {
        let _ = fs::remove_file(remembered().join(theme));
    } else {
        put(&remembered().join(theme), &format!("{path}\n"))?;
    }
    done(json!([]))
}

// ---- picking files
pub fn places() -> Res<()> {
    let known = text(var("XDG_CONFIG_HOME", ".config").join("user-dirs.dirs"));
    let all: Vec<Value> = [("pictures", "XDG_PICTURES_DIR", "Pictures"), ("videos", "XDG_VIDEOS_DIR", "Videos"), ("downloads", "XDG_DOWNLOAD_DIR", "Downloads"), ("home", "", "")].iter().filter_map(|(id, k, or)| {
        let set = known.lines().find_map(|l| l.strip_prefix(&format!("{k}=")).filter(|_| !k.is_empty())).map(|v| PathBuf::from(v.trim_matches('"').replace("$HOME", &home().to_string_lossy())));
        let p = set.unwrap_or_else(|| home().join(or));
        (p.is_dir() && (*id == "home" || p != home())).then(|| json!({ "id": id, "path": p }))
    }).collect();
    say(json!({ "places": all }));
    Ok(())
}
pub fn folder(path: &str) -> Res<()> {
    let (mut dirs, mut pics) = (vec![], vec![]);
    for e in fs::read_dir(path)?.flatten() {
        let (p, name) = (e.path(), e.file_name().to_string_lossy().into_owned());
        let Ok(m) = fs::metadata(&p) else { continue };
        let x = ext(&p);
        if name.starts_with('.') {
            continue;
        } else if m.is_dir() {
            dirs.push((name.to_lowercase(), json!({ "name": name, "path": p, "dir": true, "video": false, "face": "" })));
        } else if m.is_file() && [STILLS, VIDEOS, OTHERS].iter().any(|k| k.contains(&x.as_str())) {
            pics.push((m.mtime(), p, name));
        }
    }
    dirs.sort_by(|a, b| a.0.cmp(&b.0));
    pics.sort_by_key(|x| std::cmp::Reverse(x.0));
    pics.truncate(300);
    let video = |p: &Path| VIDEOS.contains(&ext(p).as_str());
    let all: Vec<Value> = dirs.into_iter().map(|d| d.1).chain(pics.iter().map(|(_, p, n)| json!({ "name": n, "path": p, "dir": false, "video": video(p), "face": if STILLS.contains(&ext(p).as_str()) { json!(p) } else { json!("") } }))).collect();
    say(json!({ "path": path, "entries": all }));
    // The face of a video comes after, one at a time.
    media::quietly();
    for (_, p, _) in pics.iter().filter(|x| video(&x.1)) {
        if let Some(f) = media::poster(p, &format!("m{}", mark(p)), 360) {
            say(json!({ "face": f, "of": p }));
        }
    }
    Ok(())
}

pub fn read_limited(r: &mut impl Read, most: u64) -> std::io::Result<Vec<u8>> {
    let mut v = vec![];
    r.take(most).read_to_end(&mut v)?;
    Ok(v)
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn names() {
        assert_eq!(pretty("1-mountain-range"), "Mountain range");
        assert_eq!(pretty("IMG_2034"), "IMG 2034");
        assert_eq!(pretty("2024"), "2024");
        assert_eq!(clean("a/b: \"c\" #1 50%.  "), "a b c 1 50");
        assert_eq!(unescape("/a%20b/%C3%A9.jpg"), "/a b/é.jpg");
    }
}
