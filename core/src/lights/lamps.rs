// Devices that follow the lighting page of the HID standard: they say how many lamps they have and where each one is, let
// the computer light them one by one, and go back to their own effect the moment they are told to look after themselves.
use super::hid::{Field, Shape, Way, Wire, get, put};
use super::{Lamp, Tones};
use serde_json::{Value, json};
use std::io;
use std::time::Duration;

const PAGE: u32 = 0x59 << 16;
const ABOUT: u32 = PAGE | 0x02;
const ASK: u32 = PAGE | 0x20;
const ANSWER: u32 = PAGE | 0x22;
const MANY: u32 = PAGE | 0x50;
const CONTROL: u32 = PAGE | 0x70;

struct One { id: u32, way: f32, levels: [u32; 4], key: i32, at: (f32, f32) }
pub struct Lamps { wire: Box<dyn Wire>, shape: Shape, all: Vec<One>, pub kind: u32, pace: Duration }

fn missing() -> io::Error { io::ErrorKind::Unsupported.into() }

/// How many lamps it has and what it says it is, without asking about each one.
pub fn about(wire: Box<dyn Wire>, shape: &Shape) -> io::Result<(u32, &'static str)> {
    let mut l = Lamps { wire, shape: shape.clone(), all: Vec::new(), kind: 0, pace: Duration::ZERO };
    let b = l.read(ABOUT)?;
    let n = |u: u32| l.shape.find(ABOUT, PAGE | u, 0).map_or(0, |f| get(&b, f));
    if n(0x03) == 0 { return Err(missing()) }
    Ok((n(0x03), ["", "keyboard", "mouse", "pad", "", "light", "light", "case"].get(n(0x07) as usize).copied().unwrap_or("")))
}

impl Lamps {
    pub fn new(wire: Box<dyn Wire>, shape: &Shape) -> io::Result<Lamps> {
        let mut l = Lamps { wire, shape: shape.clone(), all: Vec::new(), kind: 0, pace: Duration::from_millis(50) };
        let about = l.read(ABOUT)?;
        let n = |u: u32| l.shape.find(ABOUT, PAGE | u, 0).map_or(0, |f| get(&about, f));
        let (count, wide, tall, kind, least) = (n(0x03), n(0x04), n(0x05), n(0x07), n(0x08));
        l.kind = kind;
        l.pace = l.pace.max(Duration::from_micros(least.min(1_000_000) as u64));
        for id in 0..count.min(1024) {
            l.write(ASK, &[(0x21, 0, id)])?;
            let r = l.read(ANSWER)?;
            let n = |u: u32| l.shape.find(ANSWER, PAGE | u, 0).map_or(0, |f| get(&r, f));
            let way = around(n(0x23) as f32 / wide.max(1) as f32 - 0.5, n(0x24) as f32 / tall.max(1) as f32 - 0.5);
            l.all.push(One { id: n(0x21), way, levels: [n(0x28), n(0x29), n(0x2A), n(0x2B)], key: (n(0x2D) & 0xFFFF) as i32, at: (n(0x23) as f32, n(0x24) as f32) });
        }
        if l.all.is_empty() { Err(missing()) } else { Ok(l) }
    }

    /// Which key each lamp is under, and where.
    pub fn spots(&self) -> Vec<(i32, f32, f32)> { self.all.iter().map(|o| (o.key, o.at.0, o.at.1)).collect() }

    fn number(&self, group: u32) -> io::Result<u8> {
        self.shape.fields.iter().find(|f| f.way == Way::Feature && f.parent == group).map(|f| f.report).ok_or_else(missing)
    }
    fn read(&mut self, group: u32) -> io::Result<Vec<u8>> {
        let mut b = self.shape.blank(Way::Feature, self.number(group)?);
        self.wire.get(&mut b)?;
        Ok(b)
    }
    /// Each value by its meaning and by its place among those that mean the same.
    fn write(&mut self, group: u32, values: &[(u32, usize, u32)]) -> io::Result<()> {
        let mut b = self.shape.blank(Way::Feature, self.number(group)?);
        for (usage, nth, v) in values {
            put(&mut b, self.shape.find(group, PAGE | usage, *nth).ok_or_else(missing)?, *v);
        }
        self.wire.set(&b)
    }
    fn light(&mut self, color: impl Fn(&One) -> [u8; 3]) -> io::Result<()> {
        let room = self.shape.fields.iter().filter(|f: &&Field| f.way == Way::Feature && f.parent == MANY && f.usage == PAGE | 0x21).count().max(1);
        let all: Vec<(u32, [u32; 4])> = self.all.iter().map(|o| {
            let c = color(o);
            let part = |k: usize| (c[k] as f32 / 255.0 * o.levels[k] as f32).round() as u32;
            (o.id, [part(0), part(1), part(2), if c == [0; 3] { 0 } else { o.levels[3].max(1) }])
        }).collect();
        let last = all.len().div_ceil(room) - 1;
        for (n, some) in all.chunks(room).enumerate() {
            // The last one says that the picture is whole, so that they all change together.
            let mut v = vec![(0x03, 0, some.len() as u32), (0x55, 0, (n == last) as u32)];
            for (k, (id, c)) in some.iter().enumerate() {
                v.push((0x21, k, *id));
                v.extend((0..4).map(|p| (0x51 + p as u32, k, c[p])));
            }
            self.write(MANY, &v)?;
        }
        Ok(())
    }
}

/// Where a point stands on the way around the middle, in turns.
pub fn around(x: f32, y: f32) -> f32 { y.atan2(x) / std::f32::consts::TAU }

impl Lamp for Lamps {
    fn look(&mut self) -> io::Result<Option<Value>> { Ok(Some(json!({}))) }
    fn start(&mut self) -> io::Result<()> { self.write(CONTROL, &[(0x71, 0, 0)]) }
    fn paint(&mut self, tones: &Tones, time: f32) -> io::Result<()> { self.light(|o| tones.led(o.way, time)) }
    fn dark(&mut self) -> io::Result<()> { self.light(|_| [0; 3]) }
    fn give(&mut self, _: &Value) -> io::Result<()> { self.write(CONTROL, &[(0x71, 0, 1)]) }
    fn every(&self) -> Duration { self.pace }
}
