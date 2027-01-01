// Lights on the network of the house that say what they are (WLED). They are only looked for while somebody is choosing, and
// each one is only used if the person turns it on. What is sent to them lasts two seconds: when it stops coming, they go back
// by themselves to what they were doing, and nothing is kept in them.
use super::lamps::around;
use super::{Lamp, Tones, state};
use crate::util::{read, save};
use serde_json::{Value, json};
use std::io::{self, Read, Write};
use std::net::{IpAddr, Ipv4Addr, SocketAddr, TcpStream, UdpSocket};
use std::os::fd::{AsRawFd, FromRawFd};
use std::time::Duration;

const GROUP: Ipv4Addr = Ipv4Addr::new(224, 0, 0, 251);
const SERVICE: &[u8] = b"\x05_wled\x04_tcp\x05local\0";
const LASTS: u8 = 2;

/// Not a .json, as those are what is still to be given back.
fn known_file() -> std::path::PathBuf { state().join("net") }
/// The ones that answered some day.
pub fn known() -> Vec<Value> { serde_json::from_str::<Value>(&read(&known_file().to_string_lossy())).ok().and_then(|v| v.as_array().cloned()).unwrap_or_default() }

fn ask(at: SocketAddr, path: &str) -> io::Result<Value> {
    let mut s = TcpStream::connect_timeout(&at, Duration::from_millis(600))?;
    s.set_read_timeout(Some(Duration::from_millis(1200)))?;
    s.set_write_timeout(Some(Duration::from_millis(600)))?;
    write!(s, "GET {path} HTTP/1.0\r\nHost: {}\r\nConnection: close\r\n\r\n", at.ip())?;
    let mut b = Vec::new();
    // Some leave the door open after saying everything.
    let _ = s.take(256 << 10).read_to_end(&mut b);
    let text = String::from_utf8_lossy(&b);
    let bad = || io::Error::from(io::ErrorKind::InvalidData);
    let body = text.split_once("\r\n\r\n").filter(|(h, _)| h.contains(" 200 ")).ok_or_else(bad)?.1;
    serde_json::from_str(body.get(body.find('{').ok_or_else(bad)?..=body.rfind('}').ok_or_else(bad)?).ok_or_else(bad)?).map_err(|_| bad())
}

/// What it is, asked of itself; nothing that is not one of these goes any further.
pub fn meet(at: SocketAddr) -> Option<Value> {
    let i = ask(at, "/json/info").ok()?;
    let count = i["leds"]["count"].as_u64().filter(|n| (1..=4096).contains(n))?;
    let mac: String = i["mac"].as_str()?.chars().filter(char::is_ascii_hexdigit).take(12).collect();
    if i["brand"] != "WLED" || mac.len() != 12 { return None }
    let name: String = i["name"].as_str().unwrap_or("WLED").chars().filter(|c| !c.is_control()).take(40).collect();
    Some(json!({ "id": format!("wled-{}", mac.to_ascii_lowercase()), "name": name, "at": at.to_string(), "count": count, "port": i["udpport"].as_u64().filter(|p| (1..65536).contains(p)).unwrap_or(21324), "there": true }))
}

