//! Finding more in sources that say clearly under which licence each video is, through their own interfaces.
//!
//! Only the words of the search leave the computer. The name of a file of the user never does: "more like this one" asks for the
//! family it belongs to. Every address that comes back is checked against the hosts of its source before anything is fetched.
use crate::{
    Fail, Res, done, fail,
    family::{self, Family},
    look::{self, Look},
    media, say, shelf,
};
use serde_json::{Map, Value, json};
use std::{
    collections::{HashMap, HashSet, hash_map::DefaultHasher},
    fs,
    hash::{Hash, Hasher},
    io::{Read, Write},
    os::unix::fs::{OpenOptionsExt, PermissionsExt},
    path::{Path, PathBuf},
    sync::{Mutex, atomic::{AtomicUsize, Ordering}},
    time::{Duration, Instant},
};

const AGENT: &str = "wallpaper-manager/1.0";
const DAY: u64 = 86400;
/// The most that one download may bring, and how long it may take.
const MOST: u64 = 700 << 20;
const LATEST: u64 = 1200;

struct Source {
    id: &'static str,
    key: bool,
    hosts: &'static [&'static str],
}
const SOURCES: &[Source] = &[
    Source { id: "commons", key: false, hosts: &["upload.wikimedia.org", "thumb.wikimedia.org"] },
    Source { id: "nasa", key: false, hosts: &["images-assets.nasa.gov"] },
    Source { id: "pexels", key: true, hosts: &["videos.pexels.com", "images.pexels.com"] },
    Source { id: "pixabay", key: true, hosts: &["cdn.pixabay.com"] },
];
fn source(id: &str) -> Res<&'static Source> {
    SOURCES.iter().find(|s| s.id == id).ok_or(Fail("gone", id.into()))
}

// ---- the user's own keys
fn keys_at() -> PathBuf {
    shelf::config().join("skerry/wallpaper-keys.json")
}
fn keys() -> Map<String, Value> {
    fs::read(keys_at()).ok().and_then(|b| serde_json::from_slice(&b).ok()).unwrap_or_default()
}
fn key_of(id: &str) -> Res<String> {
    keys().get(id).and_then(|k| k.as_str().map(String::from)).ok_or(Fail("key", String::new()))
}
pub fn sources() -> Res<()> {
    let k = keys();
    say(json!({ "sources": SOURCES.iter().map(|s| json!({ "id": s.id, "key": s.key, "ready": !s.key || k.contains_key(s.id) })).collect::<Vec<_>>() }));
    Ok(())
}
/// Kept only here, readable only by the user. An empty one takes it away.
pub fn keep_key(id: &str, key: &str) -> Res<()> {
    if !source(id)?.key {
        return fail("gone");
    }
    let mut all = keys();
    if key.is_empty() {
        all.shift_remove(id);
    } else {
        if !(16..=120).contains(&key.len()) || !key.bytes().all(|b| b.is_ascii_alphanumeric() || b == b'-' || b == b'_') {
            return fail("key");
        }
        all.insert(id.into(), json!(key));
        // Asked once before it is kept, so that a wrong one is known now and not in the middle of a search.
        ask(id, "clouds", Some(key))?;
    }
    fs::create_dir_all(keys_at().parent().unwrap())?;
    let new = keys_at().with_extension(format!("{}", std::process::id()));
    let mut f = fs::OpenOptions::new().write(true).create(true).truncate(true).mode(0o600).open(&new)?;
    f.set_permissions(fs::Permissions::from_mode(0o600))?;
    f.write_all(Value::Object(all).to_string().as_bytes())?;
    fs::rename(new, keys_at())?;
    done(json!([]))
}

