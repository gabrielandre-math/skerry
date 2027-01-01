// The filters that PipeWire runs inside a device, written as it reads them. Only what comes with PipeWire is used, so
// that everything works without installing anything. What each filter does was measured, not assumed: see the notes.
use std::f64::consts::TAU;

/// The rate the times below are counted in. At another one they stay right within a sample.
const RATE: f64 = 48000.0;
/// How far ahead the limiter looks, as a power of two of samples: 256 of them, 5.3 ms.
const AHEAD: u32 = 8;

#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Shape { Peak, Low, High, Cut, Notch }

/// One band of an equalizer.
#[derive(Clone, Copy, PartialEq, Debug)]
pub struct Band { pub shape: Shape, pub hz: f64, pub db: f64, pub q: f64 }

impl Band {
    fn label(&self) -> &'static str {
        match self.shape { Shape::Peak => "bq_peaking", Shape::Low => "bq_lowshelf", Shape::High => "bq_highshelf", Shape::Cut => "bq_highpass", Shape::Notch => "bq_notch" }
    }
    /// How much it changes a tone, in dB. The usual formulas of these filters; PipeWire's agree within 0.02 dB.
    pub fn at(&self, hz: f64) -> f64 {
        let (s, c) = (TAU * self.hz / RATE).sin_cos();
        let (a, al) = (10f64.powf(self.db / 40.0), s / (2.0 * self.q));
        let r = 2.0 * a.sqrt() * al;
        let (b, d) = match self.shape {
            Shape::Peak => ([1.0 + al * a, -2.0 * c, 1.0 - al * a], [1.0 + al / a, -2.0 * c, 1.0 - al / a]),
            Shape::Cut => ([(1.0 + c) / 2.0, -(1.0 + c), (1.0 + c) / 2.0], [1.0 + al, -2.0 * c, 1.0 - al]),
            Shape::Notch => ([1.0, -2.0 * c, 1.0], [1.0 + al, -2.0 * c, 1.0 - al]),
            Shape::Low => ([a * (a + 1.0 - (a - 1.0) * c + r), 2.0 * a * (a - 1.0 - (a + 1.0) * c), a * (a + 1.0 - (a - 1.0) * c - r)], [a + 1.0 + (a - 1.0) * c + r, -2.0 * (a - 1.0 + (a + 1.0) * c), a + 1.0 + (a - 1.0) * c - r]),
            Shape::High => ([a * (a + 1.0 + (a - 1.0) * c + r), -2.0 * a * (a - 1.0 + (a + 1.0) * c), a * (a + 1.0 + (a - 1.0) * c - r)], [a + 1.0 - (a - 1.0) * c + r, 2.0 * (a - 1.0 - (a + 1.0) * c), a + 1.0 - (a - 1.0) * c - r]),
        };
        let power = |k: [f64; 3]| {
            let w = TAU * hz / RATE;
            (k[0] + k[1] * w.cos() + k[2] * (2.0 * w).cos()).powi(2) + (k[1] * w.sin() + k[2] * (2.0 * w).sin()).powi(2)
        };
        10.0 * (power(b) / power(d)).max(1e-12).log10()
    }
}

/// Points evenly spread to the ear, from 20 Hz to 20 kHz.
pub fn points(n: usize) -> impl Iterator<Item = f64> {
    (0..n).map(move |i| 20.0 * 1000f64.powf(i as f64 / (n - 1) as f64))
}
pub fn sum(bands: &[Band], hz: f64) -> f64 { bands.iter().map(|b| b.at(hz)).sum() }
/// The highest point of all of them together.
pub fn peak(bands: &[Band]) -> f64 {
    points(400).chain(bands.iter().map(|b| b.hz)).map(|hz| sum(bands, hz)).fold(f64::MIN, f64::max)
}
/// How much louder or softer music gets with them, to compare the two at the same volume. The weights are those of the
/// loudness of broadcasting (ITU-R BS.1770), over the spectrum music usually has: even per octave, and 2 dB less for each
/// one above 4 kHz.
pub fn louder(bands: &[Band]) -> f64 {
    const HEAD: [Band; 2] = [Band { shape: Shape::High, hz: 1682.0, db: 4.0, q: 0.707 }, Band { shape: Shape::Cut, hz: 38.1, db: 0.0, q: 0.5 }];
    let (mut with, mut all) = (0.0, 0.0);
    for hz in points(200) {
        let w = 10f64.powf(sum(&HEAD, hz) / 10.0) / (1.0 + (hz / 4000.0).powi(2)).powf(1.0 / 3.0);
        with += w * 10f64.powf(sum(bands, hz) / 10.0);
        all += w;
    }
    10.0 * (with / all).log10()
}
/// What the ear loses when music plays `less` dB softer than it was made to (ISO 226, from 80 phon down): mostly bass, and
/// a little of the highest. These two follow the curves within 0.5 dB.
pub fn quiet(less: f64) -> [Band; 2] {
    [Band { shape: Shape::Low, hz: 130.0, db: 0.525 * less, q: 0.4 }, Band { shape: Shape::High, hz: 9000.0, db: 0.14 * less, q: 0.7 }]
}

