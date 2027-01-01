// Keyboards with open firmware (QMK), through the channel their configurator uses. A light set here lives in the memory
// that is lost with the power: what the keyboard has saved stays as it was until somebody asks to save.
use super::hid::Wire;
use super::{Lamp, Tones};
use serde_json::{Value, json};
use std::io;
use std::time::Duration;

const SIZE: usize = 32;
/// The groups of lights a keyboard may have, in the order they are tried: for each key, under the keys, one colour behind them.
const GROUPS: [u8; 3] = [3, 2, 1];
const BRIGHT: u8 = 1;
const EFFECT: u8 = 2;
const SPEED: u8 = 3;
const COLOR: u8 = 4;

pub struct Via { wire: Box<dyn Wire>, pub version: u16, pub group: Option<u8>, base: u8 }

impl Via {
    pub fn new(wire: Box<dyn Wire>) -> io::Result<Via> {
        let mut v = Via { wire, version: 0, group: None, base: 255 };
        let r = v.say(&[0x01])?;
        v.version = (r[1] as u16) << 8 | r[2] as u16;
        if v.version < 9 { return Err(io::ErrorKind::Unsupported.into()) }
        v.group = GROUPS.into_iter().find(|g| v.read(*g, BRIGHT).is_ok());
        Ok(v)
    }

    fn say(&mut self, words: &[u8]) -> io::Result<[u8; SIZE]> {
        let mut out = [0; SIZE + 1];
        out[1..=words.len()].copy_from_slice(words);
        let mut back = [0; SIZE];
        // Everybody who has this keyboard open hears every answer: ours repeats what was asked, or says it does not know it.
        self.wire.talk(&out, &mut back, &|b| (b[0] == words[0] || b[0] == 0xFF) && b[1..words.len()] == words[1..])?;
        if back[0] == words[0] { Ok(back) } else { Err(io::ErrorKind::Unsupported.into()) }
    }

    /// Where a value lives: older keyboards have one number for each, newer ones a group and a number.
    fn place(&self, group: u8, what: u8) -> io::Result<Vec<u8>> {
        if self.version >= 12 { return Ok(vec![group, what]) }
        match (group, what) {
            (2, w) => Ok(vec![0x7F + w]),
            (1, BRIGHT | EFFECT) => Ok(vec![0x08 + what]),
            _ => Err(io::ErrorKind::Unsupported.into()),
        }
    }
    fn read(&mut self, group: u8, what: u8) -> io::Result<[u8; 2]> {
        let p = self.place(group, what)?;
        let r = self.say(&[&[0x08], &p[..]].concat())?;
        Ok([r[1 + p.len()], r[2 + p.len()]])
    }
    fn write(&mut self, what: u8, v: &[u8]) -> io::Result<()> {
        let p = self.place(self.group.ok_or(io::ErrorKind::Unsupported)?, what)?;
        self.say(&[&[0x07], &p[..], v].concat()).map(|_| ())
    }

    pub fn now(&mut self) -> io::Result<Value> {
        let g = self.group.ok_or(io::ErrorKind::Unsupported)?;
        let (bright, mode) = (self.read(g, BRIGHT)?[0], self.read(g, EFFECT)?[0]);
        let (speed, color) = if g == 1 { (0, [0, 0]) } else { (self.read(g, SPEED)?[0], self.read(g, COLOR)?) };
        Ok(json!({ "group": g, "mode": mode, "bright": bright, "speed": speed, "hue": color[0], "full": color[1] }))
    }
    fn put(&mut self, v: &Value) -> io::Result<()> {
        let n = |k: &str| v[k].as_u64().unwrap_or(0) as u8;
        self.write(EFFECT, &[n("mode")])?;
        if self.group != Some(1) {
            self.write(SPEED, &[n("speed")])?;
            self.write(COLOR, &[n("hue"), n("full")])?;
        }
        self.write(BRIGHT, &[n("bright")])
    }
    /// What the person chose in the settings, which stays after the power goes.
    pub fn choose(&mut self, v: &Value) -> io::Result<()> {
        self.put(v)?;
        let p: Vec<u8> = if self.version >= 12 { vec![0x09, self.group.unwrap_or(0)] } else { vec![0x09] };
        self.say(&p).map(|_| ())
    }

