// screens: brings every monitor near the screen of a Mac, by what each one says of itself. No sensor: what only an eye can
// judge, the white of one beside the white of another, is left to the eye.
//   list                 what there is, and how each screen stands
//   calibrate [screen]   one line for each thing that is done, for whoever is watching
//   undo [screen]        back to what it had before the first time
//   light N | +N | -N    the same light on every screen, in cd/m²
//   white SCREEN N       warmer (below zero) or colder, by eye
//   apply                what was chosen, again
use crate::colors::{self, area};
use crate::util::{capture, emit, home, hypr, md5, save, which};
use serde_json::{Map, Value, json};
use std::collections::BTreeMap;
use std::path::PathBuf;
use std::process::Command;
use std::time::Duration;

const LIGHT: u8 = 0x10;
const CONTRAST: u8 = 0x12;
const PRESET: u8 = 0x14;
const RED: u8 = 0x16;
const GREEN: u8 = 0x18;
const BLUE: u8 = 0x1a;
/// 6500 K, the white of a Mac.
const D65: i64 = 5;
/// A Mac in a lit room. Fewer hurt nobody: a screen that does not reach it goes as far as is good for it.
const USUAL: i64 = 190;
const LEAST: i64 = 60;

/// What a code of the monitor has now, and the most it takes. A preset has no most.
type Held = BTreeMap<u8, (i64, i64)>;

struct Screen {
    id: String,
    port: String,
    name: String,
    maker: String,
    inches: f64,
    wide: i64,
    tall: i64,
    prims: colors::Prim,
    /// The most light it gives, and whether it said so itself.
    peak: f64,
    said: bool,
    inside: bool,
    bus: Option<u32>,
}

// ---- what the screen says of itself

fn maker(e: &[u8]) -> String {
    let n = (e[8] as u16) << 8 | e[9] as u16;
    [10, 5, 0].map(|s| (b'@' + (n >> s & 31) as u8) as char).iter().collect()
}

/// The name written on it, without what is there only for the shop.
fn called(e: &[u8]) -> String {
    for d in e[54..126].chunks(18) {
        if d[..4] == [0, 0, 0, 0xfc] {
            return String::from_utf8_lossy(&d[5..]).trim_end_matches(['\n', ' ', '\0']).trim().to_string();
        }
    }
    String::new()
}

/// The light a screen says it gives, in cd/m²: what it holds over the whole panel, when it tells both.
fn light(e: &[u8]) -> Option<f64> {
    for block in e.chunks_exact(128).skip(1).filter(|b| b[0] == 2) {
        let end = (block[2] as usize).clamp(4, 127);
        let mut i = 4;
        while i < end {
            let (kind, long) = (block[i] >> 5, (block[i] & 31) as usize);
            let body = block.get(i + 1..i + 1 + long)?;
            if kind == 7 && body.first() == Some(&6) {
                let of = |k: usize| body.get(k).filter(|v| **v > 0).map(|v| 50.0 * 2f64.powf(*v as f64 / 32.0));
                let most = of(3)?;
                // A flash of 1000 is not what it shows all day.
                return Some(if most > 400.0 { of(4).unwrap_or(400.0).min(400.0) } else { most });
            }
            i += 1 + long;
        }
    }
    None
}