/// A graph being written: the filters and what is tied to what.
#[derive(Default)]
struct Graph { nodes: Vec<String>, links: Vec<String> }

fn num(v: f64) -> String {
    // Six places are not enough for the delay of one sample.
    let s = format!("{v:.9}");
    let s = s.trim_end_matches('0');
    if s.ends_with('.') { format!("{s}0") } else { s.into() }
}
fn gain(db: f64) -> f64 { 10f64.powf(db / 20.0) }
fn ports(all: &[String]) -> String { all.iter().map(|p| format!("\"{p}\"")).collect::<Vec<_>>().join(" ") }

/// The two numbers of a filter with one pole, already rounded to what is written.
fn pole(hz: f64, rate: f64) -> (f64, f64) {
    let a = (2.0 * std::f64::consts::PI * hz / rate * 1e9).round() / 1e9;
    (a, a - 1.0)
}

impl Graph {
    fn raw(&mut self, name: &str, text: String, input: &str, output: &str) -> String {
        self.nodes.push(format!("{{ {text} }}"));
        if !input.is_empty() { self.tie(input, &format!("{name}:In")); }
        format!("{name}:{output}")
    }
    /// Adds a filter fed by `input` and gives back where it comes out.
    fn add(&mut self, name: &str, label: &str, controls: &[(&str, f64)], input: &str) -> String {
        let c: String = controls.iter().map(|(k, v)| format!(" \"{k}\" = {}", num(*v))).collect();
        self.raw(name, format!("type = builtin name = {name} label = {label}{}", if c.is_empty() { c } else { format!(" control = {{{c} }}") }), input, "Out")
    }
    fn tie(&mut self, from: &str, to: &str) { self.links.push(format!("{{ output = \"{from}\" input = \"{to}\" }}")); }
    fn join(&mut self, name: &str, label: &str, controls: &[(&str, f64)], inputs: &[&str]) -> String {
        let o = self.add(name, label, controls, "");
        for (i, p) in inputs.iter().enumerate() { self.tie(p, &format!("{name}:In {}", i + 1)); }
        o
    }
    fn late(&mut self, name: &str, samples: f64, input: &str) -> String {
        self.raw(name, format!("type = builtin name = {name} label = delay config = {{ \"max-delay\" = 0.2 }} control = {{ \"Delay (s)\" = {} }}", num(samples / RATE)), input, "Out")
    }
    /// Follows slowly. The ready-made low-pass keeps its numbers in 32 bits: this low it settles several dB off, and at
    /// 96 kHz it never settles, so this one has a single pole and its own numbers for each rate.
    fn follow(&mut self, name: &str, ms: f64, input: &str) -> String {
        let hz = 1000.0 / (TAU * ms);
        let each: String = [44100.0, 48000.0, 88200.0, 96000.0, 176400.0, 192000.0].iter().map(|r| {
            let (b, a) = pole(hz, *r);
            format!(" {{ rate = {r} b0 = {} b1 = 0.0 b2 = 0.0 a0 = 1.0 a1 = {} a2 = 0.0 }}", num(b), num(a))
        }).collect();
        self.raw(name, format!("type = builtin name = {name} label = bq_raw config = {{ coefficients = [{each} ] }}"), input, "Out")
    }
    fn text(&self, inputs: &[String], outputs: &[String]) -> String {
        format!("{{ nodes = [ {} ] links = [ {} ] inputs = [ {} ] outputs = [ {} ] }}", self.nodes.join(" "), self.links.join(" "), ports(inputs), ports(outputs))
    }

