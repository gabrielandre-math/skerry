// The devices of an OpenRGB that is already running and lets others in: whatever it lists, from the motherboard to the
// headset. It is never started from here, and how each one is reached is its business, not ours.
use super::lamps::around;
use super::{Lamp, Tones};
use serde_json::{Value, json};
use std::io::{self, Read, Write};
use std::net::{SocketAddr, TcpStream};
use std::time::Duration;

const VERSION: u32 = 3;
const PER_LAMP: u32 = 1;
const OWN_COLOR: u32 = 2;
/// What an effect says of itself: that its lamps can be lit one by one, that it has a colour of its own, that whatever is
/// chosen in it is kept for good.
const EACH: u32 = 1 << 5;
const COLORED: u32 = 1 << 6;
const KEPT: u32 = 1 << 9;

/// An effect as the server tells it, byte for byte, and where in it the kind of colour sits.
struct Effect { name: String, flags: u32, color: u32, colors: usize, raw: Vec<u8>, at: usize }
impl Effect {
    /// The same one, set to take its colours lamp by lamp, or to this colour.
    fn with(&self, color: Option<u32>) -> Vec<u8> {
        let mut b = self.raw.clone();
        b[self.at..self.at + 4].copy_from_slice(&(if color.is_some() { OWN_COLOR } else { PER_LAMP }).to_le_bytes());
        if let Some(c) = color { for k in 0..self.colors { b[self.at + 6 + 4 * k..self.at + 10 + 4 * k].copy_from_slice(&c.to_le_bytes()) } }
        b
    }
}

pub struct Entry { pub index: u32, pub name: String, pub kind: u32, pub place: String, active: i32, effects: Vec<Effect>, colors: Vec<u32>, ways: Vec<f32>, pub lamps: Vec<String> }

/// How this device can be reached: lamp by lamp, or through an effect of one colour that it keeps up by itself.
enum Reach { Lamps(usize), Color(usize) }

impl Entry {
    fn now(&self) -> Option<&Effect> { self.effects.get(usize::try_from(self.active).ok()?) }
    fn reach(&self) -> Option<Reach> {
        let pick = |names: &[&str], ok: &dyn Fn(&Effect) -> bool| names.iter().find_map(|w| self.effects.iter().position(|e| (w.is_empty() || e.name.eq_ignore_ascii_case(w)) && ok(e)));
        // One that keeps every picture would wear out in an afternoon.
        if let Some(n) = pick(&["Direct", "Custom", ""], &|e| e.flags & EACH != 0 && e.flags & KEPT == 0).filter(|_| !self.colors.is_empty()) { return Some(Reach::Lamps(n)) }
        pick(&["Static", "Direct", ""], &|e| e.flags & COLORED != 0 && e.colors > 0 && !e.name.eq_ignore_ascii_case("off")).map(Reach::Color)
    }
    /// Dark, or with every lamp out.
    fn off(&self) -> bool { self.now().is_none_or(|e| e.name.eq_ignore_ascii_case("off") || e.color == PER_LAMP && self.colors.iter().all(|c| c & 0xFFFFFF == 0)) }
    pub fn kind(&self) -> &'static str {
        ["board", "memory", "graphics", "cooler", "strip", "keyboard", "mouse", "mat", "headset", "stand", "pad", "light", "speaker", "", "storage", "case", "microphone", "other", "other", "keyboard", "monitor"].get(self.kind as usize).copied().unwrap_or("other")
    }
    pub fn can(&self) -> (&'static str, &'static str) {
        match self.reach() {
            Some(Reach::Lamps(_)) => ("frames", if self.colors.len() < 2 { "one" } else if self.kind() == "keyboard" && self.colors.len() > 40 { "key" } else { "zone" }),
            Some(Reach::Color(_)) => ("effect", "one"),
            None => ("nothing", ""),
        }
    }
    /// Taking it or giving it back is kept for good.
    pub fn wears(&self) -> bool { self.now().is_some_and(|e| e.flags & KEPT != 0) || matches!(self.reach(), Some(Reach::Color(n)) if self.effects[n].flags & KEPT != 0) }
}