fn screens(buses: bool) -> Vec<Screen> {
    let mut all = Vec::new();
    for d in std::fs::read_dir(colors::drm()).into_iter().flatten().flatten() {
        let folder = d.file_name().to_string_lossy().into_owned();
        let Some(port) = colors::port(&folder) else { continue };
        let e = std::fs::read(d.path().join("edid")).unwrap_or_default();
        let Some(prims) = colors::primaries(&e) else { continue };
        let (w, h) = (e[21] as f64, e[22] as f64);
        let told = light(&e);
        let inside = ["eDP", "LVDS", "DSI"].iter().any(|k| port.starts_with(k));
        let (wide, tall) = ((e[56] as i64) | (e[58] as i64 >> 4) << 8, (e[59] as i64) | (e[61] as i64 >> 4) << 8);
        all.push(Screen {
            id: md5(&e[..128])[..12].into(), port: port.into(), name: called(&e), maker: maker(&e), inches: (w * w + h * h).sqrt() / 2.54, wide, tall,
            prims, peak: told.unwrap_or(if inside { 300.0 } else { 250.0 }), said: told.is_some(), inside, bus: None,
        });
    }
    all.sort_by(|a, b| a.port.cmp(&b.port));
    if buses && all.iter().any(|s| !s.inside) && which("ddcutil") {
        let text = ddc(&["detect", "--brief", "--skip-ddc-checks"], 12).unwrap_or_default();
        let mut bus = None;
        for l in text.lines() {
            if let Some((_, n)) = l.split_once("/dev/i2c-") {
                bus = n.trim().parse().ok();
            } else if let Some((_, c)) = l.split_once("DRM connector:") {
                if let Some(s) = colors::port(c.trim()).and_then(|p| all.iter_mut().find(|s| s.port == p)) {
                    s.bus = bus.take();
                }
            }
        }
    }
    all
}

/// How much of the colours of a Mac it can show, in a hundred: what the two triangles have in common.
fn covers(p: &colors::Prim) -> i64 {
    let mut shape: Vec<(f64, f64)> = colors::P3.to_vec();
    let side = |a: (f64, f64), b: (f64, f64), q: (f64, f64)| (b.0 - a.0) * (q.1 - a.1) - (b.1 - a.1) * (q.0 - a.0);
    let turn = side(p[0], p[1], p[2]).signum();
    for k in 0..3 {
        let (a, b) = (p[k], p[(k + 1) % 3]);
        let mut cut = Vec::new();
        for i in 0..shape.len() {
            let (q, r) = (shape[i], shape[(i + 1) % shape.len()]);
            let (x, y) = (turn * side(a, b, q), turn * side(a, b, r));
            if x >= 0.0 {
                cut.push(q);
            }
            if x * y < 0.0 {
                let t = x / (x - y);
                cut.push((q.0 + t * (r.0 - q.0), q.1 + t * (r.1 - q.1)));
            }
        }
        shape = cut;
    }
    let twice: f64 = (0..shape.len()).map(|i| { let (q, r) = (shape[i], shape[(i + 1) % shape.len()]); q.0 * r.1 - r.0 * q.1 }).sum();
    (100.0 * twice.abs() / 2.0 / area(&colors::P3)).round() as i64
}

// ---- talking to the monitor

fn ddc(args: &[&str], seconds: u64) -> Option<String> {
    let (fine, out, _) = capture(Command::new("ddcutil").args(args), Duration::from_secs(seconds))?;
    fine.then(|| String::from_utf8_lossy(&out).into_owned())
}

fn held(bus: u32, codes: &[u8]) -> Held {
    let words: Vec<String> = codes.iter().map(|c| format!("{c:02x}")).collect();
    let bus = bus.to_string();
    let mut args = vec!["--bus", &bus, "--skip-ddc-checks", "--brief", "getvcp"];
    args.extend(words.iter().map(String::as_str));
    // One code it does not know makes the whole answer a failure; the other lines are good all the same.
    let Some((_, out, _)) = capture(Command::new("ddcutil").args(&args), Duration::from_secs(8)) else { return Held::new() };
    String::from_utf8_lossy(&out).lines().filter_map(line).collect()
}

/// "VCP 10 C 54 100", "VCP 14 SNC x05".
fn line(l: &str) -> Option<(u8, (i64, i64))> {
    let w: Vec<&str> = l.split_whitespace().collect();
    let code = u8::from_str_radix(w.get(1)?, 16).ok()?;
    match (w.first()?, w.get(2)?) {
        (&"VCP", &"C") => Some((code, (w.get(3)?.parse().ok()?, w.get(4)?.parse().ok().filter(|m| *m > 0)?))),
        (&"VCP", &"SNC") => Some((code, (i64::from_str_radix(w.get(3)?.trim_start_matches('x'), 16).ok()?, 0))),
        _ => None,
    }
}

