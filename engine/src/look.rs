//! How a picture looks: light and colour by region, hues, contrast. Enough to say whether two of them belong together.
use image::{DynamicImage, ImageReader, imageops::FilterType};
use serde_json::{Value, json};
use std::path::Path;

const W: usize = 8;
const H: usize = 5;
const HUES: usize = 12;

#[derive(Clone)]
pub struct Look {
    /// OKLab of each region, line by line.
    pub cells: Vec<[f32; 3]>,
    /// Share of each hue, weighted by how coloured it is; the last one is what has no colour.
    pub hues: Vec<f32>,
    pub light: f32,
    pub contrast: f32,
}

pub fn oklab(r: u8, g: u8, b: u8) -> [f32; 3] {
    let f = |c: u8| {
        let c = c as f32 / 255.0;
        if c <= 0.04045 { c / 12.92 } else { ((c + 0.055) / 1.055).powf(2.4) }
    };
    let (r, g, b) = (f(r), f(g), f(b));
    let l = (0.412_221_46 * r + 0.536_332_55 * g + 0.051_445_995 * b).cbrt();
    let m = (0.211_903_5 * r + 0.680_699_5 * g + 0.107_396_96 * b).cbrt();
    let s = (0.088_302_46 * r + 0.281_718_85 * g + 0.629_978_7 * b).cbrt();
    [0.210_454_26 * l + 0.793_617_8 * m - 0.004_072_047 * s, 1.977_998_5 * l - 2.428_592_2 * m + 0.450_593_7 * s, 0.025_904_037 * l + 0.782_771_77 * m - 0.808_675_77 * s]
}

pub fn hex(s: &str) -> Option<[f32; 3]> {
    let n = u32::from_str_radix(s.trim_start_matches('#').get(..6)?, 16).ok()?;
    Some(oklab((n >> 16) as u8, (n >> 8) as u8, n as u8))
}

pub fn open(path: &Path) -> Option<DynamicImage> {
    let mut r = ImageReader::open(path).ok()?.with_guessed_format().ok()?;
    let mut limits = image::Limits::default();
    limits.max_image_width = Some(24000);
    limits.max_image_height = Some(24000);
    limits.max_alloc = Some(1 << 30);
    r.limits(limits);
    r.decode().ok()
}

impl Look {
    pub fn of(path: &Path) -> Option<Look> {
        Some(Look::from(&open(path)?))
    }
    pub fn from(im: &DynamicImage) -> Look {
        let (w, h) = (W * 12, H * 12);
        let small = im.thumbnail_exact(w as u32, h as u32).into_rgb8();
        let mut cells = vec![[0f32; 3]; W * H];
        let mut hues = vec![0f32; HUES + 1];
        let (mut sum, mut sq) = (0f32, 0f32);
        for (x, y, p) in small.enumerate_pixels() {
            let c = oklab(p[0], p[1], p[2]);
            let cell = &mut cells[y as usize / 12 * W + x as usize / 12];
            for i in 0..3 {
                cell[i] += c[i] / 144.0;
            }
            sum += c[0];
            sq += c[0] * c[0];
            let chroma = c[1].hypot(c[2]);
            let strong = (chroma / 0.08).min(1.0);
            let turn = (c[2].atan2(c[1]) / std::f32::consts::TAU + 1.0) * HUES as f32;
            let (a, part) = (turn.floor() as usize, turn.fract());
            hues[a % HUES] += strong * (1.0 - part);
            hues[(a + 1) % HUES] += strong * part;
            hues[HUES] += 1.0 - strong;
        }
        let n = (w * h) as f32;
        hues.iter_mut().for_each(|v| *v /= n);
        let light = sum / n;
        Look { cells, hues, light, contrast: (sq / n - light * light).max(0.0).sqrt() }
    }
    pub fn json(&self) -> Value {
        let r = |v: f32| (v * 1000.0).round() / 1000.0;
        json!({ "cells": self.cells.iter().flatten().map(|v| r(*v)).collect::<Vec<_>>(), "hues": self.hues.iter().map(|v| r(*v)).collect::<Vec<_>>(), "light": r(self.light), "contrast": r(self.contrast) })
    }
    pub fn read(v: &Value) -> Option<Look> {
        let all = |k: &str| v[k].as_array().map(|a| a.iter().filter_map(|x| x.as_f64().map(|x| x as f32)).collect::<Vec<f32>>());
        let cells: Vec<[f32; 3]> = all("cells")?.chunks_exact(3).map(|c| [c[0], c[1], c[2]]).collect();
        let hues = all("hues")?;
        (cells.len() == W * H && hues.len() == HUES + 1).then(|| Look { cells, hues, light: v["light"].as_f64().unwrap_or(0.5) as f32, contrast: v["contrast"].as_f64().unwrap_or(0.2) as f32 })
    }
}

pub struct Palette {
    pub back: [f32; 3],
    pub accent: [f32; 3],
}

