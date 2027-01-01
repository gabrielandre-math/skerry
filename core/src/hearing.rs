//! "Where did the sound come from?": plays the same kind of sound from known places with each head and finds the one this
//! person hears best with. Uses the library that PipeWire itself uses, so that what is tried is what the 7.1 will do.
use serde_json::{json, Value};
use std::ffi::{c_char, c_int, c_void, CString};

const RATE: usize = 48000;
/// Front and back are where heads differ; the sides are easy with any of them.
pub const PLACES: [f64; 6] = [0.0, 45.0, 135.0, 180.0, 225.0, 315.0];

/// How far apart two directions are, from 0 to 180.
fn apart(a: f64, b: f64) -> f64 { ((a - b + 180.0).rem_euclid(360.0) - 180.0).abs() }
/// Heard in front what was behind, or the other way round.
fn flipped(at: f64, heard: f64) -> bool { apart(at, heard) > apart((180.0 - at).rem_euclid(360.0), heard) }

/// Small and good enough for noise and for the order of the sounds.
pub struct Dice(pub u64);
impl Dice {
    pub fn next(&mut self) -> f64 {
        self.0 ^= self.0 << 13;
        self.0 ^= self.0 >> 7;
        self.0 ^= self.0 << 17;
        (self.0 >> 11) as f64 / (1u64 << 53) as f64
    }
}

/// Every head at every place, in an order nobody can guess.
pub fn order(heads: &[String], dice: &mut Dice) -> Vec<Value> {
    let mut o: Vec<Value> = heads.iter().flat_map(|h| PLACES.iter().map(move |at| json!({ "head": h, "at": at, "heard": null }))).collect();
    for i in (1..o.len()).rev() { o.swap(i, (dice.next() * (i + 1) as f64) as usize); }
    o
}

/// From the answers to the head that suits best. `sure` is false when two are so close that it could be luck.
pub fn result(answers: &[Value]) -> Value {
    let mut ids: Vec<&str> = answers.iter().filter_map(|a| a["head"].as_str()).collect();
    ids.sort_unstable();
    ids.dedup();
    let mut o: Vec<(f64, Value)> = Vec::new();
    for id in ids {
        let of: Vec<(f64, f64)> = answers.iter().filter(|a| a["head"] == id).filter_map(|a| Some((a["at"].as_f64()?, a["heard"].as_f64()?))).collect();
        if of.is_empty() { continue; }
        let n = of.len() as f64;
        let error = of.iter().map(|(a, h)| apart(*a, *h)).sum::<f64>() / n;
        let swaps = of.iter().filter(|(a, h)| flipped(*a, *h)).count();
        // To take the back for the front is worse in a game than to miss by one step.
        o.push((error + 30.0 * swaps as f64 / n, json!({ "id": id, "error": error.round(), "swaps": swaps, "of": of.len() })));
    }
    o.sort_by(|a, b| a.0.total_cmp(&b.0));
    let sure = o.len() > 1 && o[1].0 - o[0].0 >= 10.0 && o[0].0 < 60.0;
    json!({ "best": o.first().map(|x| x.1["id"].clone()), "sure": sure, "heads": o.into_iter().map(|x| x.1).collect::<Vec<_>>() })
}

struct Ears { left: Vec<f32>, right: Vec<f32>, late: [usize; 2] }
type Open = unsafe extern "C" fn(*const c_char, f32, *mut c_int, *mut c_int) -> *mut c_void;
type Get = unsafe extern "C" fn(*mut c_void, f32, f32, f32, *mut f32, *mut f32, *mut f32, *mut f32);
type Close = unsafe extern "C" fn(*mut c_void);

fn ears(file: &str, at: f64) -> Option<Ears> {
    let file = CString::new(file).ok()?;
    // SAFETY: the three functions have these signatures in every 1.x of the library, whose name carries that version;
    // both buffers have the length that it returned, and the handle is closed once.
    unsafe {
        let lib = libc::dlopen(c"libmysofa.so.1".as_ptr(), libc::RTLD_NOW);
        if lib.is_null() { return None; }
        let (open, get, close) = (libc::dlsym(lib, c"mysofa_open".as_ptr()), libc::dlsym(lib, c"mysofa_getfilter_float".as_ptr()), libc::dlsym(lib, c"mysofa_close".as_ptr()));
        if open.is_null() || get.is_null() || close.is_null() { return None; }
        let (open, get, close) = (std::mem::transmute::<*mut c_void, Open>(open), std::mem::transmute::<*mut c_void, Get>(get), std::mem::transmute::<*mut c_void, Close>(close));
        let (mut n, mut err) = (0, 0);
        let h = open(file.as_ptr(), RATE as f32, &mut n, &mut err);
        if h.is_null() || !(1..=8192).contains(&n) { return None; }
        let mut e = Ears { left: vec![0.0; n as usize], right: vec![0.0; n as usize], late: [0; 2] };
        let (mut a, mut b) = (0.0f32, 0.0f32);
        let r = at.to_radians();
        get(h, (1.4 * r.cos()) as f32, (1.4 * r.sin()) as f32, 0.0, e.left.as_mut_ptr(), e.right.as_mut_ptr(), &mut a, &mut b);
        close(h);
        e.late = [a, b].map(|s| (s.clamp(0.0, 0.01) * RATE as f32).round() as usize);
        Some(e)
    }
}