pub struct Server { link: TcpStream, version: u32 }

struct Cut<'a>(&'a [u8]);
impl<'a> Cut<'a> {
    fn take(&mut self, n: usize) -> io::Result<&'a [u8]> {
        if self.0.len() < n { return Err(io::ErrorKind::UnexpectedEof.into()) }
        let (a, b) = self.0.split_at(n);
        self.0 = b;
        Ok(a)
    }
    fn long(&mut self) -> io::Result<u32> { Ok(u32::from_le_bytes(self.take(4)?.try_into().unwrap())) }
    fn short(&mut self) -> io::Result<usize> { Ok(u16::from_le_bytes(self.take(2)?.try_into().unwrap()) as usize) }
    fn text(&mut self) -> io::Result<String> {
        let n = self.short()?;
        Ok(String::from_utf8_lossy(self.take(n)?).trim_end_matches('\0').to_string())
    }
}

/// Where it would be. A rehearsal has its own or none.
pub fn door() -> io::Result<SocketAddr> {
    match std::env::var("SKERRY_OPENRGB") {
        Ok(a) => a.parse().map_err(|_| io::ErrorKind::InvalidInput.into()),
        Err(_) if std::env::var_os("SKERRY_SYS").is_some() => Err(io::ErrorKind::NotFound.into()),
        Err(_) => Ok(([127, 0, 0, 1], 6742).into()),
    }
}

impl Server {
    pub fn fd(&self) -> i32 { std::os::fd::AsRawFd::as_raw_fd(&self.link) }
    /// It said that its list is another; false when it is gone.
    pub fn changed(&mut self) -> bool { self.hear(100).is_ok() }
    pub fn at(address: SocketAddr) -> io::Result<Server> {
        let link = TcpStream::connect_timeout(&address, Duration::from_millis(150))?;
        link.set_read_timeout(Some(Duration::from_secs(2)))?;
        link.set_write_timeout(Some(Duration::from_secs(2)))?;
        let mut s = Server { link, version: 0 };
        s.send(0, 40, &VERSION.to_le_bytes())?;
        s.version = Cut(&s.hear(40)?).long()?.min(VERSION);
        s.send(0, 50, b"Skerry\0")?;
        Ok(s)
    }
    fn send(&mut self, device: u32, what: u32, body: &[u8]) -> io::Result<()> {
        let mut b = b"ORGB".to_vec();
        for n in [device, what, body.len() as u32] { b.extend(n.to_le_bytes()) }
        b.extend(body);
        self.link.write_all(&b)
    }
    /// The next answer of this kind. Notices that nobody asked for may come in between.
    fn hear(&mut self, what: u32) -> io::Result<Vec<u8>> {
        for _ in 0..16 {
            let mut head = [0; 16];
            self.link.read_exact(&mut head)?;
            let mut c = Cut(&head[4..]);
            let (_, kind, size) = (c.long()?, c.long()?, c.long()?);
            if &head[..4] != b"ORGB" || size > 16 << 20 { return Err(io::ErrorKind::InvalidData.into()) }
            let mut body = vec![0; size as usize];
            self.link.read_exact(&mut body)?;
            if kind == what { return Ok(body) }
        }
        Err(io::ErrorKind::InvalidData.into())
    }
    pub fn all(&mut self) -> io::Result<Vec<Entry>> {
        self.send(0, 0, &[])?;
        let count = Cut(&self.hear(0)?).long()?;
        (0..count.min(64)).map(|n| self.one(n)).collect()
    }
    fn one(&mut self, index: u32) -> io::Result<Entry> {
        self.send(index, 1, &self.version.to_le_bytes())?;
        let body = self.hear(1)?;
        entry(index, self.version, &body)
    }
}