/// Writes, and looks at what stayed. True when the monitor took it.
fn write(bus: u32, code: u8, to: i64) -> bool {
    let (b, c, v) = (bus.to_string(), format!("{code:02x}"), to.to_string());
    for _ in 0..2 {
        ddc(&["--bus", &b, "--skip-ddc-checks", "--noverify", "setvcp", &c, &v], 8);
        std::thread::sleep(Duration::from_millis(60));
        if held(bus, &[code]).get(&code).is_some_and(|h| h.0 == to) {
            return true;
        }
    }
    false
}

/// The whites it offers, from what it says it can do.
fn presets(text: &str) -> Vec<i64> {
    let mut inside = false;
    let mut all = Vec::new();
    for l in text.lines() {
        let t = l.trim();
        if t.starts_with("Feature:") {
            inside = t.starts_with("Feature: 14");
        } else if inside {
            if let Some(n) = t.split_once(':').and_then(|(n, _)| i64::from_str_radix(n, 16).ok()) {
                all.push(n);
            }
        }
    }
    all
}

// ---- what suits it

/// A screen turned all the way down still gives about a fifth of its light, and it grows in a straight line from there.
fn to_dial(peak: f64, want: i64, most: i64) -> i64 {
    let floor = 0.19 * peak;
    (((want as f64 - floor) / (peak - floor)).clamp(0.0, 1.0) * most as f64).round() as i64
}
fn to_light(peak: f64, dial: i64, most: i64) -> i64 {
    (peak * (0.19 + 0.81 * dial as f64 / most.max(1) as f64)).round() as i64
}
/// Near the end of what it gives a screen wears out and hums: it stops a little before.
fn reach(peak: f64, want: i64) -> i64 {
    want.min((peak * 0.95) as i64)
}

/// What to write on it: the code and the value, only where something changes.
fn plan(s: &Screen, has: &Held, whites: &[i64], want: i64) -> Vec<(u8, i64)> {
    let mut all = Vec::new();
    if let Some((now, most)) = has.get(&LIGHT) {
        all.push((LIGHT, *now, to_dial(s.peak, reach(s.peak, want), *most)));
    }
    // Above what it came with the lightest greys become one white, and far below it everything is washed.
    if let Some((now, most)) = has.get(&CONTRAST) {
        let good = if s.maker == "GSM" { 70 } else { 75 };
        if !(65..=80).contains(&(now * 100 / most)) {
            all.push((CONTRAST, *now, good * most / 100));
        }
    }
    // A monitor whose answer is not one of the whites it offers does not really listen to this.
    if let Some((now, _)) = has.get(&PRESET) {
        if whites.contains(&D65) && whites.contains(now) {
            all.push((PRESET, *now, D65));
        }
    }
    all.into_iter().filter(|(_, now, to)| now != to).map(|(c, _, to)| (c, to)).collect()
}

/// The three gains for a white chosen by eye, from the ones it had: less blue is warmer, less red is colder.
fn gains(was: &Held, white: i64) -> Option<[(u8, i64); 3]> {
    let of = |c: u8| was.get(&c).map(|h| h.0);
    let (r, g, b) = (of(RED)?, of(GREEN)?, of(BLUE)?);
    let w = white.clamp(-20, 20);
    Some([(RED, (r - w.max(0)).max(0)), (GREEN, (g - w.abs() / 3).max(0)), (BLUE, (b + w.min(0)).max(0))])
}

// ---- what is kept

