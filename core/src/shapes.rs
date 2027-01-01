// How each of these icons is drawn. Names or paths come as arguments; answers {"name": [air, dark, light, x, y, w, h]}:
// the air around one that already is a full square (0..0.3, -1 for any other shape), how much of it is lost on dark and
// on light glass, and the part of the picture that is drawn. Kept in ~/.cache by date, the last answer whole.
use crate::util::{home, md5, save};
use std::collections::HashMap;
use std::io::Write;
use std::os::unix::fs::MetadataExt;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::Mutex;

/// Every picture of a folder by its name without ending. Links are followed, but never round in circles.
fn walk(dir: &Path, above: &mut Vec<(u64, u64)>, found: &mut HashMap<String, Vec<(u64, PathBuf)>>, wanted: &[String]) {
    let Ok(m) = dir.metadata() else { return };
    let me = (m.dev(), m.ino());
    if !m.is_dir() || above.contains(&me) {
        return;
    }
    above.push(me);
    for e in std::fs::read_dir(dir).into_iter().flatten().flatten() {
        let (p, t) = (e.path(), e.file_type());
        let name = e.file_name().to_string_lossy().into_owned();
        let stem = name.strip_suffix(".svg").or_else(|| name.strip_suffix(".png")).filter(|s| wanted.iter().any(|w| w == s));
        if let Some(stem) = stem {
            // A broken link still has the size of the link itself.
            let size = p.metadata().or_else(|_| p.symlink_metadata()).map_or(0, |m| m.len());
            found.entry(stem.to_string()).or_default().push((size, p.clone()));
        }
        if t.is_ok_and(|t| t.is_dir() || t.is_symlink() && p.is_dir()) {
            walk(&p, above, found, wanted);
        }
    }
    above.pop();
}

/// A drawing before a photo, and the heaviest first.
fn best(list: &[(u64, PathBuf)]) -> Option<PathBuf> {
    let mut l: Vec<&(u64, PathBuf)> = list.iter().collect();
    l.sort_by(|a, b| b.cmp(a));
    l.iter().find(|(_, p)| p.extension().is_some_and(|e| e == "svg")).or(l.first()).map(|(_, p)| p.clone())
}

fn piped(mut a: Command, input: Option<&[u8]>) -> Vec<u8> {
    let Ok(mut c) = a.stdin(if input.is_some() { Stdio::piped() } else { Stdio::null() }).stdout(Stdio::piped()).stderr(Stdio::null()).spawn() else { return Vec::new() };
    let mut pipe = c.stdin.take();
    std::thread::scope(|s| {
        s.spawn(move || if let (Some(p), Some(i)) = (&mut pipe, input) { let _ = p.write_all(i); });
        let mut o = Vec::new();
        if let Some(mut r) = c.stdout.take() { let _ = std::io::Read::read_to_end(&mut r, &mut o); }
        let _ = c.wait();
        o
    })
}

/// Measured only once for each picture. The number in the name of what is kept goes up when the way of measuring changes.
fn measure(file: &Path) -> Option<String> {
    let source = if file.extension().is_some_and(|e| e == "svg") {
        let mut c = Command::new("rsvg-convert");
        c.args(["-w", "96", "-h", "96", "-a"]).arg(file);
        piped(c, None)
    } else {
        std::fs::read(file).ok()?
    };
    let mut c = Command::new("timeout");
    c.args(["5", "magick", "-", "-resize", "96x96", "-background", "none", "-gravity", "center", "-extent", "96x96", "miff:-"]);
    let pic = piped(c, Some(&source));
    // A part drawn in one faint tone belongs to the picture; a shadow, which fades, does not.
    let mut c = Command::new("magick");
    c.args(["miff:-", "-alpha", "extract", "-depth", "8", "gray:-"]);
    let mut tones = [0u32; 256];
    for p in piped(c, Some(&pic)) { tones[p as usize] += 1 }
    let faint: u32 = tones[30..=127].iter().sum();
    let flat = faint > 280 && (30..=127).any(|i| tones[i - 1..=i + 1].iter().sum::<u32>() * 2 > faint);
    let mut c = Command::new("magick");
    c.args(["miff:-", "-alpha", "extract", "-threshold", if flat { "11%" } else { "50%" }, "-format", "%[fx:mean] %@ ", "info:"]);
    let shape = piped(c, Some(&pic));
    let mut c = Command::new("magick");
    c.args(["miff:-", "-write", "mpr:p", "+delete", "mpr:p", "-alpha", "off", "-colorspace", "LinearGray", "(", "mpr:p", "-alpha", "extract", "-threshold", "50%", ")", "-compose", "CopyOpacity", "-composite", "-depth", "8", "graya:-"]);
    let (mut n, mut dark, mut light) = (0u32, 0u32, 0u32);
    for p in piped(c, Some(&pic)).chunks_exact(2).filter(|p| p[1] > 127) {
        // Under 1.9 to 1 against the glass a pixel is lost.
        let y = p[0] as f64 / 255.0;
        n += 1;
        dark += (y < 0.289) as u32;
        light += (y > 0.785) as u32;
    }
    let n = n.max(1) as f64;
    Some(format!("{}{:.3} {:.3}\n", String::from_utf8_lossy(&shape), dark as f64 / n, light as f64 / n))
}