// ---- asking
fn agent(seconds: u64) -> ureq::Agent {
    ureq::Agent::config_builder().https_only(true).http_status_as_error(false).max_redirects(0).user_agent(AGENT).timeout_connect(Some(Duration::from_secs(10))).timeout_global(Some(Duration::from_secs(seconds))).build().new_agent()
}
/// Says what kind of trouble it was and nothing else: the address may carry the key.
fn trouble(e: ureq::Error) -> Fail {
    Fail("net", match e {
        ureq::Error::Timeout(_) => "tempo",
        ureq::Error::HostNotFound => "name",
        ureq::Error::ConnectionFailed | ureq::Error::Io(_) => "connection",
        ureq::Error::Tls(_) | ureq::Error::Rustls(_) => "tls",
        _ => "other",
    }.into())
}
fn get_json(url: &str, query: &[(&str, &str)], auth: Option<&str>) -> Res<Value> {
    let mut r = agent(25).get(url);
    for (k, v) in query {
        r = r.query(k, v);
    }
    if let Some(a) = auth {
        r = r.header("Authorization", a);
    }
    let mut a = r.call().map_err(trouble)?;
    match a.status().as_u16() {
        200 => {}
        429 => return fail("calm"),
        // Pixabay answers a wrong key with 400.
        400 | 401 | 403 if auth.is_some() || url.contains("pixabay") => return fail("key"),
        s => return Err(Fail("net", s.to_string())),
    }
    let b = shelf::read_limited(&mut a.body_mut().as_reader(), 24 << 20)?;
    serde_json::from_slice(&b).map_err(|_| Fail("net", "answer".into()))
}
fn name(s: &str) -> String {
    let mut h = DefaultHasher::new();
    s.hash(&mut h);
    format!("{:016x}", h.finish())
}
fn drawer() -> PathBuf {
    shelf::cache().join("search")
}
/// The same question within a day is answered from here, as the sources ask.
fn remembered(what: &str, ask: impl FnOnce() -> Res<Vec<Value>>) -> Res<Vec<Value>> {
    let at = drawer().join(format!("{}.json", name(what)));
    if fs::metadata(&at).and_then(|m| m.modified()).is_ok_and(|t| t.elapsed().unwrap_or_default().as_secs() < DAY)
        && let Some(v) = fs::read(&at).ok().and_then(|b| serde_json::from_slice(&b).ok())
    {
        return Ok(v);
    }
    let v = ask()?;
    if !v.is_empty() {
        fs::create_dir_all(drawer())?;
        fs::write(at, json!(v).to_string())?;
    }
    Ok(v)
}
/// An address of the source, over https and with nothing strange in it.
fn address(s: &Source, url: &str) -> Option<String> {
    let rest = url.strip_prefix("https://").or(url.strip_prefix("http://"))?;
    let (host, path) = rest.split_once('/')?;
    let path = path.split(['?', '#']).next()?;
    (s.hosts.contains(&host) && !path.contains("..") && !path.chars().any(char::is_control)).then(|| {
        let mut p = String::new();
        for b in path.bytes() {
            if b.is_ascii_graphic() && !b"\"<>\\^`{|}".contains(&b) { p.push(b as char) } else { p += &format!("%{b:02X}") }
        }
        format!("https://{host}/{p}")
    })
}

// ---- reading what each one answers
fn words_of(html: &str) -> String {
    let (mut o, mut inside) = (String::new(), false);
    for c in html.chars() {
        match c {
            '<' => inside = true,
            '>' if inside => {
                inside = false;
                o.push(' ')
            }
            c if !inside => o.push(if c.is_control() { ' ' } else { c }),
            _ => {}
        }
    }
    for (a, b) in [("&amp;", "&"), ("&quot;", "\""), ("&#039;", "'"), ("&#39;", "'"), ("&nbsp;", " "), ("&lt;", "<"), ("&gt;", ">")] {
        o = o.replace(a, b);
    }
    o.split_whitespace().collect::<Vec<_>>().join(" ")
}
fn short(s: &str, n: usize) -> String {
    if s.chars().count() <= n { s.into() } else { s.chars().take(n - 1).collect::<String>().trim_end().to_string() + "…" }
}
fn n(v: &Value) -> f64 {
    v.as_f64().unwrap_or(0.0)
}