fn book() -> PathBuf {
    PathBuf::from(home()).join(".local/state/skerry/screens.json")
}
fn kept() -> Value {
    std::fs::read(book()).ok().and_then(|t| serde_json::from_slice(&t).ok()).filter(Value::is_object).unwrap_or_else(|| json!({}))
}
fn keep(v: &Value) {
    let p = book();
    let _ = std::fs::create_dir_all(p.parent().unwrap());
    let _ = save(&p, format!("{v:#}\n").as_bytes(), ".new");
}
fn wanted(k: &Value) -> i64 {
    k["light"].as_i64().unwrap_or(USUAL).clamp(LEAST, 400)
}
fn pack(h: &Held) -> Value {
    Value::Object(h.iter().map(|(c, (v, m))| (format!("{c:02x}"), json!([v, m]))).collect::<Map<_, _>>())
}
fn unpack(v: &Value) -> Held {
    v.as_object().into_iter().flatten().filter_map(|(c, h)| Some((u8::from_str_radix(c, 16).ok()?, (h[0].as_i64()?, h[1].as_i64()?)))).collect()
}
/// Only one at a time: two hands on the same monitor leave it halfway.
fn lock() -> Option<std::fs::File> {
    let p = book().with_extension("lock");
    std::fs::create_dir_all(p.parent()?).ok()?;
    let f = std::fs::File::create(p).ok()?;
    f.lock().ok().map(|()| f)
}

fn show(s: &Screen, has: &Held, k: &Value, lit: &[String]) -> Value {
    let mine = &k["screens"][&s.id];
    json!({
        "id": s.id, "port": s.port, "name": if s.name.is_empty() { s.port.clone() } else { s.name.clone() }, "inches": s.inches.round() as i64, "wide": s.wide, "tall": s.tall,
        "covers": covers(&s.prims),
        "peak": s.peak.round() as i64, "said": s.said, "inside": s.inside, "lit": lit.contains(&s.port),
        "light": has.get(&LIGHT).map(|h| to_light(s.peak, h.0, h.1)), "contrast": has.get(&CONTRAST).map(|h| h.0 * 100 / h.1),
        "hears": has.contains_key(&LIGHT), "preset": has.get(&PRESET).map(|h| h.0), "white": has.contains_key(&RED).then(|| mine["white"].as_i64().unwrap_or(0)), "done": mine["was"].is_object(),
    })
}

fn lit() -> Vec<String> {
    hypr("j/monitors").and_then(|t| serde_json::from_str::<Vec<Value>>(&t).ok()).into_iter().flatten().filter_map(|m| m["name"].as_str().map(String::from)).collect()
}

fn see() -> i32 {
    let all = screens(true);
    let (k, on) = (kept(), lit());
    let list: Vec<Value> = std::thread::scope(|t| {
        let jobs: Vec<_> = all.iter().map(|s| { let (k, on) = (&k, &on); t.spawn(move || show(s, &s.bus.map(|b| held(b, &[LIGHT, CONTRAST, PRESET, RED])).unwrap_or_default(), k, on)) }).collect();
        jobs.into_iter().filter_map(|j| j.join().ok()).collect()
    });
    emit(&json!({
        "screens": list, "far": on.iter().filter(|n| !all.iter().any(|s| s.port == **n)).count(), "light": wanted(&k), "tool": which("ddcutil"),
        "tint": capture(Command::new("pgrep").args(["-x", "hyprsunset"]), Duration::from_secs(3)).is_some_and(|r| r.0),
    }));
    0
}

fn tell(s: &Screen, step: &str, more: Value) {
    let mut v = json!({ "screen": s.id, "step": step });
    if let (Some(v), Some(m)) = (v.as_object_mut(), more.as_object()) {
        v.extend(m.clone());
    }
    emit(&v);
}

const ALL: [u8; 6] = [LIGHT, CONTRAST, PRESET, RED, GREEN, BLUE];

