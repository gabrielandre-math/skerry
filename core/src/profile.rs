// A sound profile: what may be in it, and the limits nobody passes. Whatever writes it, the page, a file from someone
// else or an agent, goes through `check`, and what comes out of there is the only thing that reaches the sound.
use crate::controls::{knobs, tone};
use crate::graph::{Band, Chain, Expand, Hiss, Press, Shape, louder, peak, points, quiet, sum};
use serde_json::{Value, json};

#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Side { Out, In }

#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Strength { Light, Medium, Strong }
impl Strength {
    fn of(v: &Value) -> Option<Self> { Some(match v.as_str()? { "light" => Self::Light, "medium" => Self::Medium, "strong" => Self::Strong, _ => return None }) }
    fn word(self) -> &'static str { match self { Self::Light => "light", Self::Medium => "medium", Self::Strong => "strong" } }
    /// How much of the room stays, in dB.
    pub fn rest(self) -> f64 { match self { Self::Light => -12.0, Self::Medium => -20.0, Self::Strong => -34.0 } }
    /// The same three words as a step of the simple mode.
    fn step(v: f64) -> Option<Self> { match v as i64 { 1 => Some(Self::Light), 2 => Some(Self::Medium), 3.. => Some(Self::Strong), _ => None } }
    fn hiss(self) -> Hiss {
        let (share, most) = match self { Self::Light => (-7.0, 4.0), Self::Medium => (-10.0, 6.0), Self::Strong => (-13.0, 9.0) };
        Hiss { hz: 6500.0, share, most }
    }
    /// How far the two ears end up from each other when a low sound is all on one side: 9.5, 7.4 and 5 dB. In a room it is
    /// about 5; on headphones, without this, it has no end, and that is what tires.
    fn cross(self) -> f64 { match self { Self::Light => 25.0, Self::Medium => 30.0, Self::Strong => 36.0 } }
    fn press(self, side: Side) -> Press {
        let press = |from, ratio, back| Press { from, ratio, back, knee: 6.0, attack: 10.0, release: 150.0 };
        match (side, self) {
            // A voice at a good level comes out as loud as it went in: what changes is how far the soft words are from it.
            (Side::In, Self::Light) => press(-20.0, 1.8, 4.0),
            (Side::In, Self::Medium) => press(-24.0, 2.5, 7.0),
            (Side::In, Self::Strong) => press(-28.0, 4.0, 10.0),
            // What plays never gets louder at its loudest: the soft parts come up, the strong ones go down.
            (Side::Out, Self::Light) => press(-28.0, 1.6, 3.0),
            (Side::Out, Self::Medium) => press(-32.0, 2.2, 6.0),
            (Side::Out, Self::Strong) => press(-36.0, 3.5, 9.0),
        }
    }
}

/// The limits. The boost of loudspeakers is smaller than that of headphones, and what is not known counts as one.
pub const BANDS: usize = 16;
pub const DOWN: f64 = -15.0;
pub const UP_EARS: f64 = 6.0;
pub const UP_BOX: f64 = 5.0;
pub const GAIN_IN: f64 = 12.0;
pub const HZ: (f64, f64) = (20.0, 20000.0);
pub const Q: (f64, f64) = (0.3, 6.0);
pub const CUT: (f64, f64) = (20.0, 200.0);
/// Of the compressor.
pub const FROM: (f64, f64) = (-50.0, -6.0);
pub const RATIO: (f64, f64) = (1.0, 10.0);
pub const KNEE: (f64, f64) = (0.0, 18.0);
pub const ATTACK: (f64, f64) = (1.0, 100.0);
pub const RELEASE: (f64, f64) = (40.0, 600.0);
pub const MAKEUP: f64 = 12.0;
/// What nothing passes, how much of the room stays, and the rest.
pub const TOP: (f64, f64) = (-12.0, -1.0);
pub const REST: (f64, f64) = (-40.0, -3.0);
pub const GATE: (f64, f64) = (-65.0, -30.0);
pub const HISS: (f64, f64) = (4000.0, 10000.0);
pub const LESS: f64 = 20.0;
pub const WIDTH: f64 = 130.0;
pub const BALANCE: f64 = 12.0;
pub const CROSS: f64 = 40.0;

/// One of the three ready ones, or each number by hand.
#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Set<T> { Ready(Strength), Exact(T) }