    // ---- the keys
    /// Some of these keep their own definition inside, packed, and give it away in pieces.
    fn inside(&mut self, words: &[u8]) -> io::Result<[u8; SIZE]> {
        let mut out = [0; SIZE + 1];
        out[1..=words.len()].copy_from_slice(words);
        let mut back = [0; SIZE];
        // These answers repeat nothing of what was asked.
        self.wire.talk(&out, &mut back, &|_| true)?;
        Ok(back)
    }
    pub fn tells(&mut self) -> bool { self.inside(&[0xFE, 0]).is_ok_and(|r| r[0] != 0xFF && r[0] < 32 && r[1..4] == [0; 3] && r[4..12] != [0; 8]) }
    pub fn definition(&mut self) -> Option<Value> {
        use std::io::Write;
        use std::process::{Command, Stdio};
        if !self.tells() { return None }
        let r = self.inside(&[0xFE, 1]).ok()?;
        let size = u32::from_le_bytes(r[..4].try_into().ok()?) as usize;
        if !(32..=1 << 15).contains(&size) { return None }
        let mut packed = Vec::new();
        for n in 0..size.div_ceil(SIZE) as u32 { packed.extend(self.inside(&[&[0xFE, 2], &n.to_le_bytes()[..]].concat()).ok()?) }
        packed.truncate(size);
        let mut c = Command::new("xz").arg("-dc").stdin(Stdio::piped()).stdout(Stdio::piped()).stderr(Stdio::null()).spawn().ok()?;
        // Smaller than what a pipe holds, so it never waits for the other side.
        c.stdin.take()?.write_all(&packed).ok()?;
        serde_json::from_slice(&c.wait_with_output().ok()?.stdout).ok()
    }
    pub fn layers(&mut self) -> u8 { self.say(&[0x11]).map_or(0, |r| r[1]) }
    pub fn key(&mut self, layer: u8, row: u8, column: u8) -> io::Result<Value> {
        let r = self.say(&[0x04, layer, row, column])?;
        Ok(told(self.version, (r[4] as u16) << 8 | r[5] as u16))
    }
    pub fn set_key(&mut self, layer: u8, row: u8, column: u8, does: &Value) -> io::Result<()> {
        let k = code(self.version, does).ok_or(io::ErrorKind::InvalidInput)?;
        self.say(&[0x05, layer, row, column, (k >> 8) as u8, k as u8]).map(|_| ())
    }
}

impl Lamp for Via {
    fn look(&mut self) -> io::Result<Option<Value>> {
        let v = self.now()?;
        self.base = v["bright"].as_u64().unwrap_or(0) as u8;
        Ok((v["mode"] != 0 && self.base > 0).then_some(v))
    }
    fn start(&mut self) -> io::Result<()> { self.write(EFFECT, &[1]) }
    fn paint(&mut self, tones: &Tones, time: f32) -> io::Result<()> {
        if self.group != Some(1) {
            let [h, s] = tones.wheel(0.0, time);
            self.write(COLOR, &[h, s])?;
        }
        self.write(BRIGHT, &[(self.base as f32 * tones.flow(0.0, time)).round().max(1.0) as u8])
    }
    fn dark(&mut self) -> io::Result<()> { self.write(BRIGHT, &[0]) }
    fn give(&mut self, was: &Value) -> io::Result<()> {
        // Somebody chose another effect in the meantime: that is what stays.
        if self.now()?["mode"] != 1 { return Ok(()) }
        self.put(was)
    }
    fn every(&self) -> Duration { Duration::from_millis(66) }
}

/// The media keys of the firmware, and what each one is for the computer.
const MEDIA: [(u16, u16); 16] = [(0xA8, 226), (0xA9, 233), (0xAA, 234), (0xAB, 181), (0xAC, 182), (0xAD, 183), (0xAE, 205), (0xAF, 387), (0xB1, 394), (0xB2, 402), (0xB3, 404), (0xB4, 545), (0xB5, 547), (0xB6, 548), (0xB9, 551), (0xBD, 111)];