    /// The loudest of the channels, held for as long as the limiter looks ahead.
    fn held(&mut self, p: &str, inputs: &[String]) -> String {
        let abs: Vec<String> = inputs.iter().enumerate().map(|(i, x)| self.add(&format!("{p}a{i}"), "abs", &[], x)).collect();
        let mut h = self.join(&format!("{p}p"), "max", &[], &abs.iter().map(String::as_str).collect::<Vec<_>>());
        for i in 0..AHEAD {
            let d = self.late(&format!("{p}hd{i}"), f64::from(1 << i), &h);
            h = self.join(&format!("{p}hm{i}"), "max", &[], &[&h, &d]);
        }
        h
    }
    /// Turns everything down just before a peak that would pass the ceiling arrives, and back up slowly after it.
    fn limit(&mut self, p: &str, inputs: &[String], top: f64) -> Vec<String> {
        let h = self.held(p, inputs);
        let slow = self.follow(&format!("{p}lp"), 80.0, &h);
        let env = self.join(&format!("{p}e"), "max", &[], &[&h, &slow]);
        let env = self.add(&format!("{p}f"), "clamp", &[("Min", top), ("Max", 1000.0)], &env);
        let g = self.add(&format!("{p}i"), "recip", &[], &env);
        let mut g = self.add(&format!("{p}t"), "linear", &[("Mult", top), ("Add", 0.0)], &g);
        // An average over the same stretch: the turn is smooth, and complete when the peak gets here.
        for i in 0..AHEAD {
            let d = self.late(&format!("{p}ad{i}"), f64::from(1 << i), &g);
            g = self.join(&format!("{p}am{i}"), "mixer", &[("Gain 1", 0.5), ("Gain 2", 0.5)], &[&g, &d]);
        }
        inputs.iter().enumerate().map(|(i, x)| {
            let d = self.late(&format!("{p}x{i}"), f64::from((1 << AHEAD) - 1), x);
            let v = self.join(&format!("{p}v{i}"), "mult", &[], &[&d, &g]);
            self.add(&format!("{p}c{i}"), "clamp", &[("Min", -top), ("Max", top)], &v)
        }).collect()
    }
    /// The level as an ear follows it: up in `attack`, down in `release`. In tens of dB, two of them for 20 dB, because the
    /// logarithm of PipeWire does not take a multiplier above 10.
    fn level(&mut self, p: &str, inputs: &[String], attack: f64, release: f64) -> String {
        let h = self.held(p, inputs);
        let fast = self.follow(&format!("{p}r"), attack, &h);
        let slow = self.follow(&format!("{p}d"), release, &h);
        let env = self.join(&format!("{p}e"), "max", &[], &[&fast, &slow]);
        let env = self.add(&format!("{p}f"), "clamp", &[("Min", 1e-5), ("Max", 1000.0)], &env);
        self.add(&format!("{p}l"), "log", &[("Base", 10.0), ("M1", 1.0), ("M2", 1.0)], &env)
    }
    /// `l` between two levels in dB, counted from the first one.
    fn over(&mut self, name: &str, l: &str, from: f64, to: f64) -> String {
        let d = self.add(&format!("{name}s"), "linear", &[("Mult", 1.0), ("Add", -from / 20.0)], l);
        self.add(&format!("{name}c"), "clamp", &[("Min", 0.0), ("Max", (to - from) / 20.0)], &d)
    }
    fn compress(&mut self, p: &str, inputs: &[String], c: Press) -> Vec<String> {
        let l = self.level(p, inputs, c.attack, c.release);
        let k = 1.0 / c.ratio - 1.0;
        let w = c.knee.max(0.0);
        let hard = self.over(&format!("{p}h"), &l, c.from + w / 2.0, c.from + w / 2.0 + 60.0);
        let mut g = self.add(&format!("{p}k"), "linear", &[("Mult", k), ("Add", c.back / 20.0)], &hard);
        if w >= 1.0 {
            // The turn: a parabola that leaves flat and arrives with the slope of the rest.
            let t = self.over(&format!("{p}t"), &l, c.from - w / 2.0, c.from + w / 2.0);
            let t = self.join(&format!("{p}q"), "mult", &[], &[&t, &t]);
            let t = self.add(&format!("{p}u"), "linear", &[("Mult", k / (2.0 * w / 20.0)), ("Add", 0.0)], &t);
            g = self.join(&format!("{p}y"), "mixer", &[], &[&g, &t]);
        }
        self.turn(p, inputs, &g)
    }
    /// Everything up or down by what `g` says, in tens of dB.
    fn turn(&mut self, p: &str, inputs: &[String], g: &str) -> Vec<String> {
        let g = self.add(&format!("{p}g"), "exp", &[("Base", 10.0)], g);
        inputs.iter().enumerate().map(|(i, x)| self.join(&format!("{p}v{i}"), "mult", &[], &[x, &g])).collect()
    }
    fn expand(&mut self, p: &str, inputs: &[String], c: Expand) -> Vec<String> {
        let l = self.level(p, inputs, 2.0, 150.0);
        let d = self.add(&format!("{p}k"), "linear", &[("Mult", c.ratio - 1.0), ("Add", -(c.ratio - 1.0) * c.from / 20.0)], &l);
        let d = self.add(&format!("{p}c"), "clamp", &[("Min", -c.range / 20.0), ("Max", 0.0)], &d);
        // A breath more before it closes, so that the end of a word is not cut.
        let d = self.follow(&format!("{p}z"), 8.0, &d);
        self.turn(p, inputs, &d)
    }
    fn hush(&mut self, p: &str, inputs: &[String], c: Hiss) -> Vec<String> {
        inputs.iter().enumerate().map(|(i, x)| {
            let n = |s: &str| format!("{p}{s}{i}");
            let band = self.add(&n("b"), "bq_bandpass", &[("Freq", c.hz), ("Q", 1.2)], x);
            let [s, all] = [("s", band.clone()), ("t", x.clone())].map(|(k, from)| { let a = self.add(&n(&format!("{k}a")), "abs", &[], &from); self.follow(&n(&format!("{k}f")), 4.0, &a) });
            let s = self.add(&n("c"), "clamp", &[("Min", 1e-4), ("Max", 100.0)], &s);
            let s = self.add(&n("i"), "recip", &[], &s);
            let r = self.join(&n("r"), "mult", &[], &[&all, &s]);
            let r = self.add(&n("m"), "linear", &[("Mult", gain(c.share)), ("Add", 0.0)], &r);
            let g = self.add(&n("g"), "clamp", &[("Min", gain(-c.most)), ("Max", 1.0)], &r);
            // Only that band goes down, and the rest of the voice is not touched.
            let g = self.add(&n("d"), "linear", &[("Mult", 1.0), ("Add", -1.0)], &g);
            let d = self.join(&n("v"), "mult", &[], &[&band, &g]);
            self.join(&n("o"), "mixer", &[], &[x, &d])
        }).collect()
    }
    /// What each ear gets from the two sides. What is equal in both comes out exactly as it went in.
    fn sides(&mut self, x: &[String], c: &Chain) -> Vec<String> {
        let mut x = x.to_vec();
        if c.cross > 0.0 {
            // A loudspeaker reaches both ears, low sounds most of all and a little later; the filter brings that delay.
            let low: Vec<String> = (0..2).map(|i| self.add(&format!("xl{i}"), "bq_lowpass", &[("Freq", 700.0), ("Q", 0.5)], &x[i])).collect();
            x = (0..2).map(|i| { let less = self.add(&format!("xn{i}"), "linear", &[("Mult", -c.cross), ("Add", 0.0)], &low[i]); self.join(&format!("xo{i}"), "mixer", &[("Gain 1", 1.0), ("Gain 2", 1.0), ("Gain 3", c.cross)], &[&x[i], &less, &low[1 - i]]) }).collect();
        }
        if c.width != 1.0 {
            let (own, other) = ((1.0 + c.width) / 2.0, (1.0 - c.width) / 2.0);
            x = (0..2).map(|i| { let o = self.add(&format!("wo{i}"), "linear", &[("Mult", other), ("Add", 0.0)], &x[1 - i]); self.join(&format!("ww{i}"), "mixer", &[("Gain 1", own), ("Gain 2", 1.0)], &[&x[i], &o]) }).collect();
        }
        if c.balance != 0.0 {
            let less = gain(-c.balance.abs());
            let i = usize::from(c.balance < 0.0);
            x[i] = self.add("bal", "linear", &[("Mult", less), ("Add", 0.0)], &x[i]);
        }
        x
    }
}

