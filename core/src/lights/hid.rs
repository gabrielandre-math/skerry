// The HID devices of this computer: what each one is, read from its own description, and how to talk to it.
use crate::util::read;
use std::collections::HashMap;
use std::io;
use std::os::fd::AsRawFd;
use std::path::{Path, PathBuf};

#[derive(Clone, Copy, PartialEq, Eq, Hash, Debug)]
pub enum Way { Input, Output, Feature }

/// One value inside a report: where it sits and what it means.
#[derive(Clone, Debug)]
pub struct Field { pub parent: u32, pub usage: u32, pub way: Way, pub report: u8, pub at: usize, pub bits: usize }

#[derive(Clone, Default, Debug)]
pub struct Shape { pub tops: Vec<u32>, pub fields: Vec<Field>, ends: HashMap<(Way, u8), usize> }

impl Shape {
    /// Reads a report descriptor. Usages come with their page in the upper half.
    pub fn of(d: &[u8]) -> Shape {
        let mut s = Shape::default();
        let (mut page, mut size, mut count, mut report) = (0u32, 0usize, 0usize, 0u8);
        let (mut kept, mut open): (Vec<_>, Vec<u32>) = (Vec::new(), Vec::new());
        let (mut usages, mut least): (Vec<u32>, u32) = (Vec::new(), 0);
        let mut i = 0;
        while i < d.len() {
            let head = d[i];
            if head == 0xFE {
                i += 3 + *d.get(i + 1).unwrap_or(&0) as usize;
                continue;
            }
            let n = [0, 1, 2, 4][(head & 3) as usize];
            let Some(raw) = d.get(i + 1..i + 1 + n) else { break };
            let v = raw.iter().rev().fold(0u32, |a, b| a << 8 | *b as u32);
            let full = |v: u32| if n == 4 { v } else { page << 16 | v };
            i += 1 + n;
            match (head >> 2 & 3, head >> 4) {
                (1, 0) => page = v,
                (1, 7) => size = v as usize,
                (1, 8) => report = v as u8,
                (1, 9) => count = v as usize,
                (1, 10) => kept.push((page, size, count, report)),
                (1, 11) => if let Some(k) = kept.pop() { (page, size, count, report) = k },
                (2, 0) => usages.push(full(v)),
                (2, 1) => least = full(v),
                (2, 2) => usages.extend((least..=full(v)).take(256)),
                (0, tag) => {
                    let way = match tag { 8 => Some(Way::Input), 9 => Some(Way::Output), 11 => Some(Way::Feature), _ => None };
                    if let Some(way) = way {
                        let end = s.ends.entry((way, report)).or_default();
                        // Padding has no usage, and takes its room all the same.
                        if v & 1 == 0 && !usages.is_empty() {
                            for k in 0..count.min(1024) {
                                s.fields.push(Field { parent: *open.last().unwrap_or(&0), usage: usages[k.min(usages.len() - 1)], way, report, at: *end + k * size, bits: size });
                            }
                        }
                        *end += size * count;
                    } else if tag == 10 {
                        let u = usages.first().copied().unwrap_or(0);
                        if open.is_empty() { s.tops.push(u) }
                        open.push(u);
                    } else if tag == 12 {
                        open.pop();
                    }
                    usages.clear();
                }
                _ => {}
            }
        }
        s
    }

    pub fn has(&self, top: u32) -> bool { self.tops.contains(&top) }

    /// The nth value with this meaning in this group.
    pub fn find(&self, parent: u32, usage: u32, nth: usize) -> Option<&Field> {
        self.fields.iter().filter(|f| f.way == Way::Feature && f.parent == parent && f.usage == usage).nth(nth)
    }

    /// An empty report of the right size, with its number in front.
    pub fn blank(&self, way: Way, report: u8) -> Vec<u8> {
        let mut b = vec![0; self.ends.get(&(way, report)).map_or(0, |n| n.div_ceil(8)) + 1];
        b[0] = report;
        b
    }
}

/// Little end first, starting after the number of the report.
pub fn put(b: &mut [u8], f: &Field, v: u32) {
    for k in 0..f.bits.min(32) {
        let at = 8 + f.at + k;
        if let Some(byte) = b.get_mut(at / 8) {
            *byte = *byte & !(1 << (at % 8)) | ((v >> k & 1) as u8) << (at % 8);
        }
    }
}
pub fn get(b: &[u8], f: &Field) -> u32 {
    (0..f.bits.min(32)).fold(0, |v, k| v | (b.get((8 + f.at + k) / 8).map_or(0, |x| x >> ((f.at + k) % 8) & 1) as u32) << k)
}

pub const KEYBOARD: u32 = 0x0001_0006;
pub const LAMPS: u32 = 0x0059_0001;
pub const VIA: u32 = 0xFF60_0061;

#[derive(Clone)]
pub struct Node { pub dev: String, pub vid: u32, pub pid: u32, pub name: String, pub whole: String, pub part: u32, pub shape: Shape, pub open: bool }

/// Where the kernel tells what there is; the tests have one of their own, and with it nothing real is looked at.
pub fn sys() -> PathBuf { std::env::var_os("SKERRY_SYS").map_or_else(|| PathBuf::from("/sys"), PathBuf::from) }

