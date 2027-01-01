// Every control there is, for the page to draw and for an agent to know: the name, the range, and where it starts. The
// simple ones are a layer over the advanced ones, so that going from one to the other never throws anything away.
use crate::graph::{Band, Shape};
use crate::profile::Side;
use serde_json::{Value, json};

/// One knob of the simple mode: whole steps, each one near the least that an ear tells apart.
pub struct Knob { pub id: &'static str, pub lo: f64, pub hi: f64, pub ears: bool }
const fn knob(id: &'static str, lo: f64, hi: f64) -> Knob { Knob { id, lo, hi, ears: false } }

pub const OUT: [Knob; 7] = [
    knob("bass", -5.0, 5.0), knob("warmth", -5.0, 5.0), knob("voice", -5.0, 5.0), knob("air", -5.0, 5.0),
    // Soft parts up and loud ones down, for the night; what the ear loses at low volume; and loudspeakers on headphones.
    knob("even", 0.0, 3.0), knob("soft", 0.0, 4.0), Knob { id: "room", lo: 0.0, hi: 3.0, ears: true },
];
pub const IN: [Knob; 7] = [
    knob("clean", 0.0, 3.0), knob("warmth", -5.0, 5.0), knob("clarity", -5.0, 5.0), knob("air", -5.0, 5.0),
    knob("even", 0.0, 3.0), knob("hiss", 0.0, 3.0), knob("level", 0.0, 6.0),
];
pub fn knobs(side: Side) -> &'static [Knob] { match side { Side::Out => &OUT, Side::In => &IN } }

/// The bands behind the tone knobs.
pub fn tone(side: Side, id: &str, v: f64) -> Vec<Band> {
    let b = |shape, hz, db: f64, q| Band { shape, hz, db: (db * v * 100.0).round() / 100.0, q };
    match (side, id) {
        // Where listeners themselves set the bass when asked to (Olive and Welti): a shelf near 105 Hz.
        (Side::Out, "bass") => vec![b(Shape::Low, 105.0, 1.2, 0.7)],
        (Side::Out, "warmth") => vec![b(Shape::Peak, 250.0, 0.8, 0.7)],
        // The octaves that carry the most of what is understood in speech (ANSI S3.5).
        (Side::Out, "voice") => vec![b(Shape::Peak, 2500.0, 0.8, 0.7)],
        (Side::Out, "air") => vec![b(Shape::High, 8000.0, 1.0, 0.7)],
        (Side::In, "warmth") => vec![b(Shape::Low, 170.0, 0.8, 0.7)],
        // Consonants up, and a little less of the range that covers them.
        (Side::In, "clarity") => vec![b(Shape::Peak, 3800.0, 0.8, 0.7), b(Shape::Peak, 320.0, -0.4, 1.0)],
        (Side::In, "air") => vec![b(Shape::High, 10000.0, 0.8, 0.7)],
        _ => Vec::new(),
    }
}

/// What the page needs to draw them all. `mode` says where each one goes; names and hints are in the texts of the page.
pub fn list(side: Side, ears: bool) -> Value {
    let simple: Vec<Value> = knobs(side).iter().filter(|k| ears || !k.ears).map(|k| json!({ "id": k.id, "mode": "simple", "min": k.lo, "max": k.hi, "step": 1, "start": 0 })).collect();
    let n = |id: &str, unit: &str, lo: f64, hi: f64, step: f64, start: f64| json!({ "id": id, "unit": unit, "min": lo, "max": hi, "step": step, "start": start, "scale": if unit == "Hz" || id == "ratio" || unit == "ms" { "log" } else { "linear" } });
    use crate::profile::{ATTACK, BALANCE, BANDS, CROSS, CUT, DOWN, FROM, GAIN_IN, GATE, HISS, HZ, KNEE, LESS, MAKEUP, Q, RATIO, RELEASE, REST, TOP, UP_BOX, UP_EARS, WIDTH};
    let up = if side == Side::In || ears { UP_EARS } else { UP_BOX };
    let pick = |id: &str, of: &[&str]| json!({ "id": id, "pick": of });
    let three = ["light", "medium", "strong"];
    let mut adv = vec![
        json!({ "type": "eq", "many": BANDS, "fields": [pick("shape", &["peak", "low", "high", "notch"]), n("hz", "Hz", HZ.0, HZ.1, 1.0, 1000.0), n("db", "dB", DOWN, up, 0.1, 0.0), n("q", "", Q.0, Q.1, 0.01, 1.0)] }),
        json!({ "type": "highpass", "fields": [n("hz", "Hz", CUT.0, CUT.1, 1.0, if side == Side::In { 80.0 } else { 25.0 })] }),
        json!({ "type": "compressor", "ready": three, "fields": [n("threshold", "dB", FROM.0, FROM.1, 0.5, -24.0), n("ratio", "", RATIO.0, RATIO.1, 0.1, 2.5), n("knee", "dB", KNEE.0, KNEE.1, 0.5, 6.0), n("attack", "ms", ATTACK.0, ATTACK.1, 1.0, 10.0), n("release", "ms", RELEASE.0, RELEASE.1, 1.0, 150.0), n("makeup", "dB", 0.0, MAKEUP, 0.1, 0.0)] }),
        json!({ "type": "gain", "fields": [n("db", "dB", DOWN, if side == Side::In { GAIN_IN } else { 0.0 }, 0.1, 0.0)] }),
        json!({ "type": "limiter", "fields": [n("ceiling", "dB", TOP.0, TOP.1, 0.5, TOP.1)] }),
    ];
    match side {
        Side::Out => {
            adv.push(json!({ "type": "loudness", "fields": [n("less", "dB", 0.0, LESS, 1.0, 0.0)] }));
            adv.push(json!({ "type": "stereo", "channels": 2, "fields": [n("width", "%", 0.0, WIDTH, 1.0, 100.0), n("balance", "dB", -BALANCE, BALANCE, 0.5, 0.0)] }));
            if ears { adv.push(json!({ "type": "crossfeed", "channels": 2, "ready": three, "fields": [n("amount", "%", 0.0, CROSS, 1.0, 0.0)] })); }
        }
        Side::In => {
            adv.push(json!({ "type": "noise", "ready": three, "fields": [n("leave", "dB", REST.0, REST.1, 1.0, -20.0)] }));
            adv.push(json!({ "type": "hum", "fields": [json!({ "id": "hz", "unit": "Hz", "pick": [50, 60] })] }));
            adv.push(json!({ "type": "expander", "fields": [n("threshold", "dB", GATE.0, GATE.1, 0.5, -50.0), n("ratio", "", 1.0, 4.0, 0.1, 2.0), n("range", "dB", 0.0, 30.0, 1.0, 12.0)] }));
            adv.push(json!({ "type": "deesser", "ready": three, "fields": [n("hz", "Hz", HISS.0, HISS.1, 50.0, 6500.0), n("share", "dB", -20.0, 0.0, 0.5, -10.0), n("most", "dB", 0.0, 12.0, 0.5, 6.0)] }));
        }
    }
    json!({ "simple": simple, "advanced": adv })
}

/// Places to start from, for the page to offer and for an agent to build on. Each is a whole profile but for the device.
pub fn scenes(side: Side, ears: bool) -> Vec<Value> {
    let mut o = match side {
        Side::Out => vec![
            json!({ "scene": "flat", "simple": {}, "settings": [] }),
            json!({ "scene": "music", "simple": { "bass": 2, "air": 1, "room": 1 }, "settings": [] }),
            json!({ "scene": "movies", "simple": { "voice": 2, "bass": 1, "even": 1 }, "settings": [] }),
            json!({ "scene": "night", "simple": { "even": 3, "soft": 3, "voice": 1 }, "settings": [] }),
            // Steps live in the low mids and in the highs; explosions, below both.
            json!({ "scene": "games", "simple": { "bass": -2, "voice": 2, "air": 1 }, "settings": [{ "type": "compressor", "threshold": -30, "ratio": 2, "knee": 10, "attack": 8, "release": 120, "makeup": 4 }] }),
            json!({ "scene": "speech", "simple": { "bass": -3, "warmth": -1, "voice": 3, "even": 2 }, "settings": [] }),
        ],
        Side::In => vec![
            json!({ "scene": "flat", "simple": {}, "settings": [] }),
            json!({ "scene": "call", "simple": { "clean": 2, "clarity": 2, "even": 2 }, "settings": [] }),
            json!({ "scene": "studio", "simple": { "clean": 1, "warmth": 1, "clarity": 1, "air": 1, "hiss": 2 }, "settings": [{ "type": "highpass", "hz": 75 }, { "type": "compressor", "threshold": -24, "ratio": 3, "knee": 8, "attack": 12, "release": 180, "makeup": 6 }] }),
            json!({ "scene": "noisy", "simple": { "clean": 3, "clarity": 2, "even": 1 }, "settings": [{ "type": "highpass", "hz": 100 }, { "type": "expander", "threshold": -48, "ratio": 2, "range": 12 }] }),
            json!({ "scene": "raw", "simple": { "clean": 0 }, "settings": [{ "type": "highpass", "hz": 60 }] }),
        ],
    };
    if !ears { for s in &mut o { if let Some(m) = s["simple"].as_object_mut() { for k in knobs(side).iter().filter(|k| k.ears) { m.remove(k.id); } } } }
    o
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::profile::check;

    #[test]
    fn every_scene_is_within_the_limits() {
        for (side, key) in [(Side::Out, "virtual:x:out"), (Side::In, "virtual:x:in")] {
            for ears in [true, false] {
                for mut s in scenes(side, ears) {
                    s["device"] = json!(key);
                    let (p, cuts) = check(&s, ears).unwrap();
                    assert!(cuts.is_empty(), "{s}: {cuts:?}");
                    if side == Side::Out { assert!(p.curve(100).iter().all(|c| c[1].as_f64().unwrap() <= 0.02)); }
                }
            }
        }
    }
    #[test]
    fn what_is_drawn_is_what_is_accepted() {
        // The ends of every slider go through without being cut, and one step further is cut.
        for (side, key) in [(Side::Out, "virtual:x:out"), (Side::In, "virtual:x:in")] {
            for c in list(side, true)["advanced"].as_array().unwrap() {
                for end in ["min", "max"] {
                    let mut s = json!({ "type": c["type"] });
                    for f in c["fields"].as_array().unwrap() { s[f["id"].as_str().unwrap()] = if f["pick"].is_array() { f["pick"][0].clone() } else { f[end].clone() }; }
                    // Only one at its end at a time where together they pass a limit of the whole.
                    if c["type"] == "compressor" && side == Side::In { s["makeup"] = json!(0); }
                    let v = if c["type"] == "eq" { json!({ "type": "eq", "bands": [s] }) } else { s };
                    let (_, cuts) = check(&json!({ "device": key, "kind": "headphones", "settings": [v.clone()] }), true).unwrap();
                    assert!(cuts.is_empty(), "{v}: {cuts:?}");
                }
            }
            for k in knobs(side) {
                let t = |v: f64| check(&json!({ "device": key, "simple": { k.id: v } }), true).unwrap().1.len();
                assert_eq!((t(k.lo), t(k.hi), t(k.hi + 1.0)), (0, 0, 1), "{}", k.id);
            }
        }
    }
}