fn read_commons(d: &Value) -> Vec<Value> {
    let s = &SOURCES[0];
    d["query"]["pages"].as_array().into_iter().flatten().filter_map(|p| {
        let v = &p["videoinfo"][0];
        let mime = v["mime"].as_str()?;
        if !(mime.starts_with("video/") || mime == "application/ogg") || n(&v["duration"]) < 1.0 {
            return None;
        }
        let m = |k: &str| words_of(v["extmetadata"][k]["value"].as_str().unwrap_or(""));
        let license = m("LicenseShortName");
        let low = license.to_lowercase();
        if !["cc0", "cc by", "public domain", "pdm", "attribution", "no restrictions"].iter().any(|k| low.starts_with(k)) {
            return None;
        }
        let title = p["title"].as_str()?.trim_start_matches("File:");
        let title = title.rsplit_once('.').map_or(title, |t| t.0);
        let small = v["derivatives"].as_array().into_iter().flatten().filter(|x| n(&x["width"]) >= 640.0).min_by_key(|x| n(&x["width"]) as u32).and_then(|x| address(s, x["src"].as_str()?));
        Some(json!({ "source": "commons", "id": p["pageid"].to_string(), "title": short(&title.replace('_', " "), 90), "author": short(&m("Artist"), 80), "license": license, "license_url": m("LicenseUrl"),
            "page": v["descriptionurl"], "w": v["width"], "h": v["height"], "length": v["duration"], "bytes": v["size"], "file": address(s, v["url"].as_str()?)?, "small": small, "thumb": address(s, v["thumburl"].as_str()?)?,
            "about": format!("{} {} {}", title, m("Categories"), short(&m("ImageDescription"), 400)) }))
    }).collect()
}
fn read_nasa(d: &Value) -> Vec<Value> {
    let s = &SOURCES[1];
    d["collection"]["items"].as_array().into_iter().flatten().filter_map(|i| {
        let x = &i["data"][0];
        let about = words_of(x["description"].as_str().unwrap_or(""));
        // The agency marks what belongs to others.
        if about.to_lowercase().contains("copyright") || about.contains('©') {
            return None;
        }
        let id = x["nasa_id"].as_str()?;
        let links: Vec<&str> = i["links"].as_array()?.iter().filter_map(|l| l["href"].as_str()).filter(|l| l.ends_with(".jpg")).collect();
        let thumb = links.iter().find(|l| l.contains("~small")).or(links.iter().find(|l| l.contains("~medium"))).or(links.first())?;
        let base = address(s, i["href"].as_str()?.strip_suffix("collection.json")?)?;
        let maker = x["secondary_creator"].as_str().or(x["photographer"].as_str()).unwrap_or("");
        Some(json!({ "source": "nasa", "id": id, "title": short(&words_of(x["title"].as_str()?), 90), "author": if maker.is_empty() { format!("NASA/{}", x["center"].as_str().unwrap_or("")) } else { format!("NASA/{}", short(maker, 60)) },
            "license": "NASA", "license_url": "https://www.nasa.gov/nasa-brand-center/images-and-media/", "page": format!("https://images.nasa.gov/details/{}", id.replace(' ', "%20")),
            "w": 0, "h": 0, "length": 0, "bytes": 0, "file": "", "small": "", "base": base, "thumb": address(s, thumb)?,
            "about": format!("{} {} {}", x["title"].as_str()?, x["keywords"].as_array().map(|k| k.iter().filter_map(|k| k.as_str()).collect::<Vec<_>>().join(" ")).unwrap_or_default(), short(&about, 400)) }))
    }).collect()
}
/// The smallest file that still covers the largest screen, or the largest there is.
fn fit<'a>(files: Vec<(f64, f64, &'a Value)>) -> Option<(f64, f64, &'a Value)> {
    let mut all = files;
    all.sort_by(|a, b| (a.0 * a.1).total_cmp(&(b.0 * b.1)));
    all.iter().find(|f| shelf::grow(f.0, f.1) <= 1.0 && f.0 >= 1900.0).or(all.last()).copied()
}
fn read_pexels(d: &Value) -> Vec<Value> {
    let s = &SOURCES[2];
    d["videos"].as_array().into_iter().flatten().filter_map(|v| {
        let files: Vec<_> = v["video_files"].as_array()?.iter().filter(|f| f["file_type"] == "video/mp4" && n(&f["width"]) > 0.0).map(|f| (n(&f["width"]), n(&f["height"]), f)).collect();
        let little = files.iter().filter(|f| f.0 >= 640.0).min_by(|a, b| a.0.total_cmp(&b.0)).and_then(|f| address(s, f.2["link"].as_str()?));
        let (w, h, f) = fit(files)?;
        let page = v["url"].as_str()?;
        // There is no title: the address of the page carries the words.
        let slug = page.trim_end_matches('/').rsplit('/').next()?.trim_end_matches(|c: char| c.is_ascii_digit()).replace('-', " ");
        Some(json!({ "source": "pexels", "id": v["id"].to_string(), "title": short(&shelf::pretty(slug.trim()), 90), "author": short(v["user"]["name"].as_str().unwrap_or(""), 80), "license": "Pexels", "license_url": "https://www.pexels.com/license/",
            "page": page, "w": w, "h": h, "length": v["duration"], "bytes": n(&f["size"]), "fps": f["fps"], "file": address(s, f["link"].as_str()?)?, "small": little, "thumb": address(s, v["image"].as_str()?)?, "about": slug }))
    }).collect()
}
fn read_pixabay(d: &Value) -> Vec<Value> {
    let s = &SOURCES[3];
    d["hits"].as_array().into_iter().flatten().filter_map(|v| {
        let files: Vec<_> = v["videos"].as_object()?.values().filter(|f| n(&f["width"]) > 0.0 && f["url"].as_str().is_some_and(|u| !u.is_empty())).map(|f| (n(&f["width"]), n(&f["height"]), f)).collect();
        let little = files.iter().min_by(|a, b| a.0.total_cmp(&b.0)).copied()?;
        let (w, h, f) = fit(files)?;
        let tags = v["tags"].as_str().unwrap_or("");
        Some(json!({ "source": "pixabay", "id": v["id"].to_string(), "title": short(&shelf::pretty(&tags.split(',').take(3).collect::<Vec<_>>().join(" ")), 90), "author": short(v["user"].as_str().unwrap_or(""), 80), "license": "Pixabay", "license_url": "https://pixabay.com/service/license-summary/",
            "page": v["pageURL"], "w": w, "h": h, "length": v["duration"], "bytes": n(&f["size"]), "file": address(s, f["url"].as_str()?)?, "small": address(s, little.2["url"].as_str()?), "thumb": address(s, little.2["thumbnail"].as_str()?)?, "about": tags }))
    }).collect()
}