fn calibrate(only: Option<&str>) -> i32 {
    let _one = lock();
    let mut all = screens(true);
    all.retain(|s| only.is_none_or(|o| o == s.id || o == s.port));
    if all.is_empty() {
        emit(&json!({ "step": "none" }));
        return 1;
    }
    let mut k = kept();
    let want = wanted(&k);
    // First its own colours, aimed at the Mac's by what the panel reaches.
    let colour = crate::command::colours("auto").is_ok();
    let done: Vec<(String, Option<(Held, Held)>)> = std::thread::scope(|t| {
        let k = &k;
        let jobs: Vec<_> = all.iter().map(|s| t.spawn(move || {
            tell(s, "read", json!({ "covers": covers(&s.prims), "peak": s.peak.round() as i64, "said": s.said }));
            tell(s, "colour", json!({ "ok": colour }));
            let Some(bus) = s.bus else {
                tell(s, "done", json!({ "hears": false }));
                return (s.id.clone(), None);
            };
            let has = held(bus, &ALL);
            if !has.contains_key(&LIGHT) {
                tell(s, "done", json!({ "hears": false }));
                return (s.id.clone(), None);
            }
            let whites = if has.contains_key(&PRESET) { presets(&ddc(&["--bus", &bus.to_string(), "capabilities"], 12).unwrap_or_default()) } else { vec![] };
            let todo = plan(s, &has, &whites, want);
            for (code, step) in [(PRESET, "white"), (CONTRAST, "contrast"), (LIGHT, "light")] {
                let Some(now) = has.get(&code) else { continue };
                let to = todo.iter().find(|t| t.0 == code).map(|t| t.1);
                let took = to.is_none_or(|v| write(bus, code, v));
                let say = |v: i64| match code { LIGHT => to_light(s.peak, v, now.1), CONTRAST => v * 100 / now.1, _ => v };
                let after = if took { to.unwrap_or(now.0) } else { held(bus, &[code]).get(&code).map_or(now.0, |h| h.0) };
                // White: whether it has one of its own to choose, and not a number that says nothing.
                let fixed = code == PRESET && !(whites.contains(&D65) && whites.contains(&now.0));
                tell(s, step, json!({ "from": say(now.0), "to": say(after), "ok": took, "fixed": fixed }));
            }
            // A white chosen by eye before this stays chosen.
            let old = &k["screens"][&s.id];
            let was = if old["was"].is_object() { unpack(&old["was"]) } else { has };
            if let Some(g) = old["white"].as_i64().filter(|w| *w != 0).and_then(|w| gains(&was, w)) {
                g.iter().for_each(|(c, v)| { write(bus, *c, *v); });
            }
            let now = held(bus, &ALL);
            tell(s, "done", json!({ "hears": true }));
            (s.id.clone(), Some((was, now)))
        })).collect();
        jobs.into_iter().filter_map(|j| j.join().ok()).collect()
    });
    for (id, had) in done {
        let Some((was, now)) = had else { continue };
        let white = k["screens"][&id]["white"].as_i64().unwrap_or(0);
        k["screens"][&id] = json!({ "was": pack(&was), "is": pack(&now), "white": white });
    }
    keep(&k);
    emit(&json!({ "step": "end" }));
    0
}

/// Gives back what each one had. The preset goes first: choosing one changes the gains.
fn undo(only: Option<&str>) -> i32 {
    let _one = lock();
    let mut k = kept();
    let mut bad = 0;
    for s in screens(true).iter().filter(|s| only.is_none_or(|o| o == s.id || o == s.port)) {
        let (Some(bus), was) = (s.bus, unpack(&k["screens"][&s.id]["was"])) else { continue };
        if was.is_empty() {
            continue;
        }
        let now = held(bus, &ALL);
        let mut fine = true;
        for code in [PRESET, RED, GREEN, BLUE, CONTRAST, LIGHT] {
            if let Some((v, _)) = was.get(&code) {
                if now.get(&code).is_some_and(|n| n.0 != *v) && !write(bus, code, *v) {
                    fine = false;
                }
            }
        }
        if fine {
            k["screens"].as_object_mut().map(|m| m.remove(&s.id));
        } else {
            bad += 1;
        }
        tell(s, "back", json!({ "ok": fine }));
    }
    if k["screens"].as_object().is_none_or(Map::is_empty) {
        k = json!({});
    }
    keep(&k);
    (bad > 0) as i32
}