/// A compressor: above `from` (dB) it goes up by 1 for every `ratio`, and all of it comes back up by `back`. `knee` is how
/// many dB the turn takes; the times are in ms.
#[derive(Clone, Copy, PartialEq, Debug)]
pub struct Press { pub from: f64, pub ratio: f64, pub back: f64, pub knee: f64, pub attack: f64, pub release: f64 }
impl Press {
    /// What it does to a steady tone of this level, in dB.
    pub fn at(&self, db: f64) -> f64 {
        let (k, w) = (1.0 / self.ratio - 1.0, self.knee);
        let over = db - self.from;
        self.back + if over <= -w / 2.0 { 0.0 } else if over < w / 2.0 { k * (over + w / 2.0).powi(2) / (2.0 * w) } else { k * over }
    }
}
/// Below `from` it goes down by `ratio` for every 1, never by more than `range` dB: quiet gets quieter.
#[derive(Clone, Copy, PartialEq, Debug)]
pub struct Expand { pub from: f64, pub ratio: f64, pub range: f64 }
/// Holds a hissing "s" around `hz` at `share` dB from the whole voice, by no more than `most` dB. It compares the two, so
/// it works the same with a voice near or far.
#[derive(Clone, Copy, PartialEq, Debug)]
pub struct Hiss { pub hz: f64, pub share: f64, pub most: f64 }

