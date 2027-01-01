// Colours of the screens, worked out on the graphics card: writes the program Hyprland runs at the end of each frame.
//   auto: colours aim at the Mac's (Display P3), each screen by the primaries of its own panel, read from the EDID.
//   exact: true sRGB everywhere. monitor: nothing changes, each panel shows what it wants.
use crate::util::{home, hypr, md5, save};
use serde_json::{Value, json};
use std::path::{Path, PathBuf};

type M = [[f64; 3]; 3];
pub type Prim = [(f64, f64); 3];
const WHITE: (f64, f64) = (0.3127, 0.3290);
pub const SRGB: Prim = [(0.64, 0.33), (0.30, 0.60), (0.15, 0.06)];
pub const P3: Prim = [(0.68, 0.32), (0.265, 0.69), (0.15, 0.06)];

fn inv(m: &M) -> M {
    let [[a, b, c], [d, e, f], [g, h, i]] = *m;
    let k = a * (e * i - f * h) - b * (d * i - f * g) + c * (d * h - e * g);
    [
        [(e * i - f * h) / k, (c * h - b * i) / k, (b * f - c * e) / k],
        [(f * g - d * i) / k, (a * i - c * g) / k, (c * d - a * f) / k],
        [(d * h - e * g) / k, (b * g - a * h) / k, (a * e - b * d) / k],
    ]
}
fn mul(a: &M, b: &M) -> M {
    std::array::from_fn(|r| std::array::from_fn(|c| (0..3).fold(0.0, |s, k| s + a[r][k] * b[k][c])))
}
fn to_xyz(p: &Prim) -> M {
    let m: M = [std::array::from_fn(|i| p[i].0 / p[i].1), [1.0; 3], std::array::from_fn(|i| (1.0 - p[i].0 - p[i].1) / p[i].1)];
    let w = [WHITE.0 / WHITE.1, 1.0, (1.0 - WHITE.0 - WHITE.1) / WHITE.1];
    let i = inv(&m);
    let s: [f64; 3] = std::array::from_fn(|r| (0..3).fold(0.0, |t, k| t + i[r][k] * w[k]));
    std::array::from_fn(|r| std::array::from_fn(|c| m[r][c] * s[c]))
}
pub fn area(p: &Prim) -> f64 {
    ((p[1].0 - p[0].0) * (p[2].1 - p[0].1) - (p[2].0 - p[0].0) * (p[1].1 - p[0].1)).abs() / 2.0
}

/// Where the system keeps what it knows of the screens; the tests give a computer of their own.
pub fn drm() -> PathBuf {
    PathBuf::from(std::env::var("SKERRY_ROOT").unwrap_or_default() + "/sys/class/drm")
}

/// The name of an output, without the card it hangs on.
pub fn port(folder: &str) -> Option<&str> {
    let (card, name) = folder.split_once('-')?;
    card.strip_prefix("card").is_some_and(|n| !n.is_empty() && n.bytes().all(|b| b.is_ascii_digit())).then_some(name)
}

/// What the panel says of itself. A virtual screen has none: it is watched as video, which is sRGB already.
fn panel(name: &str) -> Option<Prim> {
    let want = std::env::var("SKERRY_EDID").ok().filter(|s| !s.is_empty()).unwrap_or_else(|| name.into());
    std::fs::read_dir(drm()).ok()?.flatten().filter(|d| port(&d.file_name().to_string_lossy()) == Some(&want)).find_map(|d| primaries(&std::fs::read(d.path().join("edid")).ok()?))
}

pub fn primaries(e: &[u8]) -> Option<Prim> {
    if e.len() < 128 {
        return None;
    }
    let bits = |hi: usize, byte: usize, shift: u32| ((e[hi] as u32) << 2 | (e[byte] as u32 >> shift & 3)) as f64 / 1024.0;
    let p = [(bits(27, 25, 6), bits(28, 25, 4)), (bits(29, 25, 2), bits(30, 25, 0)), (bits(31, 26, 6), bits(32, 26, 4))];
    // The EDID lies at times: outside what a real panel reaches, sRGB it is.
    Some(if 0.09 < area(&p) && area(&p) < 0.2 { p } else { SRGB })
}

fn glsl(m: &M) -> String {
    let v: Vec<String> = (0..3).flat_map(|c| (0..3).map(move |r| (r, c))).map(|(r, c)| format!("{:.7}", m[r][c])).collect();
    format!("mat3({})", v.join(", "))
}

pub fn run(args: &[String]) -> i32 {
    match write(args.first().map_or("auto", String::as_str)) {
        Some(_) => 0,
        None => {
            eprintln!("colors: Hyprland did not answer");
            1
        }
    }
}

/// Writes the program and gives its path, empty when no screen needs one.
pub fn write(mode: &str) -> Option<String> {
    let dir = PathBuf::from(home()).join(".cache/skerry/colors");
    std::fs::create_dir_all(&dir).ok()?;
    let mut all: Vec<Value> = serde_json::from_str(&hypr("j/monitors")?).ok()?;
    all.sort_by_key(|m| m["id"].as_i64());
    let word = |m: &Value, k: &str| m[k].as_str().unwrap_or("").to_string();
    let screens: Vec<(i64, String, String, Prim)> = all.iter().filter_map(|m| Some((m["id"].as_i64()?, word(m, "name"), word(m, "model"), panel(&word(m, "name"))?))).collect();
    let mut file = String::new();
    if !screens.is_empty() && mode != "monitor" {
        let cases: Vec<String> = screens.iter().map(|(id, name, _, p)| {
            let own = inv(&to_xyz(p));
            format!("    if (wl_output == {id}) {{ on = true; strength = {}.0; exact = {}; rich = {}; }} // {name}", (mode == "auto") as i32, glsl(&mul(&own, &to_xyz(&SRGB))), glsl(&mul(&own, &to_xyz(&P3))))
        }).collect();
        let text = include_str!("colors.frag").replace("%(note)s", mode).replace("%(steps)s", "255.0").replace("%(cases)s", &cases.join("\n"));
        let path = dir.join(format!("{}.frag", &md5(text.as_bytes())[..12]));
        if !path.exists() {
            save(&path, text.as_bytes(), ".new").ok()?;
        }
        file = path.to_string_lossy().into_owned();
    }
    save(&dir.join("now"), format!("{file}\n").as_bytes(), ".new").ok()?;
    let list: Vec<Value> = screens.iter().map(|(_, n, m, p)| json!({ "name": n, "model": m, "gamut": (100.0 * area(p) / area(&SRGB)).round_ties_even() as i64 })).collect();
    save(Path::new(&dir.join("screens.json")), json!(list).to_string().as_bytes(), ".new").ok()?;
    Some(file)
}