/// The same light everywhere, so that going from one screen to the other is not a jump.
fn bright(word: &str) -> i32 {
    let _one = lock();
    let mut k = kept();
    let Ok(n) = word.parse::<i64>() else { return 2 };
    let to = (if word.starts_with(['+', '-']) { wanted(&k) + n } else { n }).clamp(LEAST, 400);
    k["light"] = json!(to);
    // What each one had is written down before the first change, also when this comes before any calibration.
    for s in screens(true) {
        if let Some(bus) = s.bus.filter(|_| !k["screens"][&s.id]["was"].is_object()) {
            let now = held(bus, &ALL);
            if now.contains_key(&LIGHT) {
                k["screens"][&s.id] = json!({ "was": pack(&now), "is": pack(&now), "white": 0 });
            }
        }
    }
    keep(&k);
    again(&k, false)
}

fn again(k: &Value, whole: bool) -> i32 {
    let want = wanted(k);
    std::thread::scope(|t| {
        for s in screens(true) {
            t.spawn(move || {
                let Some(bus) = s.bus else { return };
                let is = unpack(&k["screens"][&s.id]["is"]);
                let Some((now, most)) = held(bus, &[LIGHT]).get(&LIGHT).copied() else { return };
                let to = to_dial(s.peak, reach(s.peak, want), most);
                if now != to {
                    write(bus, LIGHT, to);
                }
                if whole && !is.is_empty() {
                    let now = held(bus, &ALL);
                    for c in [PRESET, RED, GREEN, BLUE, CONTRAST] {
                        if let (Some(a), Some(b)) = (now.get(&c), is.get(&c)) {
                            if a.0 != b.0 {
                                write(bus, c, b.0);
                            }
                        }
                    }
                }
                tell(&s, "light", json!({ "to": to_light(s.peak, to, most) }));
            });
        }
    });
    0
}

fn white(who: &str, word: &str) -> i32 {
    let _one = lock();
    let Ok(n) = word.parse::<i64>() else { return 2 };
    let n = n.clamp(-20, 20);
    let mut k = kept();
    let all = screens(true);
    let Some((s, bus)) = all.iter().find(|s| s.id == who || s.port == who).and_then(|s| Some((s, s.bus?))) else { return 1 };
    let now = held(bus, &ALL);
    let was = Some(unpack(&k["screens"][&s.id]["was"])).filter(|w| !w.is_empty()).unwrap_or_else(|| now.clone());
    let Some(g) = gains(&was, n) else { return 1 };
    let took = g.iter().all(|(c, v)| now.get(c).is_some_and(|h| h.0 == *v) || write(bus, *c, *v));
    let is = held(bus, &ALL);
    k["screens"][&s.id] = json!({ "was": pack(&was), "is": pack(&is), "white": n });
    keep(&k);
    tell(s, "white", json!({ "to": n, "ok": took }));
    !took as i32
}