/// Everything that answers to how loud the sound is, and what mixes the two sides.
#[derive(Clone, Copy, PartialEq, Debug)]
pub struct Chain { pub expand: Option<Expand>, pub hiss: Option<Hiss>, pub press: Option<Press>, /// How much of the low sounds of each side goes to the other ear, from 0 to 0.4.
    pub cross: f64, /// 0 is mono, 1 is as it was.
    pub width: f64, /// dB to the right; the other side goes down, none goes up.
    pub balance: f64, /// dBFS that nothing passes.
    pub ceiling: f64 }
impl Default for Chain { fn default() -> Self { Chain { expand: None, hiss: None, press: None, cross: 0.0, width: 1.0, balance: 0.0, ceiling: -1.0 } } }

/// What takes noise away, and how much of the room stays: total silence between words sounds false.
#[derive(Clone, PartialEq, Debug)]
pub struct Clean { pub engine: Engine, pub rest: f64 }
#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Engine { Rnnoise, DeepFilter }
impl Engine {
    pub fn file(self) -> &'static str { match self { Engine::Rnnoise => "/usr/lib/ladspa/librnnoise_ladspa.so", Engine::DeepFilter => "/usr/lib/ladspa/libdeep_filter_ladspa.so" } }
    pub fn name(self) -> &'static str { match self { Engine::Rnnoise => "rnnoise", Engine::DeepFilter => "deepfilter" } }
}

/// How many places a device has here. PipeWire runs them from the last to the first, on what plays and on what records.
pub const SLOTS: usize = 5;
pub const GATE: usize = 0;
pub const DYNAMICS: usize = 1;
pub const LANES: [usize; 2] = [3, 2];
pub const NOISE: usize = 4;

/// Changes nothing: keeps a place in a rule.
pub fn nothing() -> String { "{ nodes = [ { type = builtin name = none label = copy } ] inputs = [ \"none:In\" ] outputs = [ \"none:Out\" ] }".into() }