const COMMONS: &str = "https://commons.wikimedia.org/w/api.php";
fn commons(more: &[(&str, &str)]) -> Res<Vec<Value>> {
    let mut q = vec![("action", "query"), ("format", "json"), ("formatversion", "2"), ("prop", "videoinfo"), ("viprop", "url|size|mime|derivatives|extmetadata"), ("viurlwidth", "960"), ("viextmetadatafilter", "Artist|LicenseShortName|LicenseUrl|ImageDescription|Categories")];
    q.extend_from_slice(more);
    let d = get_json(COMMONS, &q, None)?;
    if d["error"].is_object() {
        return Err(Fail("calm", d["error"]["code"].as_str().unwrap_or("").into()));
    }
    Ok(read_commons(&d))
}
fn category(title: &str) -> Res<Vec<Value>> {
    remembered(&format!("commons|cat|{title}"), || commons(&[("generator", "categorymembers"), ("gcmtitle", &format!("Category:{title}")), ("gcmtype", "file"), ("gcmlimit", "50"), ("gcmsort", "timestamp"), ("gcmdir", "desc")]))
}
fn ask(id: &str, words: &str, key: Option<&str>) -> Res<Vec<Value>> {
    let own = || key.map_or_else(|| key_of(id), |k| Ok(k.to_string()));
    match id {
        "commons" => commons(&[("generator", "search"), ("gsrnamespace", "6"), ("gsrlimit", "40"), ("gsrsearch", &format!("filetype:video {words}"))]),
        "nasa" => {
            // It wants every word: fewer of them when nothing has them all.
            let all: Vec<&str> = words.split(' ').filter(|w| *w != "time-lapse").collect();
            let get = |w: &str| get_json("https://images-api.nasa.gov/search", &[("q", w), ("media_type", "video"), ("page_size", "60")], None).map(|d| read_nasa(&d));
            let found = get(&all.join(" "))?;
            if found.len() < 6 && all.len() > 1 { get(all[0]) } else { Ok(found) }
        }
        "pexels" => get_json("https://api.pexels.com/v1/videos/search", &[("query", words), ("per_page", "60"), ("orientation", "landscape")], Some(&own()?)).map(|d| read_pexels(&d)),
        "pixabay" => get_json("https://pixabay.com/api/videos/", &[("key", &own()?), ("q", words), ("per_page", "60"), ("safesearch", "true")], None).map(|d| read_pixabay(&d)),
        _ => fail("gone"),
    }
}
fn question(id: &str, words: &str) -> Res<Vec<Value>> {
    remembered(&format!("{id}|{words}"), || ask(id, words, None))
}

