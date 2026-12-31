// An accent colour taken from a picture, or nothing when the picture has no colour to speak of.
use std::f64::consts::{PI, TAU};
use std::process::Command;
use std::time::Duration;

const SIDE: usize = 72;

pub fn run(args: &[String]) -> i32 {
    let Some(path) = args.first() else {
        eprintln!("usage: accent <picture> [light]");
        return 1;
    };
    if let Some(c) = colour(path, args.get(1).is_some_and(|a| a == "light")) {
        println!("{c}");
    }
    0
}

fn sinc(x: f64) -> f64 {
    if x == 0.0 { 1.0 } else { (PI * x).sin() / (PI * x) }
}

/// Weights of the source pixels under each of the 72 of the small picture: Lanczos with three lobes.
fn weights(from: usize) -> Vec<(usize, Vec<f32>)> {
    let ratio = from as f64 / SIDE as f64;
    let scale = ratio.max(1.0);
    (0..SIDE).map(|i| {
        let middle = (i as f64 + 0.5) * ratio;
        let first = (middle - 3.0 * scale + 0.5).max(0.0) as usize;
        let last = ((middle + 3.0 * scale + 0.5) as usize).min(from).max(first + 1);
        let w: Vec<f64> = (first..last).map(|p| {
            let x = (p as f64 - middle + 0.5) / scale;
            if x.abs() < 3.0 { sinc(x) * sinc(x / 3.0) } else { 0.0 }
        }).collect();
        let sum: f64 = w.iter().sum();
        (first, w.iter().map(|v| (v / sum) as f32).collect())
    }).collect()
}

/// The picture in 72 by 72 opaque pixels, or nothing when it is of a kind left to ImageMagick.
fn small(path: &str) -> Option<Vec<u8>> {
    let mut r = image::ImageReader::open(path).ok()?.with_guessed_format().ok()?;
    r.no_limits();
    let image::DynamicImage::ImageRgb8(img) = r.decode().ok()? else { return None };
    let (w, h) = (img.width() as usize, img.height() as usize);
    let raw = img.as_raw();
    let (across, down) = (weights(w), weights(h));
    let mut rows = vec![0f32; h * SIDE * 3];
    for (line, out) in raw.chunks_exact(w * 3).zip(rows.chunks_exact_mut(SIDE * 3)) {
        for ((first, ws), o) in across.iter().zip(out.chunks_exact_mut(3)) {
            for (k, p) in ws.iter().zip(line[first * 3..].chunks_exact(3)) {
                for c in 0..3 {
                    o[c] += k * p[c] as f32;
                }
            }
        }
    }
    let mut out = Vec::with_capacity(SIDE * SIDE * 3);
    for (first, ws) in &down {
        let mut sum = [0f32; SIDE * 3];
        for (k, line) in ws.iter().zip(rows[first * SIDE * 3..].chunks_exact(SIDE * 3)) {
            for (s, v) in sum.iter_mut().zip(line) {
                *s += k * v;
            }
        }
        out.extend(sum.iter().map(|v| v.round().clamp(0.0, 255.0) as u8));
    }
    Some(out)
}

pub fn colour(path: &str, light: bool) -> Option<String> {
    let raw = small(path).or_else(|| {
        let mut c = Command::new("magick");
        c.args([&format!("{path}[0]"), "-resize", "72x72!", "-alpha", "off", "-colorspace", "sRGB", "-depth", "8", "rgb:-"]);
        crate::util::capture(&mut c, Duration::from_secs(20)).map(|(_, o, _)| o)
    })?;
    let (mut bins, mut spots) = ([0.0f64; 36], Vec::new());
    for p in raw.chunks_exact(3) {
        let [r, g, b] = [p[0] as f64 / 255.0, p[1] as f64 / 255.0, p[2] as f64 / 255.0];
        let (hi, lo) = (r.max(g).max(b), r.min(g).min(b));
        let span = hi - lo;
        if span < 0.12 {
            continue;
        }
        let l = (hi + lo) / 2.0;
        let s = if l <= 0.5 { span / (hi + lo) } else { span / (2.0 - hi - lo) };
        let h = if r == hi { (g - b) / span } else if g == hi { 2.0 + (b - r) / span } else { 4.0 + (r - g) / span };
        let h = (h / 6.0).rem_euclid(1.0);
        // Strong colour counts, and so does being bright enough to be noticed.
        let w = span.powi(3) * hi.powf(1.5);
        spots.push((h, s, w));
        bins[(h * 36.0) as usize % 36] += w;
    }
    if spots.is_empty() || (spots.len() as f64) < raw.len() as f64 / 3.0 * 0.02 {
        return None;
    }
    let soft: Vec<f64> = (0..36).map(|i| bins[(i + 35) % 36] * 0.6 + bins[i] + bins[(i + 1) % 36] * 0.6).collect();
    let mut best = 0;
    for i in 1..36 {
        if soft[i] > soft[best] { best = i }
    }
    let top = (best as f64 + 0.5) / 36.0;
    let (mut x, mut y, mut sat, mut all) = (0.0, 0.0, 0.0, 0.0);
    for (h, s, w) in spots.iter().filter(|(h, ..)| ((h - top + 0.5).rem_euclid(1.0) - 0.5).abs() < 0.05) {
        x += (h * TAU).cos() * w;
        y += (h * TAU).sin() * w;
        sat += s * w;
        all += w;
    }
    let hue = (y.atan2(x) / TAU).rem_euclid(1.0);
    let (l, s) = (if light { 0.42 } else { 0.72 }, (sat / all).clamp(0.66, 0.85));
    let high = if l <= 0.5 { l * (1.0 + s) } else { l + s - l * s };
    let low = 2.0 * l - high;
    let part = |h: f64| {
        let h = h.rem_euclid(1.0);
        let v = if h < 1.0 / 6.0 { low + (high - low) * h * 6.0 } else if h < 0.5 { high } else if h < 2.0 / 3.0 { low + (high - low) * (2.0 / 3.0 - h) * 6.0 } else { low };
        (v * 255.0).round_ties_even() as u8
    };
    Some(format!("#{:02x}{:02x}{:02x}", part(hue + 1.0 / 3.0), part(hue), part(hue - 1.0 / 3.0)))
}