fn entry(index: u32, version: u32, body: &[u8]) -> io::Result<Entry> {
    let mut c = Cut(body);
    c.long()?;
    let kind = c.long()?;
    let name = c.text()?;
    if version >= 1 { c.text()?; }
    (c.text()?, c.text()?, c.text()?);
    let place = c.text()?;
    let (modes, active) = (c.short()?, c.long()? as i32);
    let mut effects = Vec::new();
    for _ in 0..modes {
        let from = c.0;
        let title = c.text()?;
        c.long()?;
        let flags = c.long()?;
        // The two ends of the speed, of the brightness and of the colours, and what is set.
        c.take(if version >= 3 { 8 + 8 + 8 + 4 + 4 + 4 } else { 8 + 8 + 4 + 4 })?;
        let at = from.len() - c.0.len();
        let color = c.long()?;
        let n = c.short()?;
        c.take(4 * n)?;
        effects.push(Effect { name: title, flags, color, colors: n, raw: from[..from.len() - c.0.len()].to_vec(), at });
    }
    let mut ways = Vec::new();
    for _ in 0..c.short()? {
        c.text()?;
        c.take(12)?;
        let count = c.long()? as usize;
        let first = ways.len();
        ways.extend((0..count.min(4096)).map(|k| around(k as f32 / count as f32 - 0.499, 0.0001)));
        if c.short()? > 0 {
            let (tall, wide) = (c.long()? as usize, c.long()? as usize);
            for (k, lamp) in c.take(4 * tall * wide)?.chunks(4).map(|b| u32::from_le_bytes(b.try_into().unwrap()) as usize).enumerate() {
                if lamp < count { ways[first + lamp] = around(((k % wide) as f32 + 0.5) / wide as f32 - 0.5, ((k / wide) as f32 + 0.5) / tall as f32 - 0.5) }
            }
        }
    }
    let mut lamps = Vec::new();
    for _ in 0..c.short()? { lamps.push(c.text()?); c.long()?; }
    let colors = (0..c.short()?).map(|_| c.long()).collect::<io::Result<Vec<u32>>>()?;
    ways.resize(colors.len(), 0.0);
    Ok(Entry { index, name, kind, place, active, effects, colors, ways, lamps })
}

/// Which keys there are, by the names of their lamps: only the ones that tell one keyboard from another.
pub fn keys(lamps: &[String]) -> std::collections::HashSet<i32> {
    let of = |w: &str| Some(match w { "F1" => 58, "Scroll Lock" => 71, "Pause/Break" => 72, "Up Arrow" => 82, "Number Pad 1" => 89, "Number Pad 7" => 95, "\\ (ISO)" => 100, "/ (ABNT)" | "_" => 135, "Henkan" => 138, _ => return None });
    lamps.iter().filter_map(|l| of(l.strip_prefix("Key: ")?)).collect()
}

pub struct Remote { server: Server, entry: Entry }
impl Remote {
    pub fn new(server: Server, entry: Entry) -> Remote { Remote { server, entry } }
    fn light(&mut self, colors: &[u32]) -> io::Result<()> {
        let mut b = (colors.len() as u32 * 4 + 6).to_le_bytes().to_vec();
        b.extend((colors.len() as u16).to_le_bytes());
        for c in colors { b.extend(c.to_le_bytes()) }
        self.server.send(self.entry.index, 1050, &b)
    }
}

impl Remote {
    fn choose(&mut self, which: i32, how: &[u8]) -> io::Result<()> {
        let mut b = (how.len() as u32 + 8).to_le_bytes().to_vec();
        b.extend(which.to_le_bytes());
        b.extend(how);
        self.server.send(self.entry.index, 1101, &b)
    }
}
fn packed([r, g, b]: [u8; 3]) -> u32 { r as u32 | (g as u32) << 8 | (b as u32) << 16 }