/// "226 MiB" in bytes.
fn weight(t: &str) -> f64 {
    let (v, u) = t.split_once(' ').unwrap_or(("", ""));
    let k = match u.chars().next() { Some('k' | 'K') => 1024.0, Some('M') => 1048576.0, Some('G') => 1073741824.0, _ => 1.0 };
    v.parse::<f64>().unwrap_or(0.0) * k
}
/// The measures of a video of NASA are in a file beside it.
fn complete(r: &mut Value) {
    if r["source"] != "nasa" || n(&r["w"]) > 0.0 {
        return;
    }
    let at = drawer().join(format!("n{}.json", name(r["id"].as_str().unwrap_or(""))));
    let m: Value = fs::read(&at).ok().and_then(|b| serde_json::from_slice(&b).ok()).unwrap_or_else(|| {
        let m = get_json(&format!("{}metadata.json", r["base"].as_str().unwrap_or("")), &[], None).unwrap_or_default();
        let clock = |t: &str| t.split(':').try_fold(0.0, |a, p| p.trim_end_matches(" s").parse::<f64>().ok().map(|p| a * 60.0 + p)).unwrap_or(0.0);
        let get = |k: &str| m.get(format!("QuickTime:{k}")).cloned().unwrap_or_default();
        let len = get("Duration");
        let v = json!({ "w": n(&get("ImageWidth")), "h": n(&get("ImageHeight")), "length": len.as_str().map_or(n(&len), clock), "fps": n(&get("VideoFrameRate")), "bytes": n(&get("MediaDataSize")).max(weight(m["File:FileSize"].as_str().unwrap_or(""))) });
        if n(&v["w"]) > 0.0 {
            let _ = fs::write(&at, v.to_string());
        }
        v
    });
    for (k, v) in m.as_object().into_iter().flatten() {
        r[k] = v.clone();
    }
}

// ---- choosing
/// What is rarely a landscape: people talking, sport, machines, titles.
const NOT: &[&str] = &["interview", "lecture", "tutorial", "conference", "talk", "speech", "football", "soccer", "press", "briefing", "ceremony", "news", "trailer", "game", "dance", "concert", "song", "music", "episode", "podcast", "webinar", "wikipedia", "wikimania", "surgery", "parade", "protest", "train", "cooking", "how to", "highlights", "this week", "explained", "jumping", "animation of", "map", "coronavirus", "covid", "launch", "crew", "astronaut", "astronauts", "spacewalk", "what s up", "gravity assist", "science live", "media reel", "skywatching", "anniversary", "tips"];

struct Seen {
    r: Value,
    look: Look,
    score: f32,
}

fn thumb(r: &Value) -> Option<PathBuf> {
    let s = source(r["source"].as_str()?).ok()?;
    let url = address(s, r["thumb"].as_str()?)?;
    let at = drawer().join(format!("{}.jpg", name(&url)));
    if !at.is_file() {
        bring(&url, &at, 4 << 20, 20, |_, _| {}).ok()?;
    }
    Some(at)
}