fn line(name: &str, kept: &str) -> Option<String> {
    let f: Vec<&str> = kept.lines().next()?.split_whitespace().collect();
    if f.len() < 4 {
        return None;
    }
    let full: f64 = f[0].parse().unwrap_or(0.0);
    let b: Vec<f64> = f[1].split(['x', '+']).map(|v| v.parse().unwrap_or(0.0)).collect();
    let at = |i: usize| b.get(i).copied().unwrap_or(0.0);
    let (mut w, mut h, mut x, mut y, mut air) = (at(0), at(1), at(2), at(3), -1.0);
    if full > 0.995 {
        (air, w, h, x, y) = (0.0, 96.0, 96.0, 0.0, 0.0);
    } else if w >= 60.0 && h >= 60.0 && w / h <= 1.05 && h / w <= 1.05 && full * 96.0 * 96.0 / (w * h) >= 0.915 {
        air = 1.0 - (w + h) / 192.0;
    }
    let mut key = Vec::new();
    crate::util::quote(&mut key, name);
    let (dark, light): (f64, f64) = (f[2].parse().ok()?, f[3].parse().ok()?);
    Some(format!("{}:[{air:.4},{dark},{light},{:.4},{:.4},{:.4},{:.4}]", String::from_utf8_lossy(&key), x / 96.0, y / 96.0, w / 96.0, h / 96.0))
}

pub fn run(names: &[String]) -> i32 {
    let cache = std::env::var("XDG_CACHE_HOME").ok().filter(|s| !s.is_empty()).map_or_else(|| PathBuf::from(home()).join(".cache"), PathBuf::from).join("skerry");
    let kept = cache.join("contrast");
    let _ = std::fs::create_dir_all(&kept);
    let mut files: Vec<Option<PathBuf>> = names.iter().map(|n| n.starts_with('/').then(|| PathBuf::from(n))).collect();
    let h = home();
    for base in [format!("{h}/.local/state/omarchy/current/icons"), format!("{h}/.local/share/icons/hicolor"), "/usr/share/icons/hicolor".into(), "/usr/share/pixmaps".into()] {
        let wanted: Vec<String> = names.iter().zip(&files).filter(|(_, f)| f.is_none()).map(|(n, _)| n.clone()).collect();
        if wanted.is_empty() {
            break;
        }
        let mut found = HashMap::new();
        walk(Path::new(&base), &mut Vec::new(), &mut found, &wanted);
        for (n, f) in names.iter().zip(files.iter_mut()).filter(|(_, f)| f.is_none()) {
            *f = found.get(n).and_then(|l| best(l));
        }
    }
    let work = Mutex::new(names.iter().zip(&files).enumerate());
    let lines = Mutex::new(vec![None; names.len()]);
    let one = || loop {
        let Some((i, (name, file))) = work.lock().ok().and_then(|mut w| w.next()) else { return };
        let Some(m) = file.as_ref().and_then(|f| f.metadata().ok()).filter(|m| m.is_file()) else { continue };
        let Some(file) = file else { continue };
        let note = kept.join(&md5(format!("2 {} {}", file.display(), m.mtime()).as_bytes())[..24]);
        let text = std::fs::read_to_string(&note).ok().or_else(|| {
            let t = measure(file)?;
            let _ = std::fs::write(&note, &t);
            Some(t)
        });
        if let (Some(l), Ok(mut all)) = (text.and_then(|t| line(name, &t)), lines.lock()) {
            all[i] = Some(l);
        }
    };
    // Threads only pay when there is something new to measure.
    if names.len() > 1 && std::fs::read_dir(&kept).map_or(0, |d| d.count()) < names.len() {
        std::thread::scope(|s| for _ in 0..6 { s.spawn(one); });
    } else {
        one();
    }
    let all = format!("{{{}}}\n", lines.into_inner().unwrap_or_default().into_iter().flatten().collect::<Vec<_>>().join(","));
    let _ = save(&cache.join("shapes.json"), all.as_bytes(), ".new");
    print!("{all}");
    0
}