/// A profile that passed. What is `simple` lies over the rest and wins where both speak of the same thing.
#[derive(Clone, PartialEq, Debug)]
pub struct Profile {
    pub device: String, /// Worn on the head, as far as is known.
    pub worn: bool, pub scene: String, pub note: String, pub raw: Vec<String>, pub simple: Vec<(&'static str, f64)>,
    pub bands: Vec<Band>, pub hum: Option<f64>, pub cut: Option<f64>, pub noise: Option<Set<f64>>, pub press: Option<Set<Press>>, pub gain: f64,
    pub expand: Option<Expand>, pub hiss: Option<Set<Hiss>>, pub cross: Option<Set<f64>>, pub width: f64, pub balance: f64, pub less: f64, pub top: f64,
}
impl Default for Profile {
    fn default() -> Self {
        Profile { device: String::new(), worn: false, scene: String::new(), note: String::new(), raw: Vec::new(), simple: Vec::new(), bands: Vec::new(), hum: None, cut: None, noise: None, press: None, gain: 0.0, expand: None, hiss: None, cross: None, width: 100.0, balance: 0.0, less: 0.0, top: TOP.1 }
    }
}

/// What had to be changed: a code, where, and from what to what.
pub type Cuts = Vec<Value>;

pub fn side(key: &str) -> Option<Side> {
    if key.ends_with(":out") { Some(Side::Out) } else if key.ends_with(":in") { Some(Side::In) } else { None }
}

/// Text from outside, short and on one line.
pub fn line(v: &Value, most: usize) -> String {
    v.as_str().unwrap_or("").chars().map(|c| if c.is_control() { ' ' } else { c }).collect::<String>().split_whitespace().collect::<Vec<_>>().join(" ").chars().take(most).collect()
}

/// Reads a profile and brings it inside the limits. `ears` says that the device is worn, as far as is known. What makes no
/// sense at all is an error; what is only too much is brought down to the most that is allowed, and told.
pub fn check(v: &Value, ears: bool) -> Result<(Profile, Cuts), &'static str> {
    if !v.is_object() { return Err("shape"); }
    let device = line(&v["device"], 120);
    let side = side(&device).ok_or("device")?;
    let mut cuts = Cuts::new();
    let mut p = Profile { device, worn: ears, scene: line(&v["scene"], 24), note: line(&v["note"], 300), ..Default::default() };
    let settings = match &v["settings"] { Value::Null => &[][..], Value::Array(a) => &a[..], _ => return Err("shape") };
    if settings.len() > 24 { return Err("shape"); }
    let number = |v: &Value, k: &str| v[k].as_f64().filter(|n| n.is_finite());
    let within = |cuts: &mut Cuts, at: &str, n: f64, lo: f64, hi: f64| {
        let to = n.clamp(lo, hi);
        if to != n { cuts.push(json!({ "code": "limit", "at": at, "from": n, "to": to })); }
        to
    };
    for s in settings {
        let kind = s["type"].as_str().ok_or("shape")?;
        match kind {
            "eq" => {
                let up = if side == Side::In || ears { UP_EARS } else { UP_BOX };
                for b in s["bands"].as_array().ok_or("shape")? {
                    if p.bands.len() == BANDS { cuts.push(json!({ "code": "bands", "at": "eq", "from": s["bands"].as_array().map(Vec::len), "to": BANDS })); break; }
                    let at = format!("eq.{}", p.bands.len());
                    let shape = match b["shape"].as_str().unwrap_or("peak") { "peak" => Shape::Peak, "low" => Shape::Low, "high" => Shape::High, "notch" => Shape::Notch, _ => return Err("shape") };
                    let hz = within(&mut cuts, &format!("{at}.hz"), number(b, "hz").ok_or("number")?, HZ.0, HZ.1);
                    let db = if shape == Shape::Notch { 0.0 } else { within(&mut cuts, &format!("{at}.db"), number(b, "db").ok_or("number")?, DOWN, up) };
                    let q = if b["q"].is_null() { match shape { Shape::Peak => 1.0, Shape::Notch => 6.0, _ => 0.7 } } else { within(&mut cuts, &format!("{at}.q"), number(b, "q").ok_or("number")?, Q.0, Q.1) };
                    // A shelf with a narrow turn has a bump of its own.
                    let q = if matches!(shape, Shape::Low | Shape::High) { q.min(1.0) } else { q };
                    p.bands.push(Band { shape, hz, db, q });
                }
            }
            "highpass" => p.cut = Some(within(&mut cuts, "highpass.hz", number(s, "hz").ok_or("number")?, CUT.0, CUT.1)),
            "compressor" => p.press = Some(if s["strength"].is_null() {
                let mut n = |k: &str, l: (f64, f64), start: f64| if s[k].is_null() { Ok(start) } else { Ok::<f64, &'static str>(within(&mut cuts, &format!("compressor.{k}"), number(s, k).ok_or("number")?, l.0, l.1)) };
                if s["threshold"].is_null() && s["ratio"].is_null() { return Err("strength"); }
                Set::Exact(Press { from: n("threshold", FROM, -24.0)?, ratio: n("ratio", RATIO, 2.5)?, back: n("makeup", (0.0, MAKEUP), 0.0)?, knee: n("knee", KNEE, 6.0)?, attack: n("attack", ATTACK, 10.0)?, release: n("release", RELEASE, 150.0)? })
            } else { Set::Ready(Strength::of(&s["strength"]).ok_or("strength")?) }),
            "gain" => p.gain = within(&mut cuts, "gain.db", number(s, "db").ok_or("number")?, DOWN, if side == Side::In { GAIN_IN } else { 0.0 }),
            "limiter" => p.top = within(&mut cuts, "limiter.ceiling", number(s, "ceiling").ok_or("number")?, TOP.0, TOP.1),
            // Only a microphone has these, and only what plays has the others.
            "noise" | "hum" | "expander" | "deesser" if side == Side::Out => cuts.push(json!({ "code": "not-here", "at": kind })),
            "loudness" | "stereo" | "crossfeed" if side == Side::In => cuts.push(json!({ "code": "not-here", "at": kind })),
            "crossfeed" if !ears => cuts.push(json!({ "code": "not-here", "at": kind })),
            "noise" => p.noise = Some(if s["leave"].is_null() { Set::Ready(Strength::of(&s["strength"]).ok_or("strength")?) } else { Set::Exact(within(&mut cuts, "noise.leave", number(s, "leave").ok_or("number")?, REST.0, REST.1)) }),
            "hum" => p.hum = Some(if number(s, "hz").ok_or("number")? < 55.0 { 50.0 } else { 60.0 }),
            "expander" => p.expand = Some(Expand { from: within(&mut cuts, "expander.threshold", number(s, "threshold").ok_or("number")?, GATE.0, GATE.1), ratio: within(&mut cuts, "expander.ratio", number(s, "ratio").unwrap_or(2.0), 1.0, 4.0), range: within(&mut cuts, "expander.range", number(s, "range").unwrap_or(12.0), 0.0, 30.0) }),
            "deesser" => p.hiss = Some(if s["strength"].is_null() { Set::Exact(Hiss { hz: within(&mut cuts, "deesser.hz", number(s, "hz").ok_or("number")?, HISS.0, HISS.1), share: within(&mut cuts, "deesser.share", number(s, "share").unwrap_or(-10.0), -20.0, 0.0), most: within(&mut cuts, "deesser.most", number(s, "most").unwrap_or(6.0), 0.0, 12.0) }) } else { Set::Ready(Strength::of(&s["strength"]).ok_or("strength")?) }),
            "loudness" => p.less = within(&mut cuts, "loudness.less", number(s, "less").ok_or("number")?, 0.0, LESS),
            "stereo" => {
                if !s["width"].is_null() { p.width = within(&mut cuts, "stereo.width", number(s, "width").ok_or("number")?, 0.0, WIDTH); }
                if !s["balance"].is_null() { p.balance = within(&mut cuts, "stereo.balance", number(s, "balance").ok_or("number")?, -BALANCE, BALANCE); }
            }
            "crossfeed" => p.cross = Some(if s["amount"].is_null() { Set::Ready(Strength::of(&s["strength"]).ok_or("strength")?) } else { Set::Exact(within(&mut cuts, "crossfeed.amount", number(s, "amount").ok_or("number")?, 0.0, CROSS)) }),
            _ => cuts.push(json!({ "code": "unknown", "at": line(&s["type"], 24) })),
        }
    }
    if !v["simple"].is_null() {
        for (k, n) in v["simple"].as_object().ok_or("shape")? {
            let Some(knob) = knobs(side).iter().find(|x| x.id == k).filter(|x| ears || !x.ears) else { cuts.push(json!({ "code": "unknown", "at": format!("simple.{}", line(&json!(k), 24)) })); continue };
            let n = within(&mut cuts, &format!("simple.{k}"), n.as_f64().filter(|n| n.is_finite()).ok_or("number")?, knob.lo, knob.hi).round();
            if n != 0.0 { p.simple.push((knob.id, n)); }
        }
    }
    // Bands on top of one another add up: together they stay under what one of them may do.
    let up = if side == Side::In || ears { UP_EARS } else { UP_BOX };
    let high = peak(&p.bands);
    if high > up + 0.05 {
        let by = up / high;
        for b in p.bands.iter_mut().filter(|b| b.db > 0.0) { b.db = (b.db * by * 100.0).round() / 100.0; }
        // Turning the boosts down by a share may leave a little; the preamplifier takes care of the rest.
        cuts.push(json!({ "code": "sum", "at": "eq", "from": (high * 10.0).round() / 10.0, "to": up }));
    }
    if side == Side::In {
        // Everything digital that can make a microphone louder, together.
        let own = p.press().map_or(0.0, |s| s.back) + peak(&p.tone()).max(0.0) + p.knob("level") * 2.0;
        if p.gain > 0.0 && p.gain + own > GAIN_IN {
            let to = (GAIN_IN - own).max(0.0);
            cuts.push(json!({ "code": "limit", "at": "gain.db", "from": p.gain, "to": to }));
            p.gain = to;
        }
        p.raw = v["raw"].as_array().into_iter().flatten().map(|n| line(n, 80)).filter(|n| !n.is_empty()).take(12).collect();
    }
    Ok((p, cuts))
}

impl Profile {
    pub fn side(&self) -> Side { side(&self.device).unwrap_or(Side::Out) }
    fn knob(&self, id: &str) -> f64 { self.simple.iter().find(|k| k.0 == id).map_or(0.0, |k| k.1) }
    /// The bands of the tone: those set one by one and, over them, those of the simple mode. Together they stay under what
    /// one may do; the boosts share what there is.
    fn tone(&self) -> Vec<Band> {
        let mut o = self.bands.clone();
        o.extend(self.simple.iter().flat_map(|(k, v)| tone(self.side(), k, *v)));
        let (high, up) = (peak(&o), if self.worn || self.side() == Side::In { UP_EARS } else { UP_BOX });
        if high > up { for b in o.iter_mut().filter(|b| b.db > 0.0) { b.db *= up / high; } }
        o
    }
    /// All the bands that run, those of the cut, of the hum and of soft listening included.
    pub fn all(&self) -> Vec<Band> {
        let mut o = Vec::new();
        // A voice has nothing under 80 Hz but the table and the street.
        if let Some(hz) = self.cut.or((self.side() == Side::In && !self.simple.is_empty()).then_some(80.0)) { o.push(Band { shape: Shape::Cut, hz, db: 0.0, q: 0.707 }); }
        // The hum of the mains comes with its multiples, each one weaker.
        if let Some(hz) = self.hum { o.extend([(1.0, 10.0), (2.0, 20.0), (3.0, 30.0)].iter().map(|(k, q)| Band { shape: Shape::Notch, hz: hz * k, db: 0.0, q: *q })); }
        o.extend(self.tone());
        let less = self.less.max(self.knob("soft") * 5.0);
        if less > 0.0 { o.extend(quiet(less)); }
        o
    }
    pub fn press(&self) -> Option<Press> {
        let p = Strength::step(self.knob("even")).map(Set::Ready).or(self.press).map(|s| match s { Set::Ready(s) => s.press(self.side()), Set::Exact(p) => p });
        // At full scale what plays comes out no louder than it went in.
        p.map(|p| if self.side() == Side::Out { Press { back: p.back.min(-p.from * (1.0 - 1.0 / p.ratio)), ..p } } else { p })
    }
    /// How much of the room stays, in dB, when noise is taken away.
    pub fn rest(&self) -> Option<f64> { Strength::step(self.knob("clean")).map(Set::Ready).or(self.noise).map(|s| match s { Set::Ready(s) => s.rest(), Set::Exact(n) => n }) }
    pub fn chain(&self) -> Chain {
        Chain {
            expand: self.expand.filter(|e| e.ratio > 1.0 && e.range > 0.0),
            hiss: Strength::step(self.knob("hiss")).map(Set::Ready).or(self.hiss).map(|s| match s { Set::Ready(s) => s.hiss(), Set::Exact(h) => h }).filter(|h| h.most > 0.0),
            press: self.press(),
            cross: Strength::step(self.knob("room")).map(Set::Ready).or(self.cross).map_or(0.0, |s| match s { Set::Ready(s) => s.cross(), Set::Exact(n) => n }) / 100.0,
            width: self.width / 100.0, balance: self.balance, ceiling: self.top,
        }
    }
    /// What goes before the bands, in dB. On what plays, a boost is made room for, so that nothing gets louder than it was.
    pub fn before(&self) -> f64 {
        match self.side() { Side::Out => self.gain.min(0.0) - peak(&self.all()).max(0.0), Side::In => self.gain + self.knob("level") * 2.0 }
    }
    /// How much louder or softer it gets, to compare with the original at the same volume. The compressor is not counted.
    pub fn louder(&self) -> f64 { louder(&self.all()) + self.before() }
    /// The same sound with nothing left in the simple mode: every knob becomes what it stands for, to go on by hand.
    pub fn open(mut self) -> Result<Self, &'static str> {
        let bands = self.tone();
        if bands.len() > BANDS { return Err("bands"); }
        let c = self.chain();
        if self.side() == Side::In && !self.simple.is_empty() { self.cut = self.cut.or(Some(80.0)); }
        self.gain = if self.side() == Side::In { self.before() } else { self.gain };
        self.less = self.less.max(self.knob("soft") * 5.0);
        if self.knob("even") > 0.0 { self.press = self.press().map(Set::Exact); }
        if self.knob("clean") > 0.0 { self.noise = self.rest().map(Set::Exact); }
        if self.knob("hiss") > 0.0 { self.hiss = c.hiss.map(Set::Exact); }
        if self.knob("room") > 0.0 { self.cross = Some(Set::Exact(c.cross * 100.0)); }
        self.bands = bands.into_iter().map(|b| Band { db: (b.db * 100.0).round() / 100.0, ..b }).collect();
        self.simple.clear();
        Ok(self)
    }
    /// The line the page draws.
    pub fn curve(&self, n: usize) -> Vec<Value> {
        let all = self.all();
        points(n).map(|hz| json!([(hz * 10.0).round() / 10.0, ((sum(&all, hz) + self.before()).max(-60.0) * 100.0).round() / 100.0])).collect()
    }
    pub fn json(&self) -> Value {
        let mut s = Vec::new();
        if let Some(hz) = self.cut { s.push(json!({ "type": "highpass", "hz": hz })); }
        if let Some(hz) = self.hum { s.push(json!({ "type": "hum", "hz": hz })); }
        if let Some(n) = self.noise { s.push(match n { Set::Ready(n) => json!({ "type": "noise", "strength": n.word() }), Set::Exact(n) => json!({ "type": "noise", "leave": n }) }); }
        if !self.bands.is_empty() {
            let bands: Vec<Value> = self.bands.iter().map(|b| json!({ "shape": match b.shape { Shape::Low => "low", Shape::High => "high", Shape::Notch => "notch", _ => "peak" }, "hz": b.hz, "db": b.db, "q": b.q })).collect();
            s.push(json!({ "type": "eq", "bands": bands }));
        }
        if let Some(e) = self.expand { s.push(json!({ "type": "expander", "threshold": e.from, "ratio": e.ratio, "range": e.range })); }
        if let Some(h) = self.hiss { s.push(match h { Set::Ready(n) => json!({ "type": "deesser", "strength": n.word() }), Set::Exact(h) => json!({ "type": "deesser", "hz": h.hz, "share": h.share, "most": h.most }) }); }
        if let Some(c) = self.press { s.push(match c { Set::Ready(n) => json!({ "type": "compressor", "strength": n.word() }), Set::Exact(c) => json!({ "type": "compressor", "threshold": c.from, "ratio": c.ratio, "knee": c.knee, "attack": c.attack, "release": c.release, "makeup": c.back }) }); }
        if self.less > 0.0 { s.push(json!({ "type": "loudness", "less": self.less })); }
        if let Some(c) = self.cross { s.push(match c { Set::Ready(n) => json!({ "type": "crossfeed", "strength": n.word() }), Set::Exact(n) => json!({ "type": "crossfeed", "amount": n }) }); }
        if self.width != 100.0 || self.balance != 0.0 { s.push(json!({ "type": "stereo", "width": self.width, "balance": self.balance })); }
        if self.top != TOP.1 { s.push(json!({ "type": "limiter", "ceiling": self.top })); }
        if self.gain != 0.0 { s.push(json!({ "type": "gain", "db": self.gain })); }
        let mut o = json!({ "device": self.device, "scene": self.scene, "simple": self.simple.iter().map(|(k, v)| (k.to_string(), json!(v))).collect::<serde_json::Map<_, _>>(), "settings": s, "note": self.note });
        if self.side() == Side::In { o["raw"] = json!(self.raw); }
        o
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn out(settings: Value) -> Value { json!({ "device": "usb:1234:abcd:out", "settings": settings }) }
    fn mic(settings: Value) -> Value { json!({ "device": "usb:1234:abcd:in", "settings": settings }) }

    #[test]
    fn what_is_too_much_comes_down() {
        let v = out(json!([{ "type": "eq", "bands": [{ "hz": 5, "db": 20, "q": 40 }, { "hz": 90000, "db": -40 }] }, { "type": "gain", "db": 9 }]));
        let (p, cuts) = check(&v, true).unwrap();
        assert_eq!((p.bands[0].hz, p.bands[0].q, p.bands[1].db, p.gain), (20.0, 6.0, -15.0, 0.0));
        assert!(p.bands[0].db <= 6.0 && cuts.len() >= 5);
        assert!(check(&v, false).unwrap().0.bands[0].db <= 5.0);
        // Nothing gets louder than it was, at any frequency.
        assert!(p.curve(200).iter().all(|c| c[1].as_f64().unwrap() <= 0.02));
    }
    #[test]
    fn many_small_boosts_are_one_big_one() {
        let bands: Vec<Value> = (0..20).map(|i| json!({ "hz": 1000 + i, "db": 6 })).collect();
        let (p, cuts) = check(&mic(json!([{ "type": "eq", "bands": bands }])), false).unwrap();
        assert_eq!(p.bands.len(), 16);
        assert!(peak(&p.bands) <= UP_EARS + 0.1, "{}", peak(&p.bands));
        assert!(cuts.iter().any(|c| c["code"] == "bands") && cuts.iter().any(|c| c["code"] == "sum"));
    }
    #[test]
    fn a_microphone_never_gains_more_than_the_limit() {
        let (p, _) = check(&mic(json!([{ "type": "gain", "db": 40 }, { "type": "compressor", "strength": "strong" }, { "type": "eq", "bands": [{ "hz": 4000, "db": 6 }] }])), false).unwrap();
        assert!(p.gain + 6.0 + peak(&p.bands) <= GAIN_IN + 0.05);
        assert_eq!(check(&mic(json!([{ "type": "gain", "db": 40 }])), false).unwrap().0.gain, 12.0);
    }
    #[test]
    fn what_makes_no_sense_is_refused() {
        for v in [json!(null), json!([]), json!({}), json!({ "device": "x" }), out(json!("x")), out(json!([{ "type": "eq" }])), out(json!([{ "type": "eq", "bands": [{ "hz": "1000", "db": 3 }] }])), out(json!([{ "type": "eq", "bands": [{ "hz": 100 }] }])),
            mic(json!([{ "type": "noise", "strength": "all" }])), mic(json!([{ "type": "noise" }])), out(json!([{ "type": "eq", "bands": [{ "hz": 100, "db": 1, "shape": "square" }] }]))] {
            assert!(check(&v, true).is_err(), "{v}");
        }
    }
    #[test]
    fn what_is_not_of_this_device_is_left_out() {
        let (p, cuts) = check(&out(json!([{ "type": "noise", "strength": "strong" }, { "type": "hum", "hz": 60 }, { "type": "run", "command": "rm" }])), true).unwrap();
        assert!(p.noise.is_none() && p.hum.is_none() && cuts.len() == 3);
        assert_eq!(p.json()["settings"], json!([]));
    }
    #[test]
    fn names_are_kept_on_one_line() {
        let mut v = mic(json!([]));
        v["raw"] = json!(["Di\n} ] evil\u{0}tado", "", 5]);
        v["note"] = json!("a".repeat(900));
        let (p, _) = check(&v, true).unwrap();
        assert_eq!(p.raw, ["Di } ] evil tado"]);
        assert_eq!(p.note.len(), 300);
    }
    #[test]
    fn it_reads_what_it_writes() {
        let v = mic(json!([{ "type": "highpass", "hz": 80 }, { "type": "hum", "hz": 60 }, { "type": "noise", "strength": "medium" }, { "type": "eq", "bands": [{ "hz": 250, "db": -3 }, { "hz": 4000, "db": 2, "q": 2.5 }, { "hz": 9000, "db": -2, "shape": "high" }] }, { "type": "compressor", "strength": "light" }, { "type": "gain", "db": 3 }, { "type": "expander", "threshold": -55 }, { "type": "deesser", "hz": 7000 }]));
        let mut w = out(json!([{ "type": "compressor", "threshold": -30, "ratio": 4 }, { "type": "loudness", "less": 10 }, { "type": "crossfeed", "amount": 28 }, { "type": "stereo", "width": 80, "balance": -2 }, { "type": "limiter", "ceiling": -6 }, { "type": "eq", "bands": [{ "hz": 400, "shape": "notch" }] }]));
        w["simple"] = json!({ "bass": 5, "warmth": 5, "room": 2, "even": 0 });
        for v in [v, w] {
            let (p, cuts) = check(&v, true).unwrap();
            assert!(cuts.is_empty(), "{cuts:?}");
            let (again, cuts) = check(&p.json(), true).unwrap();
            assert!(cuts.is_empty() && again == p);
        }
    }
    #[test]
    fn the_simple_mode_lies_over_the_rest() {
        let mut v = out(json!([{ "type": "compressor", "threshold": -40, "ratio": 8 }, { "type": "eq", "bands": [{ "hz": 100, "db": 6 }] }]));
        v["simple"] = json!({ "even": 1, "bass": 5, "soft": 4, "nothing": 3 });
        let (p, cuts) = check(&v, true).unwrap();
        assert_eq!((cuts.len(), p.press().unwrap().ratio, p.bands[0].db), (1, 1.6, 6.0));
        // Both push the same place up: together they still do no more than one may.
        assert!(peak(&p.tone()) <= UP_EARS + 0.1);
        assert!(p.curve(200).iter().all(|c| c[1].as_f64().unwrap() <= 0.02));
        // Without the knobs, what was under them is there as it was.
        v["simple"] = json!({});
        assert_eq!(check(&v, true).unwrap().0.press().unwrap().ratio, 8.0);
    }
    #[test]
    fn opening_the_simple_mode_changes_nothing() {
        let all = |knobs: Value, mut v: Value| { v["simple"] = knobs; v };
        for v in [all(json!({ "bass": 4, "warmth": 3, "voice": -2, "air": 5, "even": 2, "soft": 3, "room": 2 }), out(json!([{ "type": "eq", "bands": [{ "hz": 100, "db": 5 }] }, { "type": "gain", "db": -2 }]))),
            all(json!({ "clean": 2, "warmth": 2, "clarity": 3, "air": -1, "even": 1, "hiss": 3, "level": 2 }), mic(json!([{ "type": "gain", "db": 1 }])))] {
            let p = check(&v, true).unwrap().0;
            let o = p.clone().open().unwrap();
            // And it still says the same after being written and read.
            let (o, cuts) = check(&o.json(), true).unwrap();
            assert!(cuts.is_empty() && o.simple.is_empty(), "{cuts:?}");
            assert_eq!((o.chain(), o.rest()), (p.chain(), p.rest()));
            for (a, b) in p.curve(80).iter().zip(o.curve(80)) { assert!((a[1].as_f64().unwrap() - b[1].as_f64().unwrap()).abs() < 0.05, "{a} {b}"); }
        }
    }
    #[test]
    fn what_plays_is_never_louder_at_its_loudest() {
        for c in [json!({ "type": "compressor", "threshold": -50, "ratio": 10, "makeup": 12 }), json!({ "type": "compressor", "threshold": -6, "ratio": 1.2, "makeup": 12 }), json!({ "type": "compressor", "strength": "strong" })] {
            let p = check(&out(json!([c])), true).unwrap().0.press().unwrap();
            assert!(p.at(0.0) <= 0.01, "{p:?}");
        }
    }
}