/// Asks, looks at the thumbnail of each one and answers in order of how well it matches.
fn choose(source_id: &str, least: u32, words: &str, all: Vec<Value>, want: Option<&Look>, fam: Option<&Family>, head: Value) -> Res<()> {
    let (have, mut ids) = (shelf::already(), HashSet::new());
    let tell = family::plain(words);
    let asked: Vec<&str> = tell.split_whitespace().filter(|w| w.len() > 2).collect();
    let palette = shelf::palette(&shelf::current());
    let mut all: Vec<Value> = all.into_iter().filter(|r| {
        let id = format!("{}:{}", r["source"].as_str().unwrap_or(""), r["id"].as_str().unwrap_or(""));
        let (w, h, len) = (n(&r["w"]), n(&r["h"]), n(&r["length"]));
        !have.contains(&id) && (w == 0.0 || w >= least as f64 && w >= h * 1.2 && (4.0..=900.0).contains(&len)) && ids.insert(id)
    }).collect();
    let topic = |r: &Value| {
        let t = format!(" {}", family::plain(r["about"].as_str().unwrap_or("")));
        let hit = asked.iter().filter(|w| t.contains(&format!(" {w}"))).count() as f32 / asked.len().max(1) as f32;
        let kin = fam.is_some_and(|f| f.words.iter().any(|w| t.contains(&format!(" {w}")))) as u8 as f32;
        let off = NOT.iter().any(|w| t.contains(&format!(" {w} "))) as u8 as f32;
        let still = ["time lapse", "timelapse", "aerial", "drone", "slow motion", "loop"].iter().any(|w| t.contains(w)) as u8 as f32;
        (0.6 * hit.max(kin) + 0.4 * kin + 0.12 * still - 0.7 * off).clamp(0.0, 1.0)
    };
    // The thumbnails are asked for in the order of the subject, and only as many as can be looked at.
    all.sort_by(|a, b| topic(b).total_cmp(&topic(a)));
    all.truncate(60);
    fs::create_dir_all(drawer())?;
    let (count, next, did) = (all.len(), AtomicUsize::new(0), AtomicUsize::new(0));
    let seen: Mutex<Vec<Seen>> = Mutex::new(vec![]);
    let start = Instant::now();
    std::thread::scope(|t| {
        for _ in 0..4 {
            t.spawn(|| loop {
                let i = next.fetch_add(1, Ordering::Relaxed);
                if i >= count || start.elapsed().as_secs() > 40 {
                    break;
                }
                let mut r = all[i].clone();
                complete(&mut r);
                let fits = n(&r["w"]) >= least as f64 && n(&r["w"]) >= n(&r["h"]) * 1.2 && (4.0..=900.0).contains(&n(&r["length"]));
                if fits && let Some(at) = thumb(&r) && let Some(l) = Look::of(&at) {
                    let kin = topic(&r);
                    let suits = palette.as_ref().map_or(0.5, |p| look::suits(&l, p));
                    let len = n(&r["length"]);
                    // Short enough to be one scene, and with dots enough for the screen.
                    let good = 0.3 * if len <= 60.0 { 1.0 } else { (60.0 / len) as f32 } + 0.7 * (1.0 / shelf::grow(n(&r["w"]), n(&r["h"])).max(1.0)) as f32;
                    let near = want.map(|w| look::alike(w, &l));
                    let score = near.map_or(0.55 * kin + 0.15 * suits + 0.3 * good, |a| 0.45 * a + 0.25 * kin + 0.08 * suits + 0.22 * good);
                    let mut why = vec![];
                    if near.is_some_and(|a| a > 0.62) {
                        why.push("color");
                    } else if want.is_some_and(|w| (w.light - l.light).abs() < 0.08) {
                        why.push("light");
                    }
                    if suits > 0.72 {
                        why.push("theme");
                    }
                    r["face"] = json!(at);
                    r["grow"] = json!(shelf::grow(n(&r["w"]), n(&r["h"])));
                    r["score"] = json!((score * 100.0).round());
                    r["why"] = json!(why);
                    seen.lock().unwrap().push(Seen { r, look: l, score });
                }
                let d = did.fetch_add(1, Ordering::Relaxed) + 1;
                if d % 4 == 0 {
                    say(json!({ "stage": "compare", "done": d * 100 / count.max(1) }));
                }
            });
        }
    });
    let mut seen = seen.into_inner().unwrap();
    seen.sort_by(|a, b| b.score.total_cmp(&a.score));
    // The same scene sent twice shows once.
    let mut out: Vec<Seen> = vec![];
    for s in seen {
        // Asked for the same family, what is far from it only gets in the way.
        if want.is_some() && s.score < 0.58 {
            break;
        }
        if out.len() < 40 && !out.iter().any(|o| look::alike(&o.look, &s.look) > 0.965) {
            out.push(s);
        }
    }
    let mut head = head;
    head["ok"] = json!(true);
    head["source"] = json!(source_id);
    head["results"] = out.into_iter().map(|mut s| {
        s.r.as_object_mut().unwrap().shift_remove("about");
        s.r["words"] = json!(words);
        s.r
    }).collect();
    say(head);
    Ok(())
}

fn tidy(words: &str) -> String {
    let t: String = words.chars().map(|c| if c.is_alphanumeric() || c == '-' { c } else { ' ' }).collect();
    t.split_whitespace().take(8).collect::<Vec<_>>().join(" ").chars().take(80).collect()
}
/// Free words: what was typed, and the shelf of its family when there is one.
pub fn search(id: &str, least: u32, words: &str, _: Option<()>) -> Res<()> {
    source(id)?;
    let words = tidy(words);
    if words.is_empty() {
        return fail("name");
    }
    say(json!({ "stage": "search", "done": 0 }));
    let fam = family::of(&words);
    // The sources understand English better; a word in Portuguese goes with the one of its family.
    let english = fam.filter(|f| !f.query.split(' ').any(|q| family::plain(&words).contains(q)));
    let mut all = vec![];
    let mut wrong = None;
    let mut take = |r: Res<Vec<Value>>| match r {
        Ok(mut v) => all.append(&mut v),
        Err(e) => wrong = Some(e),
    };
    if id == "commons" {
        for c in fam.map_or(&[][..], |f| &f.shelves[..f.shelves.len().min(2)]) {
            take(category(c));
        }
    }
    take(question(id, &words));
    if let Some(f) = english {
        take(question(id, f.query));
    }
    match (all.is_empty(), wrong) {
        (true, Some(e)) => Err(e),
        _ => choose(id, least, &words, all, None, fam, json!({ "words": words })),
    }
}