/// The device that something belongs to, and whether it is a HID one. On USB one device has several parts.
pub fn whole_of(at: &Path) -> (String, bool) {
    let name = |p: &Path| p.file_name().map(|n| n.to_string_lossy().into_owned()).unwrap_or_default();
    let hid = |n: &str| { let b = n.as_bytes(); b.len() > 15 && b[4] == b':' && b[9] == b':' && b[14] == b'.' && n[..4].bytes().all(|c| c.is_ascii_hexdigit()) };
    for p in at.ancestors() {
        if !hid(&name(p)) { continue }
        let up = p.parent().unwrap_or(p);
        let usb = name(up).split_once(':').is_some_and(|(_, r)| r.contains('.'));
        return (if usb { up.parent().unwrap_or(up) } else { p }.to_string_lossy().into_owned(), true);
    }
    let up = at.ancestors().find(|p| name(p) == "leds").and_then(Path::parent).unwrap_or(at);
    (up.to_string_lossy().into_owned(), false)
}

pub fn nodes() -> Vec<Node> {
    let mut all: Vec<Node> = std::fs::read_dir(sys().join("class/hidraw")).into_iter().flatten().flatten().filter_map(|e| {
        let at = e.path().join("device").canonicalize().ok()?;
        let about = read(&at.join("uevent").to_string_lossy());
        let line = |k: &str| about.lines().find_map(|l| l.strip_prefix(k)).unwrap_or("").to_string();
        let id = line("HID_ID=");
        let mut id = id.split(':').skip(1).map(|p| u32::from_str_radix(p, 16).unwrap_or(0));
        // On USB one device has several of these, one for each interface.
        let up = at.parent()?;
        let face = up.file_name()?.to_string_lossy().into_owned();
        let usb = face.split_once(':').and_then(|(_, r)| r.split_once('.')).and_then(|(_, n)| n.parse().ok());
        let dev = format!("{}/{}", std::env::var("SKERRY_SYS").unwrap_or_else(|_| "/dev".into()), e.file_name().to_string_lossy());
        let c = std::ffi::CString::new(dev.clone()).ok()?;
        Some(Node {
            open: unsafe { libc::access(c.as_ptr(), libc::R_OK | libc::W_OK) } == 0,
            dev, vid: id.next()?, pid: id.next()?,
            name: line("HID_NAME=").split_whitespace().collect::<Vec<_>>().join(" "),
            whole: whole_of(&at).0,
            part: usb.unwrap_or(0),
            shape: Shape::of(&std::fs::read(at.join("report_descriptor")).ok()?),
        })
    }).collect();
    all.sort_by(|a, b| (&a.whole, a.part).cmp(&(&b.whole, b.part)));
    all
}

/// The receiver of a mouse also says it is a keyboard; one with the lights of the locks really is.
pub fn is_keyboard(parts: &[&Node]) -> bool {
    parts.first().is_some_and(|n| n.shape.tops.first() == Some(&KEYBOARD) && n.shape.fields.iter().any(|f| f.way == Way::Output && f.usage >> 16 == 8))
}

/// What kind of thing it is, by what it says it can be used for.
pub fn kind(parts: &[&Node]) -> &'static str {
    let any = |from: u32, to: u32| parts.iter().any(|n| n.shape.tops.iter().any(|t| (from..=to).contains(t)));
    if is_keyboard(parts) { "keyboard" } else if any(0x0001_0004, 0x0001_0005) { "pad" } else if any(0x000D_0001, 0x000D_0003) { "tablet" } else if any(0x0001_0002, 0x0001_0002) { "mouse" } else { "other" }
}

/// How a device is talked to; the tests put a pretend one in its place.
pub trait Wire {
    fn set(&mut self, report: &[u8]) -> io::Result<()>;
    fn get(&mut self, report: &mut [u8]) -> io::Result<()>;
    /// Sends one report and waits for the one that answers.
    fn talk(&mut self, out: &[u8], back: &mut [u8], mine: &dyn Fn(&[u8]) -> bool) -> io::Result<()>;
}

pub struct Raw(std::fs::File);

impl Raw {
    pub fn open(dev: &str) -> io::Result<Raw> {
        Ok(Raw(std::fs::OpenOptions::new().read(true).write(true).open(dev)?))
    }
    fn control(&self, number: u64, b: *mut u8, size: usize) -> io::Result<()> {
        let request = 3u64 << 30 | (size as u64) << 16 | (b'H' as u64) << 8 | number;
        if unsafe { libc::ioctl(self.0.as_raw_fd(), request as _, b) } < 0 { Err(io::Error::last_os_error()) } else { Ok(()) }
    }
    fn wait(&self, limit: i32) -> bool {
        let mut p = libc::pollfd { fd: self.0.as_raw_fd(), events: libc::POLLIN, revents: 0 };
        unsafe { libc::poll(&mut p, 1, limit) > 0 && p.revents & libc::POLLIN != 0 }
    }
}

impl Wire for Raw {
    fn set(&mut self, report: &[u8]) -> io::Result<()> {
        let mut b = report.to_vec();
        self.control(0x06, b.as_mut_ptr(), b.len())
    }
    fn get(&mut self, report: &mut [u8]) -> io::Result<()> { self.control(0x07, report.as_mut_ptr(), report.len()) }
    fn talk(&mut self, out: &[u8], back: &mut [u8], mine: &dyn Fn(&[u8]) -> bool) -> io::Result<()> {
        use std::io::{Read, Write};
        (&self.0).write_all(out)?;
        let end = std::time::Instant::now() + std::time::Duration::from_millis(400);
        loop {
            let left = end.saturating_duration_since(std::time::Instant::now()).as_millis() as i32;
            if left == 0 || !self.wait(left) { return Err(io::ErrorKind::TimedOut.into()) }
            if (&self.0).read(back)? == back.len() && mine(back) { return Ok(()) }
        }
    }
}
