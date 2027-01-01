// Tells what there is, and again each time it changes: a device that is plugged in or taken out, the switch of the lights, an
// OpenRGB that starts or finds something. It sleeps in between.
use super::{Watch, openrgb, net, told};
use crate::util::emit;
use std::os::fd::AsRawFd;
use std::time::{Duration, Instant};

/// Whether a notice of udev is about something that may have a light. It comes after the permissions are set.
pub fn matters(notice: &[u8]) -> bool {
    notice.split(|b| *b == 0).any(|w| matches!(w, b"SUBSYSTEM=hidraw" | b"SUBSYSTEM=leds" | b"SUBSYSTEM=i2c-dev"))
}

struct Plug(i32);
impl Plug {
    fn new() -> Option<Plug> {
        unsafe {
            let fd = libc::socket(libc::AF_NETLINK, libc::SOCK_RAW | libc::SOCK_CLOEXEC | libc::SOCK_NONBLOCK, libc::NETLINK_KOBJECT_UEVENT);
            let mut a: libc::sockaddr_nl = std::mem::zeroed();
            // The second group is the one of udev, when it is done with the device.
            (a.nl_family, a.nl_groups) = (libc::AF_NETLINK as _, 2);
            (fd >= 0 && libc::bind(fd, (&raw const a).cast(), std::mem::size_of_val(&a) as _) == 0).then_some(Plug(fd))
        }
    }
    fn heard(&self) -> bool {
        let (mut b, mut any) = ([0u8; 16384], false);
        loop {
            let n = unsafe { libc::recv(self.0, b.as_mut_ptr().cast(), b.len(), 0) };
            if n <= 0 { return any }
            any |= matters(&b[..n as usize]);
        }
    }
}

pub fn run(network: bool) -> i32 {
    unsafe { libc::prctl(libc::PR_SET_PDEATHSIG, libc::SIGTERM); }
    let (plug, watch) = (Plug::new(), Watch::new());
    let ear = network.then(net::ear).and_then(|e| e.map_err(|e| eprintln!("lights: net: {e}")).ok());
    let mut server = None;
    let mut last = told();
    if !emit(&last) { return 0 }
    // The ones that answered before are asked again, and the others are called for.
    let mut asked = ear.as_ref().is_some_and(|e| net::call(e).is_ok()).then(|| Instant::now() + Duration::from_millis(1500));
    if network { net::learn(&[], true); }
    let mut look = network;
    loop {
        if server.is_none() { server = openrgb::door().and_then(openrgb::Server::at).ok(); look |= server.is_some() && last["server"] != true }
        if look {
            look = false;
            let now = told();
            if now != last { if !emit(&now) { return 0 } last = now }
        }
        let mut p = [plug.as_ref().map(|p| p.0), Some(watch.0), server.as_ref().map(|s| s.fd()), ear.as_ref().map(|e| e.as_raw_fd()), Some(1)].map(|fd| libc::pollfd { fd: fd.unwrap_or(-1), events: libc::POLLIN, revents: 0 });
        // Of the one who listens, only that it is gone.
        p[4].events = 0;
        let limit = [asked.map(|a| a.saturating_duration_since(Instant::now())), server.is_none().then_some(Duration::from_secs(15))].into_iter().flatten().min();
        if unsafe { libc::poll(p.as_mut_ptr(), p.len() as _, limit.map_or(-1, |l| l.as_millis() as i32 + 1)) } < 0 { return 0 }
        if p[4].revents != 0 { return 0 }
        if p[0].revents != 0 && plug.as_ref().is_some_and(Plug::heard) {
            // One device says it several times, once for each of its parts.
            std::thread::sleep(Duration::from_millis(350));
            plug.as_ref().map(Plug::heard);
            look = true;
        }
        if p[1].revents != 0 { watch.clear(); look = true }
        if p[2].revents != 0 { if !server.as_mut().is_some_and(openrgb::Server::changed) { server = None } look = true }
        if let Some(e) = &ear {
            let found: Vec<_> = if p[3].revents != 0 { net::heard(e).into_iter().map(|ip| (ip, 80).into()).collect() } else { Vec::new() };
            if !found.is_empty() { look |= net::learn(&found, false) }
            if asked.is_some_and(|a| a <= Instant::now()) { asked = None; look = true }
        }
    }
}