/// The family of a picture without a telling name, from its colours alone.
fn guess(l: &Look) -> &'static Family {
    let sum = |r: std::ops::Range<usize>| l.hues[r].iter().sum::<f32>();
    let id = if l.light < 0.3 {
        "stars"
    } else if sum(3..6) > 0.3 {
        "forest"
    } else if sum(0..3) + l.hues[11] > 0.35 {
        "sunset"
    } else {
        "clouds"
    };
    family::FAMILIES.iter().find(|f| f.id == id).unwrap()
}
pub fn alike(id: &str, least: u32, place: &str, key: &str) -> Res<()> {
    source(id)?;
    say(json!({ "stage": "search", "done": 0 }));
    let (words, l) = shelf::portrait(place, key)?;
    let fam = family::scene(&words, place, key.starts_with("t:")).unwrap_or_else(|| guess(&l));
    let mut all = vec![];
    let mut wrong = None;
    let mut take = |r: Res<Vec<Value>>| match r {
        Ok(mut v) => all.append(&mut v),
        Err(e) => wrong = Some(e),
    };
    if id == "commons" {
        fam.shelves.iter().take(2).for_each(|c| take(category(c)));
    }
    // NASA has space and the Earth from above, and little else.
    let query = match (id, fam.id) {
        ("nasa", "nebula") => "nebula",
        ("nasa", "aurora") => "aurora",
        ("nasa", _) => "Earth views",
        _ => fam.query,
    };
    take(question(id, query));
    match (all.is_empty(), wrong) {
        (true, Some(e)) => Err(e),
        _ => choose(id, least, query, all, Some(&l), Some(fam), json!({ "words": query, "family": fam.id })),
    }
}