/// 1 - smooth(c): exactly the same sound while c is 0, from the first sample on, so it can come and go unheard. Setting
/// `door:Add` to 1 closes it in 30 ms.
pub fn gate() -> String {
    let mut g = Graph::default();
    let x = g.add("pe", "copy", &[], "");
    let c = g.add("door", "linear", &[("Mult", 0.0), ("Add", 0.0)], &x);
    let c = g.add("ps", "bq_lowpass", &[("Freq", 50.0), ("Q", 0.5)], &c);
    let c = g.add("pg", "linear", &[("Mult", -1.0), ("Add", 1.0)], &c);
    let o = g.join("pv", "mult", &[], &[&x, &c]);
    g.text(&["pe:In".into()], &[o])
}

/// One of the two lanes of the equalizer: out = in + m * (equalized - in), where m rises by itself from 0. The new one
/// comes in while the other leaves (`<lane>:Add` to 0), with no silence and no click.
pub fn lane(which: usize, bands: &[Band], db: f64) -> String {
    let p = ["va", "vb"][which];
    let n = |s: &str| format!("{p}{s}");
    let mut g = Graph::default();
    let x = g.add(&n("e"), "copy", &[], "");
    let mut f = x.clone();
    if !bands.is_empty() {
        let all: String = bands.iter().map(|b| format!(" {{ type = {} freq = {} gain = {} q = {} }}", b.label(), num(b.hz), num(b.db), num(b.q))).collect();
        // Saying the ports out loud avoids a defect of PipeWire 1.6 that turns silence into noise on a mono device.
        g.nodes.push(format!("{{ type = builtin name = {p}q label = param_eq config = {{ filters = [{all} ] }} }}"));
        g.tie(&x, &n("q:In 1"));
        f = n("q:Out 1");
    }
    let f = g.add(&n("w"), "linear", &[("Mult", gain(db)), ("Add", 0.0)], &f);
    let m = g.add(p, "linear", &[("Mult", 0.0), ("Add", 1.0)], &x);
    let m = g.add(&n("m"), "bq_lowpass", &[("Freq", 50.0), ("Q", 0.5)], &m);
    let r = g.add(&n("n"), "linear", &[("Mult", -1.0), ("Add", 1.0)], &m);
    let dry = g.join(&n("s"), "mult", &[], &[&x, &r]);
    let wet = g.join(&n("u"), "mult", &[], &[&f, &m]);
    let o = g.join(&n("z"), "mixer", &[], &[&dry, &wet]);
    g.text(&[n("e:In")], &[o])
}

/// What answers to the level, and the limiter that everything passes. The channels are turned down together, so that what
/// is in the middle stays there; when their number is not known or does not fit, each looks after itself.
pub fn dynamics(channels: usize, c: &Chain) -> String {
    let n = if (1..=8).contains(&channels) { channels } else { 1 };
    let mut g = Graph::default();
    let mut x: Vec<String> = (0..n).map(|i| g.add(&format!("e{i}"), "copy", &[], "")).collect();
    if let Some(e) = c.expand { x = g.expand("p", &x, e); }
    if let Some(h) = c.hiss { x = g.hush("h", &x, h); }
    if let Some(p) = c.press { x = g.compress("c", &x, p); }
    if channels == 2 { x = g.sides(&x, c); }
    let o = g.limit("l", &x, gain(c.ceiling));
    g.text(&(0..n).map(|i| format!("e{i}:In")).collect::<Vec<_>>(), &o)
}

pub fn clean(c: &Clean) -> String {
    let (label, controls, i, o) = match c.engine {
        Engine::Rnnoise => ("noise_suppressor_mono", format!("\"VAD Threshold (%)\" = 0.0 \"VAD Grace Period (ms)\" = 200 \"Dry Mix\" = {}", num(gain(c.rest))), "Input", "Output"),
        Engine::DeepFilter => ("deep_filter_mono", format!("\"Attenuation Limit (dB)\" = {}", num(-c.rest)), "Audio In", "Audio Out"),
    };
    format!("{{ nodes = [ {{ type = ladspa name = rn plugin = \"{}\" label = {label} control = {{ {controls} }} }} ] inputs = [ \"rn:{i}\" ] outputs = [ \"rn:{o}\" ] }}", c.engine.file())
}

// ---- 7.1 on two ears