/// Joined to the others who already listen to what the devices of the house say about themselves.
pub fn ear() -> io::Result<UdpSocket> {
    unsafe {
        let fd = libc::socket(libc::AF_INET, libc::SOCK_DGRAM | libc::SOCK_CLOEXEC | libc::SOCK_NONBLOCK, 0);
        if fd < 0 { return Err(io::Error::last_os_error()) }
        let s = UdpSocket::from_raw_fd(fd);
        let yes: libc::c_int = 1;
        for o in [libc::SO_REUSEADDR, libc::SO_REUSEPORT] { libc::setsockopt(s.as_raw_fd(), libc::SOL_SOCKET, o, (&raw const yes).cast(), 4); }
        let mut a: libc::sockaddr_in = std::mem::zeroed();
        (a.sin_family, a.sin_port) = (libc::AF_INET as _, 5353u16.to_be());
        if libc::bind(fd, (&raw const a).cast(), std::mem::size_of_val(&a) as _) < 0 { return Err(io::Error::last_os_error()) }
        s.join_multicast_v4(&GROUP, &Ipv4Addr::UNSPECIFIED)?;
        Ok(s)
    }
}
pub fn call(ear: &UdpSocket) -> io::Result<()> {
    let mut q = vec![0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0];
    q.extend(SERVICE);
    q.extend([0, 12, 0, 1]);
    ear.send_to(&q, (GROUP, 5353)).map(|_| ())
}
fn tells(b: &[u8]) -> bool { b.len() > 12 && b[2] & 0x80 != 0 && b.windows(11).any(|w| w == &SERVICE[..11]) }
/// Who spoke of being one. Only from inside the house.
pub fn heard(ear: &UdpSocket) -> Vec<IpAddr> {
    let (mut all, mut b) = (Vec::new(), [0u8; 9000]);
    while let Ok((n, from)) = ear.recv_from(&mut b) {
        let near = matches!(from.ip(), IpAddr::V4(a) if a.is_private() || a.is_link_local());
        if near && tells(&b[..n]) && !all.contains(&from.ip()) { all.push(from.ip()) }
    }
    all
}
/// Writes down the ones that answer, old and new. True when the list changed.
pub fn learn(new: &[SocketAddr], again: bool) -> bool {
    let before = known();
    let mut all = before.clone();
    let mut doors: Vec<SocketAddr> = new.to_vec();
    if again {
        for d in &mut all { d["there"] = json!(false) }
        doors.extend(before.iter().filter_map(|d| d["at"].as_str()?.parse::<SocketAddr>().ok()));
    }
    doors.sort();
    doors.dedup();
    // All at once: one that is off would hold up the others.
    let met: Vec<Value> = std::thread::scope(|s| doors.iter().take(32).map(|d| s.spawn(|| meet(*d))).collect::<Vec<_>>().into_iter().filter_map(|t| t.join().ok()?).collect());
    for m in met {
        match all.iter_mut().find(|d| d["id"] == m["id"]) { Some(d) => *d = m, None => all.push(m) }
    }
    if all == before { return false }
    let _ = std::fs::create_dir_all(state());
    save(&known_file(), Value::from(all).to_string().as_bytes(), ".new").is_ok()
}

pub struct Strip { door: SocketAddr, to: SocketAddr, out: UdpSocket, count: usize }
impl Strip {
    pub fn new(about: &Value) -> io::Result<Strip> {
        let door: SocketAddr = about["at"].as_str().and_then(|a| a.parse().ok()).ok_or(io::ErrorKind::NotFound)?;
        let out = UdpSocket::bind("0.0.0.0:0")?;
        Ok(Strip { door, to: SocketAddr::new(door.ip(), about["port"].as_u64().unwrap_or(21324) as u16), out, count: about["count"].as_u64().unwrap_or(1) as usize })
    }
}
impl Lamp for Strip {
    /// One that is off stays off, and one that somebody else is already painting is theirs.
    fn look(&mut self) -> io::Result<Option<Value>> {
        let on = { let s = ask(self.door, "/json/state")?; s["on"] == true && s["bri"].as_u64().unwrap_or(0) > 0 };
        Ok((on && ask(self.door, "/json/info")?["live"] != true).then(|| json!({})))
    }
    fn start(&mut self) -> io::Result<()> { Ok(()) }
    fn paint(&mut self, tones: &Tones, time: f32) -> io::Result<()> {
        let all: Vec<u8> = (0..self.count).flat_map(|k| tones.led(around(k as f32 / self.count as f32 - 0.499, 0.0001), time)).collect();
        for (n, some) in all.chunks(480 * 3).enumerate() {
            let first = (n * 480) as u16;
            let mut b = vec![4, LASTS, (first >> 8) as u8, first as u8];
            b.extend(some);
            self.out.send_to(&b, self.to)?;
        }
        Ok(())
    }
    fn dark(&mut self) -> io::Result<()> { Ok(()) }
    fn give(&mut self, _: &Value) -> io::Result<()> { Ok(()) }
    fn every(&self) -> Duration { Duration::from_millis(50) }
    fn holds(&self) -> bool { false }
}

#[cfg(test)]
mod tests {
    #[test]
    fn only_an_answer_about_one_of_these_counts() {
        let mut b = vec![0, 0, 0x84, 0, 0, 0, 0, 1, 0, 0, 0, 0];
        b.extend(super::SERVICE);
        b.extend(b"\0\x0c\0\x01\0\0\x11\x94\0\x08\x05shelf\xc0\x0c");
        assert!(super::tells(&b));
        // The question itself, heard back, and somebody else's answer.
        b[2] = 0;
        assert!(!super::tells(&b));
        assert!(!super::tells(b"\0\0\x84\0\0\0\0\x01\0\0\0\0\x04_ipp\x04_tcp\x05local\0"));
    }
}