// ---- bringing
fn bring(url: &str, at: &Path, most: u64, seconds: u64, mut tell: impl FnMut(u64, u64)) -> Res<()> {
    let mut r = agent(seconds).get(url).call().map_err(trouble)?;
    match r.status().as_u16() {
        200 => {}
        429 => return fail("calm"),
        s => return Err(Fail("net", s.to_string())),
    }
    let size = r.headers().get("content-length").and_then(|v| v.to_str().ok()?.parse::<u64>().ok()).unwrap_or(0);
    if size > most {
        return fail("large");
    }
    let part = at.with_file_name(format!(".{}-{}", std::process::id(), at.file_name().unwrap().to_string_lossy()));
    let mut f = fs::File::create(&part)?;
    let mut from = r.body_mut().as_reader();
    let (mut buf, mut got) = (vec![0; 256 << 10], 0u64);
    let end = loop {
        match from.read(&mut buf) {
            Ok(0) => break if size > 0 && got != size { fail("net") } else { Ok(()) },
            Ok(k) => {
                got += k as u64;
                if got > most {
                    break fail("large");
                }
                if let Err(e) = f.write_all(&buf[..k]) {
                    break Err(e.into());
                }
                tell(got, size);
            }
            Err(_) => break Err(Fail("net", "cut".into())),
        }
    };
    if end.is_err() {
        let _ = fs::remove_file(&part);
        return end;
    }
    Ok(fs::rename(part, at)?)
}
fn room(at: &Path) -> u64 {
    let Ok(c) = std::ffi::CString::new(at.as_os_str().as_encoded_bytes()) else { return 0 };
    let mut s: libc::statvfs = unsafe { std::mem::zeroed() };
    if unsafe { libc::statvfs(c.as_ptr(), &mut s) } == 0 { s.f_bavail * s.f_frsize } else { 0 }
}
/// The files of a video of NASA by kind: "orig", "small"…
fn files_of(r: &Value) -> Res<HashMap<String, String>> {
    let s = source("nasa")?;
    let base = address(s, r["base"].as_str().unwrap_or("")).ok_or(Fail("gone", String::new()))?;
    let d = get_json(&format!("{base}collection.json"), &[], None)?;
    Ok(d.as_array().into_iter().flatten().filter_map(|f| {
        let u = address(s, f.as_str()?)?;
        let kind = u.rsplit_once('~')?.1.to_lowercase();
        let (k, e) = kind.split_once('.')?;
        matches!(e, "mp4" | "mov" | "m4v").then(|| (k.to_string(), u.clone()))
    }).collect())
}
pub fn download(r: &Value, at: &Path) -> Res<()> {
    let s = source(r["source"].as_str().unwrap_or(""))?;
    let url = if s.id == "nasa" {
        let f = files_of(r)?;
        let heavy = n(&r["bytes"]) > MOST as f64;
        ["orig", "large", "medium"].iter().skip(heavy as usize).find_map(|k| f.get(*k).cloned())
    } else {
        address(s, r["file"].as_str().unwrap_or(""))
    }.ok_or(Fail("gone", String::new()))?;
    if room(at.parent().unwrap()) < n(&r["bytes"]) as u64 * 2 + (1 << 30) {
        return fail("space");
    }
    let mut said = u64::MAX;
    bring(&url, at, MOST, LATEST, |got, size| {
        let p = if size > 0 { got * 100 / size } else { 0 };
        if p != said {
            said = p;
            say(json!({ "stage": "download", "done": p }));
        }
    })
}
/// A few seconds of one that was found, from the smallest file its source has.
pub fn preview(r: Value) -> Res<()> {
    let s = source(r["source"].as_str().unwrap_or(""))?;
    let out = drawer().join(format!("{}.webp", name(&format!("{}:{}", s.id, r["id"]))));
    if !out.is_file() {
        media::quietly();
        fs::create_dir_all(drawer())?;
        let url = if s.id == "nasa" {
            let f = files_of(&r)?;
            ["preview", "small", "mobile"].iter().find_map(|k| f.get(*k).cloned())
        } else {
            address(s, r["small"].as_str().unwrap_or(""))
        }.ok_or(Fail("gone", String::new()))?;
        let part = drawer().join(format!(".{}-v", std::process::id()));
        let r = bring(&url, &part, 40 << 20, 40, |_, _| {}).and_then(|_| if media::moving(&part, &out, 720) { Ok(()) } else { fail("read") });
        let _ = fs::remove_file(part);
        r?;
    }
    say(json!({ "ok": true, "path": out }));
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn only_the_hosts_of_the_source() {
        let s = &SOURCES[1];
        assert_eq!(address(s, "http://images-assets.nasa.gov/video/a b/c~orig.mp4?x=1").unwrap(), "https://images-assets.nasa.gov/video/a%20b/c~orig.mp4");
        for bad in ["https://images-assets.nasa.gov.evil.com/a", "https://u@images-assets.nasa.gov/a", "file:///etc/passwd", "https://images-assets.nasa.gov/../a", "https://127.0.0.1/a"] {
            assert!(address(s, bad).is_none(), "{bad}");
        }
    }
    #[test]
    fn pexels_as_documented() {
        let d = json!({ "videos": [{ "id": 1448735, "width": 4096, "height": 2160, "duration": 32, "url": "https://www.pexels.com/video/video-of-forest-1448735/", "image": "https://images.pexels.com/videos/1448735/free-video-1448735.jpg?fit=crop&w=1200", "user": { "name": "Ruvim Miksanskiy" },
            "video_files": [{ "file_type": "video/mp4", "quality": "sd", "width": 640, "height": 338, "fps": 23.976, "link": "https://videos.pexels.com/video-files/1448735/a-640.mp4" }, { "file_type": "video/mp4", "quality": "uhd", "width": 4096, "height": 2160, "fps": 23.976, "link": "https://videos.pexels.com/video-files/1448735/a-4096.mp4" }] }] });
        let r = read_pexels(&d);
        assert_eq!((r[0]["title"].as_str(), r[0]["w"].as_f64(), r[0]["small"].as_str()), (Some("Video of forest"), Some(4096.0), Some("https://videos.pexels.com/video-files/1448735/a-640.mp4")));
    }
    #[test]
    fn pixabay_as_documented() {
        let d = json!({ "hits": [{ "id": 125, "pageURL": "https://pixabay.com/videos/id-125/", "tags": "flowers, yellow, blossom", "duration": 12, "user": "Coverr", "videos": { "large": { "url": "", "width": 0, "height": 0, "size": 0 }, "medium": { "url": "https://cdn.pixabay.com/video/a_medium.mp4", "width": 1920, "height": 1080, "size": 3562083, "thumbnail": "https://cdn.pixabay.com/video/a_medium.jpg" }, "tiny": { "url": "https://cdn.pixabay.com/video/a_tiny.mp4", "width": 640, "height": 360, "size": 426799, "thumbnail": "https://cdn.pixabay.com/video/a_tiny.jpg" } } }] });
        let r = read_pixabay(&d);
        assert_eq!((r[0]["title"].as_str(), r[0]["w"].as_f64(), r[0]["thumb"].as_str()), (Some("Flowers yellow blossom"), Some(1920.0), Some("https://cdn.pixabay.com/video/a_tiny.jpg")));
    }
    #[test]
    fn text_without_marks() {
        assert_eq!(words_of("<a href=\"x\">Ana</a> &amp; <b>Rui</b>"), "Ana & Rui");
    }
}
