// Every sound of the desktop, made from nothing but arithmetic: no recording, no sample of anybody.
//   rustc -O make.rs -o /tmp/make && /tmp/make <folder> [name...]
// Things that are struck are banks of modes hit by a felt hammer; the same small room is around all of them.
// The same source always gives the same file. `flac` packs the result; without it the files stay as wav.
use std::f64::consts::{PI, TAU};

const SR: f64 = 48000.0;
type Modes = &'static [(f64, f64, f64)]; // ratio, strength, seconds to fall 60 dB

/// What vibrates: its modes, the pitch where the times are true, the milliseconds of contact, the noise of the touch, the width.
struct Body { modes: Modes, at: f64, touch: f64, knock: f64, wide: f64 }
const WOOD: Body = Body { modes: &[(1.0, 1.0, 0.62), (3.99, 0.5, 0.17), (10.08, 0.32, 0.06), (17.5, 0.16, 0.03)], at: 523.0, touch: 0.9, knock: 0.05, wide: 0.10 };
const GLASS: Body = Body { modes: &[(1.0, 1.0, 1.7), (2.32, 0.13, 1.0), (4.25, 0.16, 0.55), (6.63, 0.10, 0.3), (9.38, 0.05, 0.16)], at: 880.0, touch: 0.42, knock: 0.018, wide: 0.30 };
const BELL: Body = Body { modes: &[(0.5, 0.20, 2.0), (1.0, 1.0, 1.7), (2.0, 0.42, 1.1), (2.77, 0.09, 0.7), (4.08, 0.14, 0.45), (5.41, 0.08, 0.28), (8.1, 0.04, 0.14)], at: 700.0, touch: 0.5, knock: 0.02, wide: 0.28 };
const BLADE: Body = Body { modes: &[(1.0, 1.0, 1.0), (2.0, 0.07, 0.5), (5.43, 0.22, 0.13), (14.7, 0.10, 0.045)], at: 600.0, touch: 0.8, knock: 0.06, wide: 0.14 };
const FELT: Body = Body { modes: &[(1.0, 1.0, 0.75), (2.0, 0.16, 0.34), (3.98, 0.08, 0.12)], at: 440.0, touch: 3.2, knock: 0.02, wide: 0.12 };
const BOX: Body = Body { modes: &[(1.0, 1.0, 0.13), (1.59, 0.62, 0.10), (2.31, 0.45, 0.07), (3.17, 0.32, 0.05), (4.63, 0.2, 0.035)], at: 200.0, touch: 1.4, knock: 0.16, wide: 0.16 };
const LATCH: Body = Body { modes: &[(1.0, 1.0, 0.030), (1.47, 0.8, 0.024), (2.09, 0.7, 0.018), (2.56, 0.5, 0.013), (3.8, 0.35, 0.009)], at: 1800.0, touch: 0.16, knock: 0.35, wide: 0.22 };

// The notes, from the third B flat up: B flat major without the two that quarrel.
const BB2: f64 = 46.0; const EB3: f64 = 51.0; const F3: f64 = 53.0; const G3: f64 = 55.0; const BB3: f64 = 58.0; const C4: f64 = 60.0; const D4: f64 = 62.0; const F4: f64 = 65.0; const G4: f64 = 67.0;
const BB4: f64 = 70.0; const C5: f64 = 72.0; const D5: f64 = 74.0; const F5: f64 = 77.0; const G5: f64 = 79.0; const BB5: f64 = 82.0; const C6: f64 = 84.0; const D6: f64 = 86.0; const F6: f64 = 89.0;
fn hz(note: f64) -> f64 { 440.0 * 2f64.powf((note - 69.0) / 12.0) }