/// What a key does, in the words the settings use for every keyboard.
pub fn told(version: u16, k: u16) -> Value {
    let (hold, macros) = if version >= 12 { (0x5220, 0x7700) } else { (0x5100, 0x5F12) };
    match k {
        0 => json!(["off"]),
        1 => json!(["clear"]),
        0xBE => json!(["media", 112]),
        _ if MEDIA.iter().any(|m| m.0 == k) => json!(["media", MEDIA.iter().find(|m| m.0 == k).unwrap().1]),
        0x04..=0xA4 | 0xE0..=0xE7 => json!(["key", [k]]),
        0x0100..=0x1FFF => {
            let right = if k & 0x1000 != 0 { 4 } else { 0 };
            let mut all: Vec<u16> = (0..4).filter(|b| k >> (8 + b) & 1 == 1).map(|b| 224 + b + right).collect();
            if k & 0xFF != 0 { all.push(k & 0xFF) }
            json!(["key", all])
        }
        _ if k & 0xFFE0 == hold => json!(["fn", k & 0x1F]),
        _ if (macros..macros + 16).contains(&k) => json!(["macro", k - macros, 0]),
        _ => json!(["other", format!("0x{k:04X}")]),
    }
}
pub fn code(version: u16, does: &Value) -> Option<u16> {
    let (hold, macros) = if version >= 12 { (0x5220, 0x7700) } else { (0x5100, 0x5F12) };
    let n = does[1].as_u64().map(|n| n as u16);
    match does[0].as_str()? {
        "off" => Some(0),
        "clear" => Some(1),
        "media" if n == Some(112) => Some(0xBE),
        "media" => MEDIA.iter().find(|m| Some(m.1) == n).map(|m| m.0),
        "fn" => n.filter(|l| *l < 32).map(|l| hold | l),
        "macro" => n.filter(|m| *m < 16).map(|m| macros + m),
        "other" => u16::from_str_radix(does[1].as_str()?.strip_prefix("0x")?, 16).ok(),
        "key" => {
            let all: Vec<u16> = does[1].as_array()?.iter().filter_map(|v| Some(v.as_u64()? as u16)).collect();
            let (held, plain): (Vec<u16>, Vec<u16>) = all.iter().partition(|k| (224..232).contains(*k));
            match (held.as_slice(), plain.as_slice()) {
                ([], [k]) | ([k], []) if *k < 0x100 => Some(*k),
                // The firmware holds the ones of one side only, and one key with them.
                (held, [k]) if *k < 0x100 && (held.iter().all(|h| *h < 228) || held.iter().all(|h| *h >= 228)) => Some(held.iter().fold(*k, |v, h| v | 1 << (8 + (h - 224) % 4) | if *h >= 228 { 0x1000 } else { 0 })),
                _ => None,
            }
        }
        _ => None,
    }
}

/// The drawing of a keyboard, from the definition its maker publishes: where each key is and which one it is.
pub fn drawing(def: &Value) -> Vec<Value> {
    let mut out = Vec::new();
    let (mut y, mut left, mut top, mut lean) = (0.0, 0.0, 0.0, 0.0);
    for row in def["layouts"]["keymap"].as_array().into_iter().flatten() {
        let mut x = left;
        let (mut w, mut h) = (1.0, 1.0);
        let mut half: Option<[f64; 4]> = None;
        for part in row.as_array().into_iter().flatten() {
            if let Some(names) = part.as_str() {
                let names: Vec<&str> = names.split('\n').collect();
                let at: Vec<u64> = names[0].split(',').filter_map(|n| n.trim().parse().ok()).collect();
                // Where the maker offers more than one arrangement, the first one is drawn.
                let first = names.get(3).is_none_or(|o| o.split(',').nth(1).is_none_or(|c| c.trim() == "0"));
                // A knob: with its number, it stands where its own key is; with none, it is one of the two ways it turns.
                let turns = names.get(9).is_some_and(|n| n.starts_with('e'));
                let only = names.get(9).is_some_and(|n| *n == "e");
                if (at.len() == 2 || turns) && first && !(only && at.get(1) == Some(&1)) {
                    let mut k = json!({ "x": x, "y": y, "w": w, "h": h });
                    if at.len() == 2 && !only { (k["row"], k["column"]) = (json!(at[0]), json!(at[1])) }
                    if turns { k["knob"] = json!(true) }
                    if let Some(m) = half { k["more"] = json!(m) }
                    if lean != 0.0 { k["lean"] = json!([lean, left, top]) }
                    out.push(k);
                }
                x += w;
                (w, h, half) = (1.0, 1.0, None);
            } else {
                let n = |k: &str| part[k].as_f64();
                if let Some(v) = n("r") { lean = v }
                if let Some(v) = n("rx") { left = v; x = v; y = top }
                if let Some(v) = n("ry") { top = v; y = v; x = left }
                x += n("x").unwrap_or(0.0);
                y += n("y").unwrap_or(0.0);
                w = n("w").unwrap_or(w);
                h = n("h").unwrap_or(h);
                if n("w2").is_some() || n("h2").is_some() { half = Some([n("x2").unwrap_or(0.0), n("y2").unwrap_or(0.0), n("w2").unwrap_or(w), n("h2").unwrap_or(h)]) }
            }
        }
        y += 1.0;
    }
    out
}