/// The places of the eight channels, as PipeWire orders them.
pub const EIGHT: [&str; 8] = ["FL", "FR", "FC", "LFE", "RL", "RR", "SL", "SR"];
#[derive(Clone, PartialEq, Debug)]
pub struct Room { pub sofa: String, pub gain: f64, /// Degrees, to the left of the front, and dB, for each box but the low one.
    pub boxes: [(f64, f64); 8] }

/// Eight channels in, two out: each box is heard from its own side, and the sum passes the limiter.
pub fn room(r: &Room) -> String {
    let mut g = Graph::default();
    let (mut left, mut right, mut inputs) = (Vec::new(), Vec::new(), Vec::new());
    for (name, (az, _)) in EIGHT.iter().zip(&r.boxes) {
        if *name == "LFE" {
            inputs.push("lfe:In".into());
            let o = g.add("lfe", "copy", &[], "");
            left.push(o.clone());
            right.push(o);
            continue;
        }
        g.nodes.push(format!("{{ type = sofa name = s{name} label = spatializer config = {{ filename = {} }} control = {{ \"Azimuth\" = {} \"Elevation\" = 0.0 \"Radius\" = 1.4 }} }}", serde_json::Value::from(r.sofa.as_str()), num(az.rem_euclid(360.0))));
        inputs.push(format!("s{name}:In"));
        let (l, r) = (format!("s{name}:Out L"), format!("s{name}:Out R"));
        if *name == "FC" {
            // No real head is the same on both sides, and voices, which live here, would lean up to 1.2 dB to one of them.
            let o = g.join("mid", "mixer", &[("Gain 1", 0.5), ("Gain 2", 0.5)], &[&l, &r]);
            left.push(o.clone());
            right.push(o);
            continue;
        }
        left.push(l);
        right.push(r);
    }
    let gains: Vec<(String, f64)> = r.boxes.iter().enumerate().map(|(i, (_, db))| (format!("Gain {}", i + 1), gain(*db + r.gain))).collect();
    let gains: Vec<(&str, f64)> = gains.iter().map(|(k, v)| (k.as_str(), *v)).collect();
    let both: Vec<String> = [("mL", left), ("mR", right)].iter().map(|(n, x)| g.join(n, "mixer", &gains, &x.iter().map(String::as_str).collect::<Vec<_>>())).collect();
    let o = g.limit("l", &both, gain(-1.0));
    g.text(&inputs, &o)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn bands_do_what_they_say() {
        let b = Band { shape: Shape::Peak, hz: 1000.0, db: 6.0, q: 1.0 };
        assert!((b.at(1000.0) - 6.0).abs() < 0.01 && b.at(30.0).abs() < 0.05);
        let b = Band { shape: Shape::Low, hz: 120.0, db: 4.0, q: 0.7 };
        assert!((b.at(20.0) - 4.0).abs() < 0.2 && b.at(4000.0).abs() < 0.05);
        let b = Band { shape: Shape::Cut, hz: 80.0, db: 0.0, q: 0.707 };
        assert!((b.at(80.0) + 3.0).abs() < 0.05 && b.at(20.0) < -20.0 && b.at(1000.0).abs() < 0.05);
        assert!(Band { shape: Shape::Notch, hz: 60.0, db: 0.0, q: 30.0 }.at(60.0) < -40.0);
    }
    #[test]
    fn the_highest_point_counts_bands_that_add_up() {
        let b = |hz| Band { shape: Shape::Peak, hz, db: 6.0, q: 0.7 };
        assert!((peak(&[b(1000.0)]) - 6.0).abs() < 0.01);
        assert!(peak(&[b(1000.0), b(1100.0)]) > 11.0);
        assert!(louder(&[]).abs() < 1e-9 && louder(&[b(1000.0)]) > 1.0 && louder(&[Band { db: -6.0, ..b(1000.0) }]) < -0.5);
    }
    #[test]
    fn graphs_are_whole() {
        let bands = [Band { shape: Shape::Peak, hz: 1000.0, db: -3.0, q: 1.0 }];
        let press = Press { from: -24.0, ratio: 2.5, back: 3.0, knee: 6.0, attack: 10.0, release: 150.0 };
        let all = Chain { expand: Some(Expand { from: -50.0, ratio: 2.0, range: 12.0 }), hiss: Some(Hiss { hz: 6500.0, share: -10.0, most: 8.0 }), press: Some(press), cross: 0.3, width: 1.2, balance: -3.0, ceiling: -3.0 };
        let mut boxes = [(0.0, 0.0); 8];
        boxes[0] = (30.0, 0.0);
        let room = Room { sofa: "/a \"b\"/c.sofa".into(), gain: 0.0, boxes };
        for g in [nothing(), gate(), lane(0, &bands, 0.0), lane(1, &[], -3.0), dynamics(2, &Chain::default()), dynamics(2, &all), dynamics(1, &all), dynamics(8, &all), dynamics(0, &all), dynamics(32, &Chain::default()), clean(&Clean { engine: Engine::Rnnoise, rest: -20.0 }), super::room(&room)] {
            assert_eq!(g.matches('{').count(), g.matches('}').count(), "{g}");
            assert_eq!(g.matches('[').count(), g.matches(']').count(), "{g}");
            // Every port that is tied belongs to a filter that is there, and every name is used once.
            let names: Vec<&str> = g.split(" name = ").skip(1).map(|s| s.split(' ').next().unwrap()).collect();
            let once: std::collections::BTreeSet<&str> = names.iter().copied().collect();
            assert_eq!(names.len(), once.len(), "{g}");
            for l in g.split("output = \"").skip(1).chain(g.split("input = \"").skip(1)) { assert!(once.contains(l.split(':').next().unwrap()), "{l}"); }
            assert!(!g.contains("NaN") && !g.contains("inf "));
        }
    }
    #[test]
    fn slow_filters_settle_in_32_bits() {
        for ms in [1.0, 10.0, 80.0, 150.0, 600.0] {
            let hz = 1000.0 / (TAU * ms);
            for rate in [44100.0, 48000.0, 96000.0, 192000.0] {
                let (b, a) = pole(hz, rate);
                let settles = f64::from(b as f32) / (1.0 + f64::from(a as f32));
                assert!((20.0 * settles.log10()).abs() < 0.1, "{hz} Hz, {rate}: {settles}");
            }
        }
        // None of the others goes this low: with two poles they would be off by several dB.
        let g = dynamics(2, &Chain { cross: 0.3, hiss: Some(Hiss { hz: 6500.0, share: -10.0, most: 8.0 }), press: Some(Press { from: -24.0, ratio: 2.0, back: 0.0, knee: 6.0, attack: 100.0, release: 1000.0 }), ..Default::default() });
        for f in g.split("\"Freq\" = ").skip(1) { assert!(f.split(' ').next().unwrap().parse::<f64>().unwrap() >= 30.0); }
    }
    #[test]
    fn the_knee_has_no_corner() {
        let p = Press { from: -24.0, ratio: 3.0, back: 0.0, knee: 8.0, attack: 10.0, release: 150.0 };
        assert!(p.at(-40.0).abs() < 1e-9 && (p.at(-6.0) + 12.0).abs() < 1e-9);
        for db in [-28.0, -20.0] { assert!((p.at(db + 0.001) - p.at(db - 0.001)).abs() < 0.01); }
        assert!((p.at(-24.0) + 4.0 / 6.0).abs() < 0.01);
    }
    #[test]
    fn soft_listening_follows_iso_226() {
        // At 20 dB under the usual level the standard asks for +7.6 dB at 63 Hz, +3.9 at 200, +1.2 at 500 and +1.4 at 10 kHz.
        let b = quiet(20.0);
        for (hz, db) in [(63.0, 7.6), (200.0, 3.9), (500.0, 1.2), (10000.0, 1.4)] { assert!((sum(&b, hz) - sum(&b, 1000.0) - db).abs() < 1.0, "{hz}: {}", sum(&b, hz)); }
    }
    #[test]
    fn numbers_keep_one_sample() {
        assert_eq!(num(1.0 / 48000.0), "0.000020833");
        assert_eq!((num(1.0), num(-0.5), num(0.0)), ("1.0".into(), "-0.5".into(), "0.0".into()));
    }
}