pub fn run(args: &[String]) -> i32 {
    let a = |i: usize| args.get(i).map(String::as_str);
    match (a(0), a(1)) {
        (None | Some("list"), _) => see(),
        (Some("calibrate"), who) => calibrate(who),
        (Some("undo"), who) => undo(who),
        (Some("light"), Some(n)) => bright(n),
        (Some("white"), Some(who)) => a(2).map_or(2, |n| white(who, n)),
        (Some("apply"), _) => { let _one = lock(); again(&kept(), true) }
        _ => {
            eprintln!("usage: screens list | calibrate [screen] | undo [screen] | light N | white SCREEN N | apply");
            2
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::colors::SRGB;

    fn screen(maker: &str, peak: f64) -> Screen {
        Screen { id: "a".into(), port: "DP-1".into(), name: "".into(), maker: maker.into(), inches: 27.0, wide: 1920, tall: 1080, prims: SRGB, peak, said: true, inside: false, bus: None }
    }
    fn has(all: &[(u8, i64, i64)]) -> Held {
        all.iter().map(|(c, v, m)| (*c, (*v, *m))).collect()
    }

    #[test]
    fn the_same_light_on_two_different_screens() {
        // Found by hand on two real ones, long before this.
        assert_eq!(to_dial(301.83, 190, 100), 54);
        assert_eq!(to_dial(250.0, 190, 100), 70);
        for (peak, most) in [(250.0, 100), (301.83, 100), (400.0, 255)] {
            let d = to_dial(peak, 190, most);
            assert!((to_light(peak, d, most) - 190).abs() <= 2);
        }
        assert_eq!(to_dial(150.0, reach(150.0, 190), 100), 93);
        assert_eq!(to_dial(300.0, 10, 100), 0);
    }

    #[test]
    fn only_what_is_out_of_place_is_written() {
        let s = screen("GSM", 250.0);
        assert!(plan(&s, &has(&[(LIGHT, 70, 100), (CONTRAST, 70, 100), (PRESET, 5, 0)]), &[1, 5, 8], 190).is_empty());
        assert_eq!(plan(&s, &has(&[(LIGHT, 100, 100), (CONTRAST, 100, 100), (PRESET, 8, 0)]), &[1, 5, 8], 190), [(LIGHT, 70), (CONTRAST, 70), (PRESET, 5)]);
        // It answers with a white that it does not offer: it is not listening.
        assert!(plan(&s, &has(&[(PRESET, 0xde, 0)]), &[1, 5, 8], 190).is_empty());
        assert_eq!(plan(&screen("DEL", 250.0), &has(&[(CONTRAST, 30, 100)]), &[], 190), [(CONTRAST, 75)]);
    }

    #[test]
    fn white_by_eye_only_takes_light_away() {
        let w = has(&[(RED, 50, 100), (GREEN, 50, 100), (BLUE, 50, 100)]);
        assert_eq!(gains(&w, 0), Some([(RED, 50), (GREEN, 50), (BLUE, 50)]));
        assert_eq!(gains(&w, -6), Some([(RED, 50), (GREEN, 48), (BLUE, 44)]));
        assert_eq!(gains(&w, 6), Some([(RED, 44), (GREEN, 48), (BLUE, 50)]));
        assert_eq!(gains(&has(&[(RED, 50, 100)]), 3), None);
    }

    #[test]
    fn colours_it_shares_with_a_mac() {
        assert_eq!(covers(&colors::P3), 100);
        // Known for every sRGB screen.
        assert_eq!(covers(&SRGB), 74);
        // Wider than a Mac on one side does not make up for the other.
        assert_eq!(covers(&[(0.70, 0.30), (0.17, 0.79), (0.13, 0.05)]), 100);
        assert!(covers(&[(0.72, 0.28), (0.30, 0.60), (0.15, 0.06)]) < 85);
        // Told the other way around it is the same triangle.
        assert_eq!(covers(&[SRGB[2], SRGB[1], SRGB[0]]), 74);
    }

    #[test]
    fn answers_of_the_monitor() {
        assert_eq!(line("VCP 10 C 54 100"), Some((LIGHT, (54, 100))));
        assert_eq!(line("VCP 14 SNC x05"), Some((PRESET, (5, 0))));
        assert_eq!(line("VCP 12 ERR"), None);
        assert_eq!(line("VCP 10 C 54 0"), None);
        assert_eq!(presets("   Feature: 12 (Contrast)\n   Feature: 14 (Select color preset)\n      Values:\n         01: sRGB\n         05: 6500 K\n         0b: User 1\n   Feature: CC (x)\n      Values:\n         02: English\n"), [1, 5, 11]);
        assert_eq!(unpack(&pack(&has(&[(LIGHT, 54, 100), (PRESET, 5, 0)]))), has(&[(LIGHT, 54, 100), (PRESET, 5, 0)]));
    }

    #[test]
    fn light_from_the_block_of_the_screen() {
        let mut e = vec![0u8; 256];
        e[128] = 2;
        e[130] = 4 + 7;
        e[132..139].copy_from_slice(&[0xe6, 6, 1, 1, 0x53, 0x53, 0x50]);
        assert_eq!(light(&e).map(|v| v.round()), Some(302.0));
        // A screen that flashes to 1000 is taken for what it holds.
        e[136] = 138;
        assert_eq!(light(&e).map(|v| v.round()), Some(302.0));
        // A block cut short says nothing, and does not go past its end.
        e[130] = 127;
        e[132] = 0xff;
        assert_eq!(light(&e[..140]), None);
        assert_eq!(light(&[0; 128]), None);
    }
}