/// From 0 to 1: how well a picture sits with the colours of a theme.
pub fn suits(a: &Look, p: &Palette) -> f32 {
    let want = if p.back[0] < 0.5 { 0.38 } else { 0.74 };
    let light = (-(a.light - want).abs() * 3.0).exp();
    let chroma = p.accent[1].hypot(p.accent[2]);
    if chroma < 0.03 {
        return 0.6 * light + 0.4 * a.hues[HUES];
    }
    let turn = (p.accent[2].atan2(p.accent[1]) / std::f32::consts::TAU + 1.0) * HUES as f32;
    let near: f32 = (0..HUES)
        .map(|i| {
            let d = (i as f32 - turn).rem_euclid(HUES as f32);
            a.hues[i] * (1.0 - d.min(HUES as f32 - d) / 2.2).max(0.0)
        })
        .sum();
    0.55 * light + 0.45 * (near / 0.35).min(1.0)
}

/// From 0 to 1: how much two pictures look like the same family.
pub fn alike(a: &Look, b: &Look) -> f32 {
    let far: f32 = a.cells.iter().zip(&b.cells).map(|(p, q)| ((p[0] - q[0]).powi(2) + 2.5 * ((p[1] - q[1]).powi(2) + (p[2] - q[2]).powi(2))).sqrt()).sum::<f32>() / a.cells.len() as f32;
    let same: f32 = a.hues.iter().zip(&b.hues).map(|(p, q)| p.min(*q)).sum::<f32>() / a.hues.iter().sum::<f32>().max(0.01);
    let light = (-((a.light - b.light).abs() * 4.0 + (a.contrast - b.contrast).abs() * 3.0)).exp();
    0.45 * (-far * 4.5).exp() + 0.35 * same.min(1.0) + 0.2 * light
}

/// What is lost when a picture goes through half its size, summed by square blocks, and that half.
fn band(grey: &[f32], w: usize, h: usize, block: usize) -> (Vec<f32>, Vec<f32>, usize, usize) {
    let (hw, hh) = (w / 2, h / 2);
    let mut small = vec![0f32; hw * hh];
    for y in 0..hh {
        for x in 0..hw {
            let i = y * 2 * w + x * 2;
            small[y * hw + x] = (grey[i] + grey[i + 1] + grey[i + w] + grey[i + w + 1]) / 4.0;
        }
    }
    let across = (hw * 2).div_ceil(block);
    let mut sums = vec![0f32; across * (hh * 2).div_ceil(block)];
    for y in 0..hh * 2 {
        let (sy, oy) = (y / 2, if y % 2 == 0 { (y / 2).saturating_sub(1) } else { (y / 2 + 1).min(hh - 1) });
        for x in 0..hw * 2 {
            let (sx, ox) = (x / 2, if x % 2 == 0 { (x / 2).saturating_sub(1) } else { (x / 2 + 1).min(hw - 1) });
            let back = 0.5625 * small[sy * hw + sx] + 0.1875 * (small[sy * hw + ox] + small[oy * hw + sx]) + 0.0625 * small[oy * hw + ox];
            sums[y / block * across + x / block] += (grey[y * w + x] - back).powi(2);
        }
    }
    (sums, small, hw, hh)
}

/// How sharp a picture is at its own size, whatever its subject: in the parts with most outline, the finest detail against the one
/// just above it. A picture that was enlarged has little of the finest; a soft sky does not count against a sharp one.
pub fn detail(grey: &[u8], w: usize, h: usize) -> f32 {
    if w < 256 || h < 256 || grey.len() < w * h {
        return 100.0;
    }
    let all: Vec<f32> = grey[..w * h].iter().map(|v| *v as f32).collect();
    let (fine, half, hw, hh) = band(&all, w, h, 32);
    let (next, _, _, _) = band(&half, hw, hh, 16);
    let mut pairs: Vec<(f32, f32)> = next.into_iter().zip(fine).collect();
    pairs.sort_by(|a, b| b.0.total_cmp(&a.0));
    pairs.truncate((pairs.len() / 12).max(1));
    let (n, f) = pairs.iter().fold((0.0, 0.0), |s, p| (s.0 + p.0 as f64, s.1 + p.1 as f64));
    // The half has a quarter of the dots.
    (100.0 * (f / 4.0 / n.max(1.0)).sqrt()) as f32
}

/// The same measure for a photograph.
pub fn detail_of(im: &DynamicImage) -> f32 {
    let g = if im.width() > 4096 { im.resize(4096, 4096, FilterType::Triangle).into_luma8() } else { im.to_luma8() };
    detail(&g, g.width() as usize, g.height() as usize)
}

#[cfg(test)]
mod tests {
    /// Prints the measure of each picture of a folder: PASTA=... cargo test measure -- --ignored --nocapture
    #[test]
    #[ignore]
    fn measure() {
        for e in std::fs::read_dir(std::env::var("PASTA").unwrap()).unwrap().flatten() {
            if let Some(im) = super::open(&e.path()) {
                println!("{:.2} {}", super::detail_of(&im), e.file_name().to_string_lossy());
            }
        }
    }
}