impl Lamp for Remote {
    fn look(&mut self) -> io::Result<Option<Value>> {
        let e = &self.entry;
        Ok(e.now().filter(|_| !e.off()).map(|m| json!({ "mode": e.active, "how": m.raw, "each": m.color == PER_LAMP, "colors": e.colors })))
    }
    fn start(&mut self) -> io::Result<()> {
        match self.entry.reach() {
            Some(Reach::Lamps(n)) => { let how = self.entry.effects[n].with(None); self.choose(n as i32, &how) }
            Some(_) => Ok(()),
            None => Err(io::ErrorKind::Unsupported.into()),
        }
    }
    fn paint(&mut self, tones: &Tones, time: f32) -> io::Result<()> {
        if let Some(Reach::Color(n)) = self.entry.reach() {
            // Once, and the device goes on by itself.
            let how = self.entry.effects[n].with(Some(packed(tones.pure(0))));
            return self.choose(n as i32, &how);
        }
        let c: Vec<u32> = self.entry.ways.iter().map(|w| packed(tones.led(*w, time))).collect();
        self.light(&c)
    }
    fn dark(&mut self) -> io::Result<()> {
        if let Some(Reach::Color(n)) = self.entry.reach() {
            let off = self.entry.effects.iter().position(|e| e.name.eq_ignore_ascii_case("off"));
            let (n, how) = off.map_or_else(|| (n, self.entry.effects[n].with(Some(0))), |o| (o, self.entry.effects[o].raw.clone()));
            return self.choose(n as i32, &how);
        }
        self.light(&vec![0; self.entry.colors.len()])
    }
    fn give(&mut self, was: &Value) -> io::Result<()> {
        let how: Vec<u8> = was["how"].as_array().into_iter().flatten().filter_map(|v| Some(v.as_u64()? as u8)).collect();
        self.choose(was["mode"].as_i64().unwrap_or(0) as i32, &how)?;
        if was["each"] == true {
            let c: Vec<u32> = was["colors"].as_array().into_iter().flatten().filter_map(|v| Some(v.as_u64()? as u32)).collect();
            self.light(&c)?;
        }
        // It answers nothing to these: a question at the end makes sure that all of it was heard.
        self.server.one(self.entry.index).map(|_| ())
    }
    /// What sits on the slow wires inside the computer shares them with its sensors.
    fn every(&self) -> Duration {
        match self.entry.reach() { Some(Reach::Color(_)) => Duration::MAX, _ => Duration::from_millis(if self.entry.kind < 4 { 100 } else { 50 }) }
    }
}

#[cfg(test)]
pub mod pretend {
    /// One device of four lamps in two rows, as version 3 tells it, with its effects and what each says of itself.
    pub fn body(kind: u32, effects: &[(&str, u32, u32)], mode: i32, colors: &[u32]) -> Vec<u8> {
        fn text(b: &mut Vec<u8>, s: &str) { b.extend((s.len() as u16 + 1).to_le_bytes()); b.extend(s.as_bytes()); b.push(0) }
        let long = |b: &mut Vec<u8>, v: u32| b.extend(v.to_le_bytes());
        let mut b = Vec::new();
        long(&mut b, kind);
        for s in ["Test Board", "Maker", "", "", "", "HID: /dev/hidraw99"] { text(&mut b, s) }
        b.extend((effects.len() as u16).to_le_bytes());
        long(&mut b, mode as u32);
        for (name, flags, how) in effects {
            text(&mut b, name);
            for v in [0, *flags, 1, 9, 0, 100, 0, 0, 5, 80, 2, *how] { long(&mut b, v) }
            b.extend(1u16.to_le_bytes());
            long(&mut b, 0x112233);
        }
        b.extend(1u16.to_le_bytes());
        text(&mut b, "Keys");
        for v in [2, 4, 4, 4] { long(&mut b, v) }
        b.extend((8u16 + 16).to_le_bytes());
        for v in [2, 2, 0, 1, 2, 3] { long(&mut b, v) }
        b.extend(4u16.to_le_bytes());
        for k in ["Q", "W", "A", "S"] { text(&mut b, k); long(&mut b, 0) }
        b.extend((colors.len() as u16).to_le_bytes());
        for c in colors { long(&mut b, *c) }
        let mut all = (b.len() as u32 + 4).to_le_bytes().to_vec();
        all.extend(b);
        all
    }
}