struct Dice(u64);
impl Dice {
    fn next(&mut self) -> f64 {
        self.0 = self.0.wrapping_add(0x9E37_79B9_7F4A_7C15);
        let mut z = self.0;
        z = (z ^ (z >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
        (z ^ (z >> 31)) as f64 / u64::MAX as f64
    }
    fn side(&mut self) -> f64 { self.next() * 2.0 - 1.0 }
    fn within(&mut self, a: f64, b: f64) -> f64 { a + (b - a) * self.next() }
}

/// A band of noise whose middle may move.
struct Band { low: f64, mid: f64 }
impl Band {
    fn pass(&mut self, x: f64, freq: f64, q: f64) -> f64 {
        let g = (PI * (freq / SR).min(0.45)).tan();
        let k = 1.0 / q;
        let high = (x - (k + g) * self.mid - self.low) / (1.0 + g * (g + k));
        let mid = g * high + self.mid;
        let low = g * mid + self.low;
        self.mid = g * high + mid;
        self.low = g * mid + low;
        mid * k
    }
}

struct Tape { l: Vec<f64>, r: Vec<f64>, dice: Dice }
impl Tape {
    fn new(seed: u64) -> Tape { Tape { l: vec![], r: vec![], dice: Dice(seed) } }
    fn room_for(&mut self, n: usize) { if self.l.len() < n { self.l.resize(n, 0.0); self.r.resize(n, 0.0) } }
    fn put(&mut self, i: usize, v: f64, pan: f64) {
        let a = (pan.clamp(-1.0, 1.0) + 1.0) * PI / 4.0;
        self.l[i] += v * a.cos() * 1.1892;
        self.r[i] += v * a.sin() * 1.1892;
    }

    /// Something struck. `long` stretches how it dies.
    fn strike(&mut self, body: &Body, at: f64, note: f64, loud: f64, pan: f64, long: f64) {
        let f0 = hz(note);
        let n0 = (at * SR) as usize;
        // A harder hit stays in touch for less, and so is brighter.
        let touch = ((body.touch / 1000.0) * (body.at / f0).powf(0.35) * (1.25 - 0.45 * loud.min(1.0)) * SR).max(3.0) as usize;
        for (k, &(ratio, gain, time)) in body.modes.iter().enumerate() {
            let f = f0 * ratio;
            if f > 17000.0 { continue }
            let t60 = (time * long * (body.at / f0).powf(0.55)).max(0.006);
            let side = body.wide * if k == 0 { 0.0 } else if k % 2 == 0 { -1.0 } else { 1.0 };
            // Each ear hears the mode a hair apart, which is what makes it wide without an effect.
            for (ear, drift) in [(-1.0, -0.00022), (1.0, 0.00022)] {
                let w = TAU * f * (1.0 + drift * (1.0 + k as f64) + self.dice.side() * 0.00006) / SR;
                let r = 10f64.powf(-3.0 / (t60 * SR));
                let (pr, pi) = (r * w.cos(), r * w.sin());
                let n = ((t60 * 1.4 * SR) as usize + touch).min((7.0 * SR) as usize);
                self.room_for(n0 + n);
                let (mut zr, mut zi) = (0.0, 0.0);
                let a = ((pan + side).clamp(-1.0, 1.0) + 1.0) * PI / 4.0;
                let to = gain * loud * 0.84 * if ear < 0.0 { a.cos() } else { a.sin() } * 1.1892;
                let out = if ear < 0.0 { &mut self.l } else { &mut self.r };
                for i in 0..n {
                    let push = if i < touch { (1.0 - (TAU * (i as f64 + 0.5) / touch as f64).cos()) / touch as f64 } else { 0.0 };
                    (zr, zi) = (zr * pr - zi * pi + push, zr * pi + zi * pr);
                    let end = (1.0 - i as f64 / n as f64).min(0.1) * 10.0;
                    out[n0 + i] += zi * to * end;
                }
            }
        }
        if body.knock > 0.0 {
            let mut b = Band { low: 0.0, mid: 0.0 };
            let (f, n) = ((f0 * 3.1).clamp(500.0, 5200.0), (0.02 * SR) as usize);
            self.room_for(n0 + n);
            for i in 0..n {
                let t = i as f64 / SR;
                let env = (i as f64 / touch as f64).min(1.0) * (-t / 0.0028).exp() * (1.0 - i as f64 / n as f64);
                let v = b.pass(self.dice.side(), f, 0.8) * env * body.knock * loud * 2.0;
                self.put(n0 + i, v, pan);
            }
        }
    }

    /// A string plucked near its end, with a small body behind it.
    fn pluck(&mut self, at: f64, note: f64, loud: f64, pan: f64, time: f64) {
        let f0 = hz(note);
        let n0 = (at * SR) as usize;
        const DULL: f64 = 0.62; // how much of each turn of the wave keeps its edge
        let period = SR / f0 - 0.5 - (1.0 - DULL) / DULL;
        let (whole, part) = (period as usize, period.fract());
        let pick = (whole as f64 * 0.17) as usize + 1;
        let (mut soft, mut softer) = (0.0, 0.0);
        let bright = 1.0 - (-TAU * f0 * (1.1 + 2.4 * loud) * (300.0 / f0).powf(0.45) / SR).exp();
        let burst: Vec<f64> = (0..whole).map(|_| { soft += bright * (self.dice.side() - soft); softer += bright * (soft - softer); softer }).collect();
        let mean = burst.iter().sum::<f64>() / whole as f64;
        let mut line: Vec<f64> = (0..whole + 1).map(|i| if i < whole { burst[i] - burst[(i + whole - pick) % whole] * 0.9 - mean * 0.1 } else { 0.0 }).collect();
        let power = (line.iter().map(|v| v * v).sum::<f64>() / whole as f64).sqrt().max(1e-9);
        line.iter_mut().for_each(|v| *v *= 0.42 / power);
        let n = ((time * 1.3) * SR) as usize;
        let keep = 10f64.powf(-3.0 / (time * f0));
        self.room_for(n0 + n);
        let (mut at_line, mut last, mut dull, mut b1, mut b2) = (0usize, 0.0, 0.0, Band { low: 0.0, mid: 0.0 }, Band { low: 0.0, mid: 0.0 });
        for i in 0..n {
            let a = line[at_line];
            let b = line[(at_line + 1) % line.len()];
            let v = b + part * (a - b);
            dull += DULL * (0.5 * (v + last) - dull);
            line[at_line] = keep * dull;
            last = v;
            at_line = (at_line + 1) % line.len();
            let body = v + 0.5 * b1.pass(v, 196.0, 2.0) + 0.35 * b2.pass(v, 412.0, 2.5);
            let rise = (i as f64 / 48.0).min(1.0);
            let end = (1.0 - i as f64 / n as f64).min(0.2) * 5.0;
            self.put(n0 + i, body * rise * end * loud * 0.62, pan);
        }
    }

    /// An electric tine: one wave bending another, less and less.
    fn tine(&mut self, at: f64, note: f64, loud: f64, pan: f64, time: f64) {
        let f = hz(note);
        let n0 = (at * SR) as usize;
        let n = (time * 1.3 * SR) as usize;
        self.room_for(n0 + n);
        for i in 0..n {
            let t = i as f64 / SR;
            let env = (1.0 - (-t / 0.0022).exp()) * 10f64.powf(-3.0 * t / time) * (1.0 - i as f64 / n as f64).min(0.1) * 10.0;
            let bend = 0.95 * loud.sqrt() * 10f64.powf(-2.2 * t / time);
            let ting = if f * 14.0 < 16000.0 { 0.10 * (-t / 0.05).exp() * (TAU * f * 14.0 * t).sin() } else { 0.0 };
            for (ear, d) in [(-0.35, 0.9993), (0.35, 1.0007)] {
                let w = TAU * f * d * t;
                self.put(n0 + i, 0.5 * loud * env * ((w + bend * (w).sin()).sin() + ting), pan + ear);
            }
        }
    }

    /// Air through something narrow: a note that is mostly breath. It may slide from `from`.
    fn blow(&mut self, at: f64, from: f64, note: f64, loud: f64, pan: f64, long: f64) {
        let n0 = (at * SR) as usize;
        let n = ((long + 0.12) * SR) as usize;
        self.room_for(n0 + n);
        let (mut phase, mut b) = (0.0, Band { low: 0.0, mid: 0.0 });
        for i in 0..n {
            let t = i as f64 / SR;
            let slide = 1.0 - (-t / 0.022).exp();
            let shake = 0.0035 * ((t - 0.18).max(0.0) * 6.0).min(1.0) * (TAU * 5.1 * t).sin();
            let f = hz(from + (note - from) * slide) * (1.0 + shake);
            phase += TAU * f / SR;
            let come = (0.5 - 0.5 * (PI * (t / 0.030).min(1.0)).cos()) * (1.0 - 0.25 * (t / long).min(1.0));
            let go = if t > long { 0.5 + 0.5 * (PI * ((t - long) / 0.12).min(1.0)).cos() } else { 1.0 };
            let chiff = 1.0 + 2.2 * (-t / 0.018).exp();
            let tone = phase.sin() + 0.14 * (2.0 * phase).sin() + 0.07 * (3.0 * phase).sin();
            let v = tone + 0.55 * chiff * b.pass(self.dice.side(), f * 1.02, 7.0);
            self.put(n0 + i, v * come * go * loud * 0.6, pan);
        }
    }

    /// Many soft strings of light that come up together and leave.
    fn swell(&mut self, at: f64, note: f64, loud: f64, rise: f64, hold: f64, fall: f64) {
        let n0 = (at * SR) as usize;
        let n = ((rise + hold + fall) * SR) as usize;
        self.room_for(n0 + n);
        for (pan, cents) in [(-0.7, -4.0), (0.0, 0.0), (0.7, 4.5)] {
            let f = hz(note + cents / 100.0);
            let turn = self.dice.next() * TAU;
            for h in 1..=7 {
                let fh = f * h as f64;
                if fh > 9000.0 { break }
                let strong = 1.0 / (h as f64).powf(1.75);
                let wander = self.dice.within(0.11, 0.37);
                let mut p = turn * h as f64;
                for i in 0..n {
                    let t = i as f64 / SR;
                    p += TAU * fh / SR;
                    // High parts arrive later and leave first.
                    let late = rise * (0.75 + 0.07 * h as f64);
                    let up = 0.5 - 0.5 * (PI * (t / late).min(1.0)).cos();
                    let left = (((rise + hold + fall) - t) / fall).clamp(0.0, 1.0);
                    let env = up * (0.5 - 0.5 * (PI * left).cos()).powf(1.0 + 0.22 * h as f64);
                    self.put(n0 + i, p.sin() * env * strong * loud * 0.25 * (1.0 + 0.16 * (TAU * wander * t + h as f64).sin()), pan);
                }
            }
        }
    }

    /// A breath of noise whose colour moves from one pitch to another.
    fn air(&mut self, at: f64, long: f64, from: f64, to: f64, q: f64, loud: f64, pan: (f64, f64), peak: f64) {
        let n0 = (at * SR) as usize;
        let n = (long * SR) as usize;
        self.room_for(n0 + n);
        let (mut a, mut b) = (Band { low: 0.0, mid: 0.0 }, Band { low: 0.0, mid: 0.0 });
        for i in 0..n {
            let x = i as f64 / n as f64;
            let env = if x < peak { (0.5 - 0.5 * (PI * x / peak).cos()).powf(1.3) } else { (0.5 + 0.5 * (PI * (x - peak) / (1.0 - peak)).cos()).powf(1.7) };
            let f = from * (to / from).powf(x);
            let v = a.pass(self.dice.side(), f, q);
            let v = b.pass(v, f * 1.15, q * 0.8);
            self.put(n0 + i, v * env * loud * 2.4, pan.0 + (pan.1 - pan.0) * x);
        }
    }

    /// Paper: many small creases, thick where `env` is high.
    fn paper(&mut self, at: f64, long: f64, rate: f64, loud: f64, low: f64, high: f64, env: fn(f64) -> f64) {
        let mut t = 0.0;
        while t < long {
            let x = t / long;
            let e = env(x);
            t += -self.dice.next().max(1e-6).ln() / (rate * (0.25 + e));
            // Few creases are loud and most are not.
            let hit = self.dice.next().powf(3.2) * e * loud;
            let f = low * (high / low).powf(self.dice.next());
            let pan = self.dice.side() * 0.55;
            let n0 = ((at + t) * SR) as usize;
            let die = self.dice.within(0.0008, 0.0045);
            let n = (die * 8.0 * SR) as usize;
            self.room_for(n0 + n);
            let (mut a, mut c) = (Band { low: 0.0, mid: 0.0 }, Band { low: 0.0, mid: 0.0 });
            for i in 0..n {
                let s = i as f64 / SR;
                let g = (i as f64 / 9.0).min(1.0) * (-s / die).exp() * (1.0 - i as f64 / n as f64);
                let x = self.dice.side();
                let v = a.pass(x, f, 1.4) + 0.6 * c.pass(x, f * 1.83, 2.0);
                self.put(n0 + i, v * g * hit * 1.6, pan);
            }
        }
    }
}

/// The room: eight paths that feed each other, and a few first walls. It adds to the tape, `wet` of it.
fn room(t: &mut Tape, wet: f64, time: f64) {
    if wet <= 0.0 { return }
    let n = t.l.len() + (time * 1.15 * SR) as usize;
    t.room_for(n);
    const LONG: [usize; 8] = [1031, 1327, 1523, 1871, 2053, 2311, 2539, 2803];
    const WALLS: [(usize, f64, f64); 6] = [(331, 0.55, -0.7), (487, 0.48, 0.8), (701, 0.40, -0.3), (997, 0.33, 0.5), (1277, 0.26, -0.9), (1613, 0.2, 0.9)];
    let mut lines: Vec<Vec<f64>> = LONG.iter().map(|&d| vec![0.0; d]).collect();
    let keep: Vec<f64> = LONG.iter().map(|&d| 10f64.powf(-3.0 * d as f64 / (time * SR))).collect();
    let mut dark = [0.0f64; 8];
    let mut smear: Vec<(Vec<f64>, usize)> = [113usize, 337, 127, 359].iter().map(|&d| (vec![0.0; d], 0)).collect();
    let dry: Vec<f64> = t.l.iter().zip(&t.r).map(|(a, b)| (a + b) * 0.5).collect();
    let side: Vec<f64> = t.l.iter().zip(&t.r).map(|(a, b)| (a - b) * 0.5).collect();
    let mut pass = |k: usize, x: f64| { let (line, at) = &mut smear[k]; let d = line[*at]; let v = x + 0.62 * d; line[*at] = v; *at = (*at + 1) % line.len(); d - 0.62 * v };
    for i in 0..n {
        let (x, s) = (dry[i], side[i]);
        let a = pass(0, x + s); let a = pass(1, a);
        let b = pass(2, x - s); let b = pass(3, b);
        let mut out = [0.0; 8];
        for k in 0..8 {
            let v = lines[k][i % LONG[k]];
            dark[k] += 0.58 * (v - dark[k]);
            out[k] = dark[k] * keep[k];
        }
        let sum = out.iter().sum::<f64>() * 0.25;
        for k in 0..8 { lines[k][i % LONG[k]] = out[k] - sum + if k % 2 == 0 { a } else { b } * 0.5 }
        let (mut l, mut r) = (out[0] - out[2] + out[4] - out[6], out[1] - out[3] + out[5] - out[7]);
        for &(d, g, p) in &WALLS { if i >= d { let v = dry[i - d] * g; l += v * (1.0 - p) * 0.5; r += v * (1.0 + p) * 0.5 } }
        t.l[i] += l * wet;
        t.r[i] += r * wet;
    }
}

struct Cell { b: [f64; 3], a: [f64; 2], x: [f64; 2], y: [f64; 2] }
impl Cell {
    fn new(b: [f64; 3], a: [f64; 2]) -> Cell { Cell { b, a, x: [0.0; 2], y: [0.0; 2] } }
    /// Takes away what is under `f`, or above it.
    fn cut(f: f64, under: bool) -> Cell {
        let w = TAU * f / SR;
        let (c, alpha) = (w.cos(), w.sin() / (2.0 * 0.7071));
        let a0 = 1.0 + alpha;
        let (edge, mid) = if under { ((1.0 + c) / 2.0, -(1.0 + c)) } else { ((1.0 - c) / 2.0, 1.0 - c) };
        Cell::new([edge / a0, mid / a0, edge / a0], [-2.0 * c / a0, (1.0 - alpha) / a0])
    }
    fn step(&mut self, v: f64) -> f64 {
        let y = self.b[0] * v + self.b[1] * self.x[0] + self.b[2] * self.x[1] - self.a[0] * self.y[0] - self.a[1] * self.y[1];
        self.x = [v, self.x[0]];
        self.y = [y, self.y[0]];
        y
    }
}

/// The loudest 400 ms, as the ear weighs them (BS.1770).
fn loudness(l: &[f64], r: &[f64], around: bool) -> f64 {
    let n = l.len();
    let pad = if around { n } else { n + 24000 };
    let mut power = vec![0.0; pad];
    for ch in [l, r] {
        let mut a = Cell::new([1.53512485958697, -2.69169618940638, 1.19839281085285], [-1.69065929318241, 0.73248077421585]);
        let mut b = Cell::new([1.0, -2.0, 1.0], [-1.99004745483398, 0.99007225036621]);
        if around { for &v in ch.iter().skip(n.saturating_sub(24000)) { b.step(a.step(v)); } }
        for (i, p) in power.iter_mut().enumerate() { *p += b.step(a.step(*ch.get(i).unwrap_or(&0.0))).powi(2) }
    }
    let w = 19200.min(pad);
    let mut sum: f64 = power[..w].iter().sum();
    let mut top = sum;
    for i in w..pad { sum += power[i] - power[i - w]; top = top.max(sum) }
    -0.691 + 10.0 * (top / 19200.0).max(1e-12).log10()
}

/// The peak between the samples too, four points for each.
fn true_peak(s: &[f64]) -> f64 {
    let mut top: f64 = 0.0;
    for i in 0..s.len() {
        top = top.max(s[i].abs());
        for q in 1..4 {
            let f = q as f64 / 4.0;
            let v: f64 = (-7i64..=8).map(|k| { let x = k as f64 - f; let w = 0.5 + 0.5 * (PI * x / 8.5).cos(); s.get((i as i64 + k) as usize).unwrap_or(&0.0) * w * if x == 0.0 { 1.0 } else { (PI * x).sin() / (PI * x) } }).sum();
            top = top.max(v.abs());
        }
    }
    top
}

/// Level, edges and file, and its shape for the screens. With `around`, what passes the end comes back at the start: a loop with no seam.
fn finish(folder: &str, name: &str, mut t: Tape, level: f64, wet: f64, around: Option<f64>) -> String {
    let (mut hp, mut lp) = (None, None);
    room(&mut t, wet, if around.is_some() { 0.9 } else { 0.75 });
    for ch in [&mut t.l, &mut t.r] {
        hp = Some(Cell::cut(42.0, true)).or(hp);
        lp = Some(Cell::cut(15500.0, false)).or(lp);
        for v in ch.iter_mut() { *v = lp.as_mut().unwrap().step(hp.as_mut().unwrap().step(*v)) }
    }
    if let Some(long) = around {
        let n = (long * SR).round() as usize;
        let fold = |s: &[f64]| { let mut o = vec![0.0; n]; s.iter().enumerate().for_each(|(i, v)| o[i % n] += v); o };
        (t.l, t.r) = (fold(&t.l), fold(&t.r));
    }
    let mut gain = 10f64.powf((level - loudness(&t.l, &t.r, around.is_some())) / 20.0);
    let peak = true_peak(&t.l).max(true_peak(&t.r));
    gain = gain.min(10f64.powf((level + 14.0) / 20.0) / peak); // a click is short, and would pass for quiet
    if around.is_none() {
        let quiet = 10f64.powf(-78.0 / 20.0) / gain;
        let last = (0..t.l.len()).rev().find(|&i| t.l[i].abs().max(t.r[i].abs()) > quiet).unwrap_or(0) + 1;
        let (end, fade) = (last.min(t.l.len()), ((0.03 * SR) as usize).min(last / 3));
        for ch in [&mut t.l, &mut t.r] {
            ch.truncate(end);
            for i in 0..fade { ch[end - 1 - i] *= 0.5 - 0.5 * (PI * i as f64 / fade as f64).cos() }
        }
    }
    let mut data = Vec::with_capacity(t.l.len() * 6);
    for i in 0..t.l.len() {
        for v in [t.l[i], t.r[i]] {
            let dither = t.dice.next() - t.dice.next();
            data.extend_from_slice(&(((v * gain * 8388607.0 + dither).round() as i32).clamp(-8388607, 8388607)).to_le_bytes()[..3]);
        }
    }
    let mut file = Vec::new();
    file.extend_from_slice(b"RIFF"); file.extend_from_slice(&(36 + data.len() as u32).to_le_bytes()); file.extend_from_slice(b"WAVEfmt ");
    for v in [16u32, 1 | 2 << 16, 48000, 288000, 6 | 24 << 16] { file.extend_from_slice(&v.to_le_bytes()) }
    file.extend_from_slice(b"data"); file.extend_from_slice(&(data.len() as u32).to_le_bytes()); file.extend_from_slice(&data);
    let path = format!("{folder}/{name}.wav");
    std::fs::create_dir_all(std::path::Path::new(&path).parent().unwrap()).unwrap();
    std::fs::write(&path, file).unwrap();
    let _ = std::process::Command::new("flac").args(["--best", "--silent", "--force", "--no-padding", "--delete-input-file", &path]).status();
    println!("{name}\t{:.3}\t{:.1}\t{:.1}", t.l.len() as f64 / SR, loudness(&t.l, &t.r, around.is_some()) + 20.0 * gain.log10(), 20.0 * (peak * gain).log10());
    const BARS: usize = 30;
    let part = t.l.len().div_ceil(BARS);
    let tall: Vec<f64> = (0..BARS).map(|k| { let s = (k * part).min(t.l.len())..((k + 1) * part).min(t.l.len()); let n = s.len().max(1) as f64; (s.map(|i| t.l[i] * t.l[i] + t.r[i] * t.r[i]).sum::<f64>() / n).sqrt() }).collect();
    let most = tall.iter().cloned().fold(1e-9, f64::max);
    format!(" \"{name}\": [{:.2}, \"{}\"]", t.l.len() as f64 / SR, tall.iter().map(|v| char::from_digit((15.0 * (v / most).powf(0.6)).round() as u32, 16).unwrap()).collect::<String>())
}

const CALL: f64 = -20.0;
const WARN: f64 = -23.0;
const TELL: f64 = -26.0;
const FOLLOW: f64 = -30.0;
const TOUCH: f64 = -35.0;

fn hill(x: f64) -> f64 { (PI * x).sin().max(0.0) }
fn falling(x: f64) -> f64 { (1.0 - x).powf(1.3) * (x * 12.0).min(1.0) }
fn ragged(x: f64) -> f64 { (0.35 + 0.65 * (PI * x * 3.3).sin().abs()) * (1.0 - x).powf(0.5) * (x * 14.0).min(1.0) }

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let folder = args.first().expect("make <folder> [name...]").clone();
    let wanted = args[1..].to_vec();
    let mut seed = 100;
    let shapes = std::cell::RefCell::new(Vec::new());
    let mut make = |name: &str, level: f64, wet: f64, around: Option<f64>, play: &dyn Fn(&mut Tape)| {
        seed += 1;
        if !wanted.is_empty() && !wanted.iter().any(|w| w == name) { return }
        let mut t = Tape::new(seed);
        play(&mut t);
        shapes.borrow_mut().push(finish(&folder, name, t, level, wet, around));
    };

    // ---- tones of notice, to choose from
    make("notices/pebble", WARN, 0.16, None, &|t| { t.strike(&WOOD, 0.0, F5, 0.85, -0.12, 1.0); t.strike(&GLASS, 0.085, C6, 0.5, 0.14, 0.8); t.strike(&WOOD, 0.085, C6, 0.4, 0.14, 1.0) });
    make("notices/dew", WARN, 0.24, None, &|t| { for (at, n, v, p) in [(0.0, D6, 0.7, -0.3), (0.075, F6, 0.42, 0.35), (0.19, C6, 0.6, 0.0)] { t.strike(&GLASS, at, n, v, p, 0.75) } });
    make("notices/pier", WARN, 0.18, None, &|t| { t.strike(&BLADE, 0.0, BB4, 0.8, -0.2, 1.0); t.strike(&BLADE, 0.012, F5, 0.62, 0.1, 1.0); t.strike(&BLADE, 0.15, C6, 0.55, 0.22, 0.9) });
    make("notices/lighthouse", WARN, 0.26, None, &|t| { t.strike(&BELL, 0.0, G5, 0.8, -0.25, 0.7); t.strike(&BELL, 0.30, G5, 0.3, 0.35, 0.8); t.strike(&BELL, 0.30, C5, 0.16, 0.35, 0.7) });
    make("notices/reed", WARN, 0.22, None, &|t| { t.blow(0.0, C5, D5, 0.62, -0.08, 0.13); t.blow(0.15, F5 - 0.7, F5, 0.7, 0.1, 0.24) });
    make("notices/cedar", WARN, 0.07, None, &|t| { t.strike(&WOOD, 0.0, F4, 0.95, -0.1, 0.55); t.strike(&WOOD, 0.11, C5, 0.9, 0.1, 0.5) });
    make("notices/porcelain", WARN, 0.14, None, &|t| { t.strike(&GLASS, 0.0, F6, 0.9, 0.0, 0.42); t.strike(&GLASS, 0.0, F5, 0.34, 0.0, 0.45) });
    make("notices/amber", WARN, 0.18, None, &|t| { for (at, n, v, p) in [(0.0, F4, 0.6, -0.25), (0.014, C5, 0.62, 0.0), (0.028, G5, 0.55, 0.25)] { t.tine(at, n, v, p, 1.5) } });
    make("notices/moss", WARN, 0.12, None, &|t| { t.strike(&FELT, 0.0, BB3, 0.8, -0.1, 0.9); t.strike(&FELT, 0.02, F4, 0.75, 0.1, 0.9); t.strike(&FELT, 0.16, C5, 0.5, 0.0, 0.9) });
    make("notices/swallow", WARN, 0.18, None, &|t| { for (i, n) in [BB4, F5, G5, C6].iter().enumerate() { t.strike(&BLADE, i as f64 * 0.048, *n, 0.5 + 0.13 * i as f64, -0.3 + 0.2 * i as f64, 0.55) } });
    make("notices/step", WARN, 0.16, None, &|t| { for (i, (n, v)) in [(D5, 0.8), (C5, 0.65), (F5, 0.85)].iter().enumerate() { t.pluck(i as f64 * 0.105, *n, *v, -0.2 + 0.2 * i as f64, 0.9) } });
    make("notices/drizzle", WARN, 0.28, None, &|t| { for (at, n, v, p) in [(0.0, G5, 0.5, -0.5), (0.062, D6, 0.36, 0.45), (0.109, BB5, 0.44, -0.15), (0.196, F6, 0.28, 0.6), (0.262, C6, 0.33, -0.4), (0.38, G5, 0.2, 0.2)] { t.strike(&GLASS, at, n, v, p, 0.5); t.strike(&WOOD, at, n, v * 0.5, p, 0.6) } });

    // ---- who writes, and what is due
    make("message", TELL, 0.12, None, &|t| { t.strike(&BLADE, 0.0, G5, 0.7, -0.12, 0.6); t.strike(&BLADE, 0.066, D6, 0.62, 0.14, 0.6) });
    make("message-sent", FOLLOW, 0.08, None, &|t| { t.strike(&WOOD, 0.0, F5, 0.5, -0.1, 0.5); t.air(0.01, 0.2, 900.0, 4200.0, 1.1, 0.32, (-0.2, 0.5), 0.35) });
    make("email", TELL, 0.18, None, &|t| { t.paper(0.0, 0.16, 420.0, 0.28, 1500.0, 7000.0, hill); t.air(0.0, 0.2, 1400.0, 3200.0, 0.9, 0.12, (-0.4, 0.3), 0.5); t.strike(&BELL, 0.13, C5, 0.6, -0.1, 0.55); t.strike(&BELL, 0.245, F5, 0.62, 0.12, 0.6) });
    make("mention", TELL, 0.16, None, &|t| { t.strike(&BLADE, 0.0, C6, 0.62, -0.15, 0.4); t.strike(&BLADE, 0.095, C6, 0.66, -0.05, 0.4); t.strike(&BLADE, 0.19, F6, 0.6, 0.15, 0.7); t.strike(&GLASS, 0.19, F5, 0.34, 0.15, 0.5) });
    make("reminder", WARN, 0.2, None, &|t| { for (at, n, v) in [(0.0, D5, 0.7), (0.16, G5, 0.62), (0.52, D5, 0.42), (0.68, G5, 0.38)] { t.strike(&BELL, at, n, v, if n > 75.0 { 0.16 } else { -0.16 }, 0.5); t.strike(&WOOD, at, n, v * 0.5, 0.0, 0.8) } });
    make("event", WARN, 0.24, None, &|t| { for (i, (n, v)) in [(F5, 0.66), (BB5, 0.7), (C6, 0.62)].iter().enumerate() { let at = i as f64 * 0.15; t.strike(&GLASS, at, *n, *v, -0.25 + 0.25 * i as f64, 0.9); t.strike(&WOOD, at, *n, v * 0.55, -0.25 + 0.25 * i as f64, 1.0) } t.strike(&FELT, 0.3, F4, 0.3, 0.0, 1.0) });

    // ---- the system
    make("welcome", WARN, 0.34, None, &|t| {
        for (n, v) in [(BB2, 0.5), (BB3, 0.62), (F4, 0.6), (C5, 0.42), (D5, 0.34)] { t.swell(0.0, n, v, 0.75, 0.25, 1.9) }
        t.air(0.0, 1.5, 500.0, 2600.0, 0.6, 0.035, (-0.5, 0.5), 0.6);
        for (at, n, v, p) in [(0.5, F5, 0.42, -0.3), (0.74, BB5, 0.46, 0.0), (0.98, C6, 0.44, 0.3)] { t.strike(&GLASS, at, n, v, p, 1.1); t.strike(&WOOD, at, n, v * 0.35, p, 1.0) }
    });
    make("lock", FOLLOW, 0.1, None, &|t| { t.strike(&WOOD, 0.0, C5, 0.7, 0.1, 0.5); t.strike(&LATCH, 0.085, 85.0, 0.34, -0.05, 1.0); t.strike(&WOOD, 0.09, F4, 0.85, -0.1, 0.6) });
    make("unlock", FOLLOW, 0.16, None, &|t| { t.strike(&LATCH, 0.0, 88.0, 0.3, 0.05, 1.0); t.strike(&WOOD, 0.004, F4, 0.72, -0.1, 0.5); t.strike(&WOOD, 0.085, C5, 0.72, 0.1, 0.7); t.strike(&GLASS, 0.085, C6, 0.16, 0.1, 0.5) });
    make("error", WARN, 0.06, None, &|t| { for (at, v) in [(0.0, 0.95), (0.13, 0.8)] { t.strike(&BOX, at, BB3, v, 0.0, 1.0); t.strike(&FELT, at, BB3 - 1.0, v * 0.55, -0.1, 0.32); t.strike(&FELT, at, BB3 + 0.05, v * 0.5, 0.1, 0.32) } });
    make("success", TELL, 0.2, None, &|t| { t.strike(&WOOD, 0.0, F5, 0.66, -0.12, 0.9); t.strike(&BELL, 0.0, F5, 0.26, -0.12, 0.4); t.strike(&WOOD, 0.11, BB5, 0.7, 0.1, 0.9); t.strike(&BELL, 0.11, BB5, 0.44, 0.1, 0.55); t.strike(&BELL, 0.11, D6, 0.22, 0.2, 0.5) });
    make("attention", WARN, 0.16, None, &|t| { for (at, n, v) in [(0.0, C6, 0.8), (0.17, G5, 0.85)] { t.strike(&BELL, at, n, v, if at > 0.0 { 0.12 } else { -0.12 }, 0.45); t.strike(&WOOD, at, n - 12.0, v * 0.7, 0.0, 0.7) } });
    make("volume", TOUCH, 0.0, None, &|t| { t.strike(&WOOD, 0.0, D5, 0.6, 0.0, 0.16) });
    make("shot", FOLLOW, 0.06, None, &|t| {
        t.strike(&LATCH, 0.0, 91.0, 0.7, -0.15, 1.0); t.strike(&BOX, 0.001, 62.0, 0.28, 0.0, 0.4); t.air(0.004, 0.07, 2600.0, 1400.0, 0.9, 0.22, (-0.2, 0.2), 0.3);
        t.strike(&LATCH, 0.083, 86.0, 0.85, 0.15, 1.2); t.strike(&BOX, 0.084, 57.0, 0.5, 0.0, 0.6);
    });
    make("record-start", FOLLOW, 0.1, None, &|t| { t.tine(0.0, F4, 0.5, -0.1, 0.5); t.tine(0.11, C5, 0.62, 0.1, 0.8) });
    make("record-stop", FOLLOW, 0.1, None, &|t| { t.tine(0.0, C5, 0.55, 0.1, 0.5); t.tine(0.11, F4, 0.62, -0.1, 0.8) });
    make("trash-in", FOLLOW, 0.1, None, &|t| { t.paper(0.0, 0.2, 900.0, 0.9, 1100.0, 6500.0, falling); t.air(0.02, 0.18, 1900.0, 700.0, 0.9, 0.16, (0.3, 0.0), 0.3); t.strike(&BOX, 0.2, 50.0, 0.5, 0.0, 0.9); t.paper(0.2, 0.05, 500.0, 0.35, 700.0, 2600.0, falling) });
    make("trash", TELL, 0.14, None, &|t| {
        t.paper(0.0, 0.58, 1300.0, 1.0, 700.0, 7000.0, ragged);
        t.air(0.0, 0.6, 2400.0, 480.0, 0.7, 0.3, (0.3, -0.1), 0.25);
        for (at, n, v) in [(0.18, 54.0, 0.22), (0.31, 51.0, 0.3), (0.43, 48.0, 0.42), (0.56, 43.0, 0.8)] { t.strike(&BOX, at, n, v, 0.0, 1.0) }
        t.paper(0.56, 0.12, 600.0, 0.4, 500.0, 2200.0, falling);
    });
    make("copy", TELL, 0.14, None, &|t| { t.paper(0.0, 0.05, 500.0, 0.3, 1400.0, 5000.0, falling); t.strike(&BOX, 0.0, 53.0, 0.26, 0.0, 0.7); t.strike(&BLADE, 0.03, BB4, 0.6, -0.12, 0.6); t.strike(&BLADE, 0.125, F5, 0.66, 0.12, 0.8) });
    make("device", TELL, 0.12, None, &|t| { t.strike(&LATCH, 0.0, 84.0, 0.3, -0.05, 1.0); t.strike(&BLADE, 0.012, F4, 0.72, -0.14, 0.55); t.strike(&BLADE, 0.12, C5, 0.74, 0.14, 0.8); t.strike(&WOOD, 0.12, C5, 0.3, 0.14, 0.8) });
    make("device-out", TELL, 0.12, None, &|t| { t.strike(&BLADE, 0.0, C5, 0.7, 0.14, 0.5); t.strike(&BLADE, 0.108, F4, 0.74, -0.14, 0.75); t.strike(&LATCH, 0.108, 79.0, 0.16, 0.05, 0.9) });
    make("charger", TELL, 0.2, None, &|t| { for (n, v, at) in [(BB3, 0.5, 0.0), (F4, 0.46, 0.06)] { t.swell(at, n, v, 0.2, 0.06, 0.62) } t.strike(&BLADE, 0.2, F5, 0.34, 0.0, 0.7); t.strike(&LATCH, 0.0, 82.0, 0.1, 0.0, 1.0) });
    make("battery", TELL, 0.18, None, &|t| { for (i, n) in [G4, F4, D4].iter().enumerate() { t.strike(&BLADE, i as f64 * 0.17, *n, 0.74 - 0.1 * i as f64, 0.15 - 0.15 * i as f64, 0.6); t.strike(&FELT, i as f64 * 0.17, *n - 12.0, 0.3, 0.0, 0.5) } });

    // ---- the assistant
    make("assistant-listens", FOLLOW, 0.14, None, &|t| { t.air(0.0, 0.16, 700.0, 2400.0, 1.2, 0.12, (-0.2, 0.2), 0.6); t.tine(0.02, C5, 0.42, -0.14, 0.5); t.tine(0.1, G5, 0.5, 0.14, 0.7) });
    make("assistant-answers", TELL, 0.18, None, &|t| { t.tine(0.0, D5, 0.46, -0.16, 0.8); t.strike(&GLASS, 0.07, F5, 0.5, 0.16, 0.45) });
    make("assistant-done", TELL, 0.24, None, &|t| { for (i, (n, v)) in [(F5, 0.52), (C6, 0.56), (BB5, 0.62)].iter().enumerate() { let (at, p) = (i as f64 * 0.125, -0.2 + 0.2 * i as f64); t.tine(at, *n, v * 0.6, p, 0.9); t.strike(&GLASS, at, *n, v * 0.66, p, 0.8) } t.strike(&FELT, 0.25, BB3, 0.34, 0.0, 1.1) });
    make("assistant-needs", WARN, 0.2, None, &|t| { for (at, n, v) in [(0.0, F5, 0.55), (0.11, C6, 0.6), (0.42, F5, 0.4), (0.53, C6, 0.46)] { let p = if n > 80.0 { 0.16 } else { -0.16 }; t.tine(at, n, v * 0.7, p, 0.8); t.strike(&GLASS, at, n, v * 0.5, p, 0.5) } });

    // ---- how the day goes
    make("focus-on", FOLLOW, 0.3, None, &|t| { t.swell(0.0, BB3, 0.5, 0.3, 0.1, 0.9); t.strike(&BELL, 0.0, F5, 0.5, 0.12, 0.6); t.strike(&BELL, 0.19, BB4, 0.56, -0.12, 0.9) });
    make("focus-off", FOLLOW, 0.24, None, &|t| { t.strike(&BELL, 0.0, BB4, 0.5, -0.12, 0.45); t.strike(&BELL, 0.15, F5, 0.56, 0.12, 0.6) });
    make("theme", FOLLOW, 0.3, None, &|t| { t.air(0.0, 0.7, 600.0, 5200.0, 0.8, 0.13, (-0.7, 0.7), 0.45); for (i, n) in [F4, BB4, C5, F5, G5].iter().enumerate() { t.strike(&GLASS, 0.05 + i as f64 * 0.06, *n, 0.3 + 0.05 * i as f64, -0.5 + 0.25 * i as f64, 0.55) } });

    // ---- what repeats until somebody answers
    make("alarm", CALL, 0.2, Some(4.0), &|t| {
        for (at, v) in [(0.0, 0.7), (1.0, 0.76), (2.0, 0.84), (2.5, 0.84)] {
            for (i, n) in [F5, BB5, C6].iter().enumerate() { let s = at + i as f64 * 0.125; t.strike(&WOOD, s, *n, v, -0.2 + 0.2 * i as f64, 0.9); t.strike(&BELL, s, *n, v * 0.5, -0.2 + 0.2 * i as f64, 0.4) }
            t.strike(&FELT, at, F4, v * 0.5, 0.0, 0.7);
        }
    });
    make("timer", CALL, 0.16, Some(2.4), &|t| { for at in [0.0, 0.15, 0.3, 0.9, 1.05, 1.2] { let n = if at == 0.3 || at == 1.2 { F6 } else { C6 }; t.strike(&WOOD, at, n - 12.0, 0.8, -0.1, 0.5); t.strike(&BELL, at, n, 0.5, 0.1, 0.28) } });

    // ---- rings. A beat and its notes: [beat, note, strength].
    let b = 0.5;
    make("rings/veranda", CALL, 0.2, Some(16.0 * b), &|t| {
        for (bar, root, fifth) in [(0.0, BB2, F3), (4.0, G3 - 12.0, D4 - 12.0), (8.0, EB3, BB3), (12.0, F3, C4)] { for (at, n, v) in [(0.0, root, 0.9), (1.5, fifth, 0.6), (3.0, root + 12.0, 0.55)] { t.pluck((bar + at) * b, n, v, -0.1, 1.9) } }
        for (at, n, v) in [(0.0, D5, 0.8), (1.5, F5, 0.85), (3.0, C5, 0.7), (4.0, D5, 0.75), (5.0, BB4, 0.55), (5.5, C5, 0.7), (7.0, F5, 0.8), (8.0, G5, 0.9), (9.5, F5, 0.75), (10.5, D5, 0.6), (11.0, C5, 0.7), (12.0, C5, 0.75), (13.5, BB4, 0.6), (14.0, C5, 0.75)] { t.pluck(at * b, n, v, 0.2, 1.3) }
        for (at, n) in [(0.5, F4), (1.0, BB4), (2.0, F4), (2.5, BB4), (4.5, F4), (6.0, D4), (6.5, BB4), (8.5, BB4), (9.0, D5), (10.0, BB4), (12.5, F4), (13.0, G4), (15.0, F4)] { t.pluck(at * b, n, 0.34, -0.35, 1.0) }
    });
    let s = 0.625;
    make("rings/ridge", CALL, 0.34, Some(12.0 * s), &|t| {
        for (at, n, v) in [(0.0, F5, 0.7), (2.0, BB5, 0.62), (3.0, C6, 0.74), (5.0, D6, 0.6), (6.0, BB5, 0.7), (7.5, C6, 0.5), (8.0, G5, 0.62), (9.0, F5, 0.7), (11.0, C5, 0.5)] { t.strike(&BELL, at * s, n, v, if n > 81.0 { 0.25 } else { -0.2 }, 0.9) }
        for (at, n) in [(0.0, BB3), (3.0, G3), (6.0, EB3 + 12.0), (9.0, F4)] { t.strike(&FELT, at * s, n, 0.66, 0.0, 1.6); t.strike(&FELT, (at + 1.0) * s, n + 7.0, 0.36, -0.2, 1.2); t.strike(&FELT, (at + 2.0) * s, n + 12.0, 0.3, 0.2, 1.2) }
    });
    let m = 0.25;
    make("rings/tide", CALL, 0.26, Some(24.0 * m), &|t| {
        for (k, notes) in [[BB3, F4, C5, D5, C5, F4], [G3, D4, BB4, C5, BB4, D4], [EB3, BB3, F4, G4, F4, BB3], [F3, C4, G4, C5, G4, C4]].iter().enumerate() { for (i, n) in notes.iter().enumerate() { t.tine((k * 6 + i) as f64 * m, *n, [0.8, 0.5, 0.6, 0.72, 0.5, 0.42][i], -0.3 + 0.12 * i as f64, 1.5) } }
        for (at, n, v) in [(0.0, F5, 0.5), (4.0, G5, 0.42), (6.0, D5, 0.48), (12.0, BB5, 0.46), (16.0, G5, 0.4), (18.0, C6, 0.44), (22.0, G5, 0.34)] { t.strike(&GLASS, at * m, n, v, 0.28, 0.9) }
    });
    let q = 60.0 / 116.0 / 2.0;
    make("rings/tram", CALL, 0.14, Some(32.0 * q), &|t| {
        for bar in 0..4 { let root = [BB3, G3, EB3 + 12.0, F4][bar]; for (i, d) in [0.0, 12.0, 7.0, 12.0, 0.0, 14.0, 7.0, 12.0].iter().enumerate() { t.strike(&WOOD, (bar * 8 + i) as f64 * q, root + d, if i % 4 == 0 { 0.8 } else { 0.42 }, -0.22, 0.8) } }
        for (at, n, v) in [(0.0, F5, 0.8), (3.0, G5, 0.7), (6.0, BB5, 0.86), (8.0, G5, 0.62), (9.0, F5, 0.7), (11.0, D5, 0.66), (14.0, F5, 0.8), (16.0, G5, 0.84), (19.0, BB5, 0.72), (22.0, C6, 0.88), (24.0, C6, 0.7), (27.0, G5, 0.66), (28.0, F5, 0.76)] { t.tine(at * q, n, v * 0.8, 0.24, 0.9); t.strike(&WOOD, at * q, n - 12.0, v * 0.4, 0.2, 0.9) }
    });
    let c = 60.0 / 138.0 / 2.0;
    make("rings/lantern", CALL, 0.24, Some(30.0 * c), &|t| {
        for bar in 0..3 { let (lo, hi) = [(BB3, F4), (G3, D4), (F3, C4)][bar]; for (i, n) in [(0, lo), (3, hi), (6, lo + 12.0), (8, hi)] { t.strike(&BLADE, (bar * 10 + i) as f64 * c, n, 0.6, -0.25, 1.1) } }
        for (at, n, v) in [(0.0, D5, 0.72), (2.0, F5, 0.66), (5.0, C6, 0.8), (7.0, BB5, 0.56), (9.0, F5, 0.5), (10.0, G5, 0.74), (12.0, D5, 0.56), (15.0, F5, 0.76), (17.0, G5, 0.52), (20.0, C5, 0.7), (22.0, F5, 0.6), (25.0, G5, 0.74), (27.0, C6, 0.56)] { t.strike(&BLADE, at * c, n, v, 0.25, 0.9) }
    });
    let w = 60.0 / 126.0 / 2.0;
    make("rings/backyard", CALL, 0.2, Some(32.0 * w), &|t| {
        for bar in 0..4 { let (lo, hi) = [(BB2 + 12.0, F4), (EB3 + 12.0, BB4), (G3, D4), (F3, C4)][bar]; for (i, n, v) in [(0, lo, 0.85), (3, hi, 0.55), (4, lo, 0.5), (6, hi, 0.6)] { t.pluck((bar * 8 + i) as f64 * w, n, v, -0.25, 0.55) } }
        for (at, from, n, long, v) in [(0.0, D5, F5, 1.6, 0.6), (2.0, F5, G5, 0.8, 0.5), (3.0, G5, BB5, 2.6, 0.62), (8.0, BB5, G5, 1.6, 0.58), (10.0, G5, F5, 0.8, 0.5), (11.0, F5, D5, 2.6, 0.56), (16.0, C5, D5, 1.6, 0.58), (18.0, D5, F5, 0.8, 0.5), (19.0, F5, G5, 2.2, 0.62), (24.0, G5, F5, 1.4, 0.56), (26.0, F5, C5, 2.6, 0.54)] { t.blow(at * w, n + (from - n) * 0.35, n, v, 0.2, long * w) }
    });

    // ---- what one's own hand did, last so that the others keep their seeds: a part that falls into its place, felt more than heard
    make("snap", TOUCH, 0.0, None, &|t| { t.strike(&LATCH, 0.0, 84.0, 0.3, 0.0, 0.8); t.strike(&BOX, 0.006, 60.0, 0.55, 0.0, 0.5); t.strike(&WOOD, 0.006, F4, 0.5, 0.0, 0.1) });
    // The end of the way: something heavy and soft that will not go further. No ring, no metal, lower than what falls into place.
    make("limit", FOLLOW, 0.0, None, &|t| { t.strike(&BOX, 0.0, 50.0, 0.75, 0.0, 0.9); t.strike(&FELT, 0.0, BB2, 0.55, 0.0, 0.16); t.strike(&WOOD, 0.001, F4, 0.5, 0.0, 0.12) });
    if wanted.is_empty() { std::fs::write(format!("{folder}/shapes.json"), format!("{{\n{}\n}}\n", shapes.borrow().join(",\n"))).unwrap() }
}
