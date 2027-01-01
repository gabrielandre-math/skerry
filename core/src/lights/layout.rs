// What a keyboard looks like: how big it is, which keys it has and what is printed on them. The keyboard itself is asked
// first; what it does not tell comes from what it is known to be, and only then from what its name, the keys it declares,
// its country and the layout in use make likely. A guess says that it is one, and a few key presses settle it.
use super::hid::Node;
use crate::util::{hypr, read};
use serde_json::{Map, Value, json};
use std::collections::HashSet;

/// One key, in widths of a key; the second box is the other half of a key that is not a rectangle, from the corner of the first.
#[derive(Clone, Debug, PartialEq)]
pub struct Key { pub code: i32, pub x: f32, pub y: f32, pub w: f32, pub h: f32, pub more: Option<[f32; 4]> }
#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Kind { Ansi, Iso, Abnt, Jis }
#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Size { S60, S65, S75, Tkl, S96, Full, Lap }

const SIZES: [(Size, &str); 7] = [(Size::S60, "60"), (Size::S65, "65"), (Size::S75, "75"), (Size::Tkl, "tkl"), (Size::S96, "96"), (Size::Full, "full"), (Size::Lap, "lap")];
const KINDS: [(Kind, &str); 4] = [(Kind::Ansi, "ansi"), (Kind::Iso, "iso"), (Kind::Abnt, "abnt"), (Kind::Jis, "jis")];
pub fn size(s: &str) -> Option<Size> { SIZES.iter().find(|x| x.1 == s).map(|x| x.0) }
pub fn kind(s: &str) -> Option<Kind> { KINDS.iter().find(|x| x.1 == s).map(|x| x.0) }
fn word<T: PartialEq + Copy>(all: &[(T, &'static str)], t: T) -> &'static str { all.iter().find(|x| x.0 == t).map_or("", |x| x.1) }

/// A key with nothing known about it, as the one that changes the layer.
pub const FN: i32 = -1;

// ---- the usual keyboards

pub fn usual(size: Size, kind: Kind) -> Vec<Key> {
    let mut all: Vec<Key> = Vec::new();
    let mut row = |x: f32, y: f32, h: f32, keys: &[(i32, f32)]| {
        let mut x = x;
        for (code, w) in keys {
            // No code at all is only the space between two keys.
            if *code != 0 { all.push(Key { code: *code, x, y, w: *w, h, more: None }) }
            x += w;
        }
    };
    let ones = |codes: &[i32]| codes.iter().map(|c| (*c, 1.0)).collect::<Vec<_>>();
    let letters = |s: &str| s.bytes().map(|b| ((b - b'A') as i32 + 4, 1.0)).collect::<Vec<_>>();
    let small = matches!(size, Size::S60 | Size::S65);
    let lap = size == Size::Lap;
    let f = |a: i32| ones(&[a, a + 1, a + 2, a + 3]);
    let top = if small { 0.0 } else if lap { 0.7 } else { 1.25 };
    match size {
        Size::S60 | Size::S65 => {}
        Size::Lap => row(0.0, 0.0, 0.7, &[vec![(41, 1.0)], f(58), f(62), f(66), ones(&[70, 76])].concat()),
        Size::S75 => row(0.0, 0.0, 1.0, &[vec![(41, 1.0), (0, 0.5)], f(58), vec![(0, 0.25)], f(62), vec![(0, 0.25)], f(66), vec![(0, 0.25)], ones(&[70, 76])].concat()),
        Size::S96 => row(0.0, 0.0, 1.0, &[vec![(41, 1.0), (0, 1.0)], f(58), vec![(0, 0.5)], f(62), vec![(0, 0.5)], f(66), ones(&[76, 74, 77, 75])].concat()),
        Size::Tkl | Size::Full => row(0.0, 0.0, 1.0, &[vec![(41, 1.0), (0, 1.0)], f(58), vec![(0, 0.5)], f(62), vec![(0, 0.5)], f(66), vec![(0, 0.25)], ones(&[70, 71, 72])].concat()),
    }
    // The five rows that they all have.
    let first = if small { 41 } else { 53 };
    let digits = [vec![(first, 1.0)], ones(&[30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 45, 46])].concat();
    row(0.0, top, 1.0, &[digits, if kind == Kind::Jis { ones(&[137, 42]) } else { vec![(42, 2.0)] }].concat());
    let ansi = kind == Kind::Ansi;
    row(0.0, top + 1.0, 1.0, &[vec![(43, 1.5)], letters("QWERTYUIOP"), ones(&[47, 48]), if ansi { vec![(49, 1.5)] } else { vec![] }].concat());
    row(0.0, top + 2.0, 1.0, &[vec![(57, 1.75)], letters("ASDFGHJKL"), ones(&[51, 52]), if ansi { vec![(40, 2.25)] } else { vec![(50, 1.0)] }].concat());
    let (shift, extra) = (if matches!(kind, Kind::Iso | Kind::Abnt) { vec![(225, 1.25), (100, 1.0)] } else { vec![(225, 2.25)] }, if matches!(kind, Kind::Abnt | Kind::Jis) { vec![(135, 1.0)] } else { vec![] });
    // Where the arrows are tucked in, the shift gives way to the one that goes up.
    let tucked = matches!(size, Size::S65 | Size::S75 | Size::S96);
    let end = 2.75 - extra.len() as f32 - if tucked { 1.0 } else { 0.0 };
    row(0.0, top + 3.0, 1.0, &[shift, letters("ZXCVBNM"), ones(&[54, 55, 56]), extra, vec![(229, end)], if tucked { vec![(82, 1.0)] } else { vec![] }].concat());
    let space = |w: f32| if kind == Kind::Jis { vec![(139, 1.0), (44, w - 3.0), (138, 1.0), (136, 1.0)] } else { vec![(44, w)] };
    let sides = vec![(224, 1.25), (227, 1.25), (226, 1.25)];
    let y = top + 4.0;
    match size {
        Size::S60 | Size::Tkl | Size::Full => row(0.0, y, 1.0, &[sides, space(6.25), vec![(230, 1.25), (231, 1.25), (101, 1.25), (228, 1.25)]].concat()),
        Size::S65 | Size::S75 => row(0.0, y, 1.0, &[sides, space(6.25), ones(&[230, FN, 228, 80, 81, 79])].concat()),
        Size::S96 => row(0.0, y, 1.0, &[sides, space(6.25), ones(&[230, FN, 228, 80, 81, 79])].concat()),
        Size::Lap => {
            row(0.0, y, 1.0, &[vec![(224, 1.25), (FN, 1.0), (227, 1.0), (226, 1.25)], space(5.25), vec![(230, 1.25), (228, 1.0)]].concat());
            row(12.0, y + 0.5, 0.5, &ones(&[80, 81, 79]));
            row(13.0, y, 0.5, &ones(&[82]));
        }
    }
    match size {
        Size::S65 => for (n, c) in [76, 75, 78, 77].into_iter().enumerate() { row(15.0, top + n as f32, 1.0, &ones(&[c])) },
        Size::S75 => for (n, c) in [74, 75, 78, 77].into_iter().enumerate() { row(15.0, top + n as f32, 1.0, &ones(&[c])) },
        Size::Tkl | Size::Full => {
            row(15.25, top, 1.0, &ones(&[73, 74, 75]));
            row(15.25, top + 1.0, 1.0, &ones(&[76, 77, 78]));
            row(16.25, top + 3.0, 1.0, &ones(&[82]));
            row(15.25, y, 1.0, &ones(&[80, 81, 79]));
        }
        _ => {}
    }
    if matches!(size, Size::S96 | Size::Full) {
        let x = if size == Size::Full { 18.5 } else { 15.0 };
        for (n, r) in [[83, 84, 85, 86], [95, 96, 97, 0], [92, 93, 94, 0], [89, 90, 91, 0]].iter().enumerate() { row(x, top + n as f32, 1.0, &ones(r)) }
        row(x + 3.0, top + 1.0, 2.0, &ones(&[87]));
        row(x + 3.0, top + 3.0, 2.0, &ones(&[88]));
        if size == Size::Full { row(x, y, 1.0, &[(98, 2.0), (99, 1.0)]) } else { row(x + 1.0, y, 1.0, &ones(&[98, 99])) }
    }
    // An Enter that takes two rows: wide above, narrower below.
    if !ansi { all.push(Key { code: 40, x: 13.5, y: top + 1.0, w: 1.5, h: 1.0, more: Some([0.25, 0.0, 1.25, 2.0]) }) }
    all
}

/// Which of the usual ones has these keys.
pub fn closest(codes: &HashSet<i32>) -> (Size, Kind) {
    let has = |c: i32| codes.contains(&c);
    let size = if has(89) || has(95) { if has(71) || has(72) { Size::Full } else { Size::S96 } } else if has(71) || has(72) { Size::Tkl } else if has(58) { Size::S75 } else if has(82) { Size::S65 } else { Size::S60 };
    let kind = match (has(100), has(135)) { (true, true) => Kind::Abnt, (true, false) => Kind::Iso, (false, true) => Kind::Jis, _ if has(137) || has(138) => Kind::Jis, _ => Kind::Ansi };
    (size, kind)
}

/// From the place of the lamp under each key, in thousandths of a millimeter: a key is 19.05 mm away from the next.
pub fn from_lamps(spots: &[(i32, f32, f32)]) -> Vec<Key> {
    const ONE: f32 = 19050.0;
    let mut mean: Vec<(i32, f32, f32, f32)> = Vec::new();
    for (code, x, y) in spots.iter().filter(|s| s.0 > 3) {
        // A long key may have more than one lamp.
        match mean.iter_mut().find(|m| m.0 == *code) { Some(m) => { m.1 += x; m.2 += y; m.3 += 1.0 } None => mean.push((*code, *x, *y, 1.0)) }
    }
    let mut keys: Vec<(i32, f32, f32)> = mean.iter().map(|m| (m.0, m.1 / m.3 / ONE, m.2 / m.3 / ONE)).collect();
    keys.sort_by(|a, b| a.2.total_cmp(&b.2));
    let mut out: Vec<Key> = Vec::new();
    // The keys that are always one wide say where the others begin and end, and the first of them where the keyboard begins.
    let one = |c: i32| matches!(c, 4..=39 | 41 | 45..=48 | 51..=56 | 58..=86 | 89..=97 | 99 | 100 | 135 | 137);
    let begin = keys.iter().filter(|k| one(k.0)).map(|k| k.1 - 0.5).min_by(f32::total_cmp);
    for row in keys.chunk_by(|a, b| b.2 - a.2 < 0.3) {
        let mut row = row.to_vec();
        row.sort_by(|a, b| a.1.total_cmp(&b.1));
        let widths: Vec<f32> = row.iter().map(|k| if one(k.0) { 1.0 } else { 0.0 }).collect();
        let mut edge = begin;
        for n in 0..row.len() {
            let (code, x, y) = row[n];
            let after = (n + 1 < row.len() && widths[n + 1] > 0.0).then(|| row[n + 1].1 - 0.5);
            let limit = match code { 44 => 7.5, 42 | 40 | 225 | 229 | 98 => 3.0, _ => 2.25 };
            let fits = |w: f32| (0.9..=limit).contains(&w).then_some((w * 4.0).round() / 4.0);
            let w = if widths[n] > 0.0 { 1.0 } else {
                let left = edge.and_then(|e| fits(2.0 * (x - e)));
                let right = after.and_then(|a| fits(2.0 * (a - x)));
                // The nearer neighbour is the one that touches.
                match (left, right) { (Some(a), Some(b)) => a.min(b), (a, b) => a.or(b).unwrap_or(1.0) }
            };
            edge = Some(x + w / 2.0);
            out.push(Key { code, x: x - w / 2.0, y: y - 0.5, w, h: 1.0, more: None });
        }
    }
    let (x, y) = out.iter().fold((f32::MAX, f32::MAX), |m, k| (m.0.min(k.x), m.1.min(k.y)));
    for k in &mut out { (k.x, k.y) = (((k.x - x) * 20.0).round() / 20.0, ((k.y - y) * 20.0).round() / 20.0) }
    out
}

// ---- what makes one or the other likely

/// The number of keys, or the share of a whole keyboard, that makers put in the name.
pub fn by_name(name: &str) -> Option<Size> {
    let low = name.to_lowercase();
    let has = |w: &str| low.split(|c: char| !c.is_ascii_alphanumeric()).any(|p| p == w);
    if has("tkl") || low.contains("tenkeyless") { return Some(Size::Tkl) }
    if low.contains("full size") || low.contains("full-size") || has("fullsize") { return Some(Size::Full) }
    low.split(|c: char| !c.is_ascii_digit()).filter(|d| (2..=4).contains(&d.len())).find_map(|d| {
        let n: u32 = d.parse().ok()?;
        // In a number of four the series comes before the size; one of three is only a size near a hundred.
        let n = match d.len() { 4 if (100..=109).contains(&(n % 1000)) => n % 1000, 4 => n % 100, _ => n };
        Some(match n { 60..=64 => Size::S60, 65..=69 => Size::S65, 75 | 81..=84 => Size::S75, 80 | 87..=89 => Size::Tkl, 96..=100 => Size::S96, 104..=109 => Size::Full, _ => return None })
    })
}
/// The country that the keyboard gives, which most leave empty.
fn by_country(n: u8) -> Option<Kind> { Some(match n { 0 => return None, 15 => Kind::Jis, 16 | 23 | 30 | 33 => Kind::Ansi, _ => Kind::Iso }) }
fn by_layout(layout: &str) -> Kind {
    match layout { "br" => Kind::Abnt, "jp" => Kind::Jis, "us" | "ru" | "ua" | "pl" | "kr" | "cn" | "tw" | "in" | "th" | "vn" | "il" | "ara" | "ir" | "au" | "ph" | "my" | "id" | "" => Kind::Ansi, _ => Kind::Iso }
}
fn country(whole: &str) -> u8 {
    let b = std::fs::read(format!("{whole}/descriptors")).unwrap_or_default();
    let (mut i, mut typed, mut found) = (0, false, 0);
    while i + 8 < b.len() && b[i] > 1 {
        if b[i + 1] == 4 { typed = b[i + 5] == 3 && b[i + 7] == 1 }
        if b[i + 1] == 0x21 && typed && found == 0 { found = b[i + 4] }
        i += b[i] as usize;
    }
    found
}
/// Whether any part of the keyboard says it can send this key. Most say they can send them all, so only a no means something.
fn sends(parts: &[&Node], key: usize) -> bool {
    let mut told = false;
    let mut yes = false;
    for n in parts {
        let at = format!("/sys/class/hidraw/{}/device/input", n.dev.trim_start_matches("/dev/"));
        for e in std::fs::read_dir(at).into_iter().flatten().flatten() {
            let bits = read(&e.path().join("capabilities/key").to_string_lossy());
            let words: Vec<u64> = bits.split_whitespace().rev().filter_map(|w| u64::from_str_radix(w, 16).ok()).collect();
            let bit = |k: usize| words.get(k / 64).is_some_and(|w| w >> (k % 64) & 1 == 1);
            if bit(30) { told = true; yes |= bit(key) }
        }
    }
    yes || !told
}
/// The layout in use for this keyboard, or for the main one.
pub fn layout(name: &str) -> (String, String) {
    let all: Value = hypr("j/devices").and_then(|t| serde_json::from_str(&t).ok()).unwrap_or_default();
    let all = all["keyboards"].as_array().cloned().unwrap_or_default();
    let low = super::plain(name);
    let k = all.iter().find(|k| !low.is_empty() && k["name"].as_str().is_some_and(|n| n.starts_with(&low))).or_else(|| all.iter().find(|k| k["main"] == true));
    let of = |w: &str| k.and_then(|k| k[w].as_str()).unwrap_or("").split(',').next().unwrap_or("").to_string();
    (of("layout"), of("variant"))
}
pub fn guess(name: &str, parts: &[&Node], own: bool) -> (Size, Kind) {
    let pad = parts.is_empty() || sends(parts, 79);
    let mut size = if own { Size::Lap } else { by_name(name).unwrap_or(Size::Full) };
    if !pad && matches!(size, Size::Full | Size::S96) { size = Size::Tkl }
    let mut kind = parts.first().and_then(|n| by_country(country(&n.whole))).unwrap_or_else(|| by_layout(&layout(name).0));
    if matches!(kind, Kind::Abnt | Kind::Jis) && !parts.is_empty() && !sends(parts, 89) { kind = Kind::Ansi }
    (size, kind)
}

// ---- what is printed on the keys, as the layout of the system has it

const PRINTED: [(u32, u32); 50] = [(4, 30), (5, 48), (6, 46), (7, 32), (8, 18), (9, 33), (10, 34), (11, 35), (12, 23), (13, 36), (14, 37), (15, 38), (16, 50), (17, 49), (18, 24), (19, 25), (20, 16), (21, 19), (22, 31), (23, 20), (24, 22), (25, 47), (26, 17), (27, 45), (28, 21), (29, 44),
    (30, 2), (31, 3), (32, 4), (33, 5), (34, 6), (35, 7), (36, 8), (37, 9), (38, 10), (39, 11), (45, 12), (46, 13), (47, 26), (48, 27), (49, 43), (50, 43), (51, 39), (52, 40), (53, 41), (54, 51), (55, 52), (56, 53), (100, 86), (135, 89)];

pub fn letters(layout: &str, variant: &str) -> Map<String, Value> {
    use std::ffi::{CString, c_char, c_int, c_void};
    #[repr(C)]
    struct Names { rules: *const c_char, model: *const c_char, layout: *const c_char, variant: *const c_char, options: *const c_char }
    let mut out = Map::new();
    let (Ok(l), Ok(v)) = (CString::new(layout), CString::new(variant)) else { return out };
    unsafe {
        // The library is the one that the compositor itself uses, so it is always there.
        let lib = libc::dlopen(c"libxkbcommon.so.0".as_ptr(), libc::RTLD_NOW);
        if lib.is_null() { return out }
        macro_rules! of { ($n:literal, $t:ty) => {{ let p = libc::dlsym(lib, $n.as_ptr()); if p.is_null() { return out } std::mem::transmute::<*mut c_void, $t>(p) }} }
        let context = of!(c"xkb_context_new", extern "C" fn(c_int) -> *mut c_void)(0);
        if context.is_null() { return out }
        let names = Names { rules: std::ptr::null(), model: std::ptr::null(), layout: l.as_ptr(), variant: v.as_ptr(), options: std::ptr::null() };
        let map = of!(c"xkb_keymap_new_from_names", extern "C" fn(*mut c_void, *const Names, c_int) -> *mut c_void)(context, &names, 0);
        if map.is_null() { return out }
        let syms = of!(c"xkb_keymap_key_get_syms_by_level", extern "C" fn(*mut c_void, u32, u32, u32, *mut *const u32) -> c_int);
        let text = of!(c"xkb_keysym_to_utf32", extern "C" fn(u32) -> u32);
        for (code, key) in PRINTED {
            let at = |level: u32| {
                let mut p: *const u32 = std::ptr::null();
                if syms(map, key + 8, 0, level, &mut p) < 1 { return None }
                let s = *p;
                // An accent that waits for its letter has no text of its own.
                let dead = "`´^~¯˘˙¨°˝ˇ¸˛".chars().nth(s.wrapping_sub(0xfe50) as usize);
                dead.or_else(|| char::from_u32(text(s)).filter(|c| !c.is_control()))
            };
            let Some(low) = at(0) else { continue };
            let high = at(1);
            // A letter is printed once, and as a capital.
            let one = high.filter(|h| low.is_alphabetic() && h.is_alphabetic());
            let said: Vec<String> = match one { Some(h) => vec![h.to_string()], None => [Some(low), high].into_iter().flatten().map(String::from).collect() };
            out.insert(code.to_string(), json!(said));
        }
        // What was opened lives as long as this program, which ends right after.
    }
    out
}

/// A drawing, with everything there is to say about it. Where it comes from: "keyboard", "file", "known", "person" or "guess".
pub fn tell(keys: Vec<Value>, size: Option<Size>, kind: Kind, from: &str, used: &(String, String)) -> Value {
    // An American keyboard has American letters whatever the system makes of them, and so with the others that are of one country.
    let (layout, variant) = match kind { Kind::Ansi => ("us", ""), Kind::Abnt => ("br", ""), Kind::Jis => ("jp", ""), Kind::Iso if by_layout(&used.0) == Kind::Iso => (used.0.as_str(), used.1.as_str()), Kind::Iso => ("gb", "") };
    json!({ "count": keys.iter().filter(|k| k["knob"] != true).count(), "keys": keys, "size": size.map_or("", |s| word(&SIZES, s)), "kind": word(&KINDS, kind), "from": from, "letters": letters(layout, variant) })
}
pub fn plain_keys(keys: &[Key]) -> Vec<Value> {
    keys.iter().map(|k| {
        let mut v = json!({ "x": k.x, "y": k.y, "w": k.w, "h": k.h, "code": k.code.max(0) });
        if k.code == FN { v["fn"] = json!(true) }
        if let Some(m) = k.more { v["more"] = json!(m) }
        v
    }).collect()
}