/// Three short bursts of soft noise, as they reach each ear from that place. The level is low on purpose: -32 dBFS.
pub fn sound(file: &str, db: f64, at: f64, dice: &mut Dice) -> Option<Vec<[f32; 2]>> {
    let e = ears(file, at)?;
    let (on, off, ramp) = (RATE * 180 / 1000, RATE * 80 / 1000, RATE / 100);
    // Pink noise: the sum of slower and slower noises.
    let mut slow = [0.0f64; 8];
    let mut dry: Vec<f64> = (0..3 * (on + off)).map(|i| {
        for (k, s) in slow.iter_mut().enumerate() { if i % (1 << k) == 0 { *s = dice.next() * 2.0 - 1.0; } }
        let p = i % (on + off);
        let edge = if p < ramp { p as f64 / ramp as f64 } else if p < on { ((on - p) as f64 / ramp as f64).min(1.0) } else { 0.0 };
        slow.iter().sum::<f64>() * (edge * std::f64::consts::FRAC_PI_2).sin()
    }).collect();
    let size = (dry.iter().map(|x| x * x).sum::<f64>() / (3 * on) as f64).sqrt();
    let level = 10f64.powf((-32.0 + db) / 20.0) / size;
    dry.iter_mut().for_each(|x| *x *= level);
    let n = dry.len() + e.left.len() + 480;
    let mut o = vec![[0.0f32; 2]; n];
    for (ear, (f, late)) in [(&e.left, e.late[0]), (&e.right, e.late[1])].into_iter().enumerate() {
        for (i, x) in dry.iter().enumerate() {
            if *x == 0.0 { continue; }
            for (k, h) in f.iter().enumerate() { if let Some(s) = o.get_mut(i + k + late) { s[ear] += (x * *h as f64) as f32; } }
        }
    }
    // Never above half of the scale, whatever the file says.
    let top = o.iter().flatten().fold(0.0f32, |m, x| m.max(x.abs()));
    if !top.is_finite() { return None; }
    if top > 0.5 { o.iter_mut().flatten().for_each(|x| *x *= 0.5 / top); }
    Some(o)
}

pub fn wav(s: &[[f32; 2]]) -> Vec<u8> {
    let n = (s.len() * 8) as u32;
    let mut o = Vec::with_capacity(44 + n as usize);
    o.extend(b"RIFF");
    o.extend((36 + n).to_le_bytes());
    o.extend(b"WAVEfmt ");
    o.extend(16u32.to_le_bytes());
    for v in [3u16, 2] { o.extend(v.to_le_bytes()); }
    for v in [RATE as u32, RATE as u32 * 8] { o.extend(v.to_le_bytes()); }
    for v in [8u16, 32] { o.extend(v.to_le_bytes()); }
    o.extend(b"data");
    o.extend(n.to_le_bytes());
    for x in s.iter().flatten() { o.extend(x.to_le_bytes()); }
    o
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn front_and_back_are_told_apart() {
        assert!(flipped(0.0, 180.0) && flipped(45.0, 135.0) && flipped(225.0, 315.0));
        assert!(!flipped(45.0, 0.0) && !flipped(135.0, 180.0) && !flipped(45.0, 90.0));
        assert_eq!(apart(350.0, 10.0), 20.0);
    }
    #[test]
    fn every_head_is_heard_at_every_place() {
        let h = ["a".to_string(), "b".into()];
        let (x, y) = (order(&h, &mut Dice(7)), order(&h, &mut Dice(8)));
        assert_eq!(x.len(), 12);
        assert_ne!(x, y);
        for id in &h { for at in PLACES { assert_eq!(x.iter().filter(|a| a["head"] == *id && a["at"] == at).count(), 1); } }
    }
    #[test]
    fn the_head_with_fewer_mistakes_wins() {
        let a = |head: &str, at: f64, heard: f64| json!({ "head": head, "at": at, "heard": heard });
        let r = result(&[a("x", 0.0, 180.0), a("x", 45.0, 45.0), a("y", 0.0, 0.0), a("y", 45.0, 90.0)]);
        assert_eq!((r["best"].as_str(), r["sure"].as_bool()), (Some("y"), Some(true)));
        assert_eq!(r["heads"][1]["swaps"], 1);
        // The same mistakes in both: there is a first one, but nothing is said for certain.
        let r = result(&[a("x", 0.0, 45.0), a("y", 0.0, 45.0)]);
        assert_eq!(r["sure"], false);
        assert!(result(&[])["best"].is_null());
    }
    #[test]
    fn the_sound_is_soft_and_comes_from_its_side() {
        let file = "/usr/share/libmysofa/MIT_KEMAR_normal_pinna.sofa";
        if !std::path::Path::new(file).is_file() { return; }
        let s = sound(file, -5.7, 90.0, &mut Dice(3)).unwrap();
        let e = |i: usize| s.iter().map(|x| (x[i] as f64).powi(2)).sum::<f64>();
        assert!(e(0) > 3.0 * e(1));
        assert!(s.iter().flatten().all(|x| x.abs() <= 0.5));
        assert_eq!(wav(&s).len(), 44 + s.len() * 8);
        assert!(sound("/nothing.sofa", 0.0, 0.0, &mut Dice(1)).is_none());
    }
}
