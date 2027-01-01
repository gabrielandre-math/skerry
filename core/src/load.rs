// One JSON line per tick with the state of the machine, for the task manager and the load card.
use crate::nvml::{Card, Nvml};
use crate::util::{quote, read, slurp};
use std::collections::HashMap;
use std::io::Write;
use std::os::unix::fs::MetadataExt;
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

const TICK: f64 = 1.5;
/// Everything built on Chromium asks the portal for the same scope name; the binary tells them apart.
const SHARED: &str = "org.chromium.Chromium";
const BUILDS: [(&str, &str); 6] = [("msedge", "microsoft-edge"), ("chrome", "google-chrome"), ("chromium", "chromium"), ("brave", "brave-browser"), ("vivaldi-bin", "vivaldi-stable"), ("opera", "opera")];

type Pair = (u64, u64);

fn number(b: &[u8]) -> u64 {
    b.iter().take_while(|c| c.is_ascii_digit()).fold(0, |n, c| n.wrapping_mul(10).wrapping_add((c - b'0') as u64))
}

fn fields(b: &[u8]) -> impl Iterator<Item = &[u8]> {
    b.split(|c| c.is_ascii_whitespace()).filter(|f| !f.is_empty())
}

fn hex(b: &[u8]) -> bool {
    b.iter().all(|c| matches!(c, b'0'..=b'9' | b'a'..=b'f'))
}

/// The name inside app-<launcher>-<name>-<random>@<instance>.scope.
pub fn unit_name(part: &str) -> Option<String> {
    let stem = part.strip_suffix(".scope").or_else(|| part.strip_suffix(".service"))?.strip_prefix("app-")?;
    let dot = stem.rfind('.').map_or(0, |i| i + 1);
    let first = stem.chars().next()?.len_utf8();
    let end = stem.char_indices().find(|(i, c)| *c == '@' && *i >= first && *i >= dot).map_or(stem.len(), |(i, _)| i);
    let mut name = unescape(&stem[..end]);
    for p in ["Hyprland-", "gnome-", "uwsm-", "graphical-"] {
        if let Some(n) = name.strip_prefix(p) {
            name = n.to_string();
            break;
        }
    }
    if let Some(i) = name.rfind('-') {
        let tail = &name.as_bytes()[i + 1..];
        if tail.len() >= 6 && hex(tail) || !tail.is_empty() && tail.iter().all(u8::is_ascii_digit) {
            name.truncate(i);
        }
    }
    Some(name)
}

/// systemd writes odd characters of a unit name as \x2d.
pub fn unescape(s: &str) -> String {
    let b = s.as_bytes();
    let (mut out, mut i) = (String::new(), 0);
    while i < b.len() {
        if b[i] == b'\\' && b.len() >= i + 4 && b[i + 1] == b'x' && hex(&b[i + 2..i + 4]) {
            out.push(u8::from_str_radix(&s[i + 2..i + 4], 16).unwrap_or(b'?') as char);
            i += 4;
        } else {
            let c = s[i..].chars().next().unwrap_or('?');
            out.push(c);
            i += c.len_utf8();
        }
    }
    out
}

/// (kind, app) from the cgroup: programs opened from the desktop run in app-*.scope.
fn app_of(cgroup: &str) -> (&'static str, String) {
    let path = cgroup.trim().rsplit("::").next().unwrap_or("");
    if !format!("{path}/").contains("/user.slice/") {
        return ("system", String::new());
    }
    if path.contains("app-graphical.slice") || path.contains("app.slice") {
        for part in path.trim_end_matches('/').rsplit('/') {
            if let Some(name) = unit_name(part) {
                return ("app", name);
            }
        }
    }
    ("background", String::new())
}

/// The folder of an Electron program, from the path of its bundle in the command line.
fn electron(cmd: &str) -> Option<String> {
    let word = |c: char| c.is_alphanumeric() || matches!(c, '_' | '.' | '-');
    for (at, _) in cmd.match_indices('/') {
        let rest = &cmd[at..];
        for base in ["/usr/lib/", "/usr/share/", "/opt/"] {
            let Some(tail) = rest.strip_prefix(base) else { continue };
            let end = tail.find(|c| !word(c)).unwrap_or(tail.len());
            if end == 0 || !tail[end..].starts_with('/') {
                continue;
            }
            let inner = &tail[end + 1..];
            let run = &inner[..inner.find(|c| !(word(c) || c == '/')).unwrap_or(inner.len())];
            if run.contains("app.asar") || run.contains("resources") {
                return Some(tail[..end].to_string());
            }
        }
    }
    None
}

fn owner(pid: u32, app: String) -> String {
    if app != SHARED {
        return app;
    }
    let Ok(exe) = std::fs::read_link(format!("/proc/{pid}/exe")) else { return app };
    let exe = exe.to_string_lossy();
    let exe = exe.strip_suffix(" (deleted)").unwrap_or(&exe);
    let base = exe.rsplit('/').next().unwrap_or("");
    for (name, entry) in BUILDS {
        if base == name || exe.contains(&format!("/{name}/")) {
            return entry.to_string();
        }
    }
    if exe.contains("/electron") {
        return electron(&read(&format!("/proc/{pid}/cmdline"))).unwrap_or(app);
    }
    base.to_string()
}

fn cpu_times(buf: &mut Vec<u8>) -> Vec<Pair> {
    slurp("/proc/stat", buf);
    buf.split(|c| *c == b'\n').take_while(|l| l.starts_with(b"cpu")).map(|l| {
        let f: Vec<u64> = fields(l).skip(1).take(8).map(number).collect();
        (f.iter().sum(), f.get(3).unwrap_or(&0) + f.get(4).unwrap_or(&0))
    }).collect()
}

fn whole_disk(n: &str) -> bool {
    let digits = |s: &str| !s.is_empty() && s.bytes().all(|c| c.is_ascii_digit());
    if let Some(r) = n.strip_prefix("nvme") {
        return r.split_once('n').is_some_and(|(a, b)| digits(a) && digits(b));
    }
    if let Some(r) = n.strip_prefix("sd") {
        return !r.is_empty() && r.bytes().all(|c| c.is_ascii_lowercase());
    }
    n.strip_prefix("mmcblk").is_some_and(digits)
}

fn disks() -> Vec<(String, [u64; 3])> {
    read("/proc/diskstats").lines().filter_map(|l| {
        let f: Vec<&str> = l.split_whitespace().collect();
        let v = |i: usize| f.get(i).and_then(|x| x.parse::<u64>().ok()).unwrap_or(0);
        whole_disk(f.get(2)?).then(|| (f[2].to_string(), [v(5) * 512, v(9) * 512, v(12)]))
    }).collect()
}

fn nets() -> Vec<(String, Pair)> {
    read("/proc/net/dev").lines().skip(2).filter_map(|l| {
        let (name, rest) = l.split_once(':')?;
        let name = name.trim();
        if !name.starts_with("tailscale") && !std::path::Path::new(&format!("/sys/class/net/{name}/device")).exists() {
            return None;
        }
        let f: Vec<u64> = rest.split_whitespace().map(|x| x.parse().unwrap_or(0)).collect();
        Some((name.to_string(), (*f.first()?, *f.get(8)?)))
    }).collect()
}

fn hwmons() -> Vec<String> {
    let mut v: Vec<String> = std::fs::read_dir("/sys/class/hwmon").into_iter().flatten().flatten().map(|e| e.path().to_string_lossy().into_owned()).collect();
    v.sort();
    v
}

/// Sensor files once: the package and the one of each thread.
pub fn sensors(cores: usize) -> (Option<String>, Vec<Option<String>>) {
    for d in hwmons() {
        if !["coretemp", "k10temp", "zenpower"].contains(&read(&format!("{d}/name")).trim()) {
            continue;
        }
        let mut by = HashMap::new();
        for e in std::fs::read_dir(&d).into_iter().flatten().flatten() {
            let f = e.file_name().to_string_lossy().into_owned();
            let Some(n) = f.strip_prefix("temp").and_then(|f| f.strip_suffix("_label")) else { continue };
            if let Some(core) = read(&format!("{d}/{f}")).trim().strip_prefix("Core ") {
                by.insert(core.to_string(), format!("{d}/temp{n}_input"));
            }
        }
        let inside = (0..cores).map(|n| by.get(read(&format!("/sys/devices/system/cpu/cpu{n}/topology/core_id")).trim()).cloned()).collect();
        return (Some(format!("{d}/temp1_input")), inside);
    }
    (None, Vec::new())
}

fn degrees(path: Option<&str>) -> i64 {
    path.and_then(|p| read(p).trim().parse::<i64>().ok()).map_or(0, |v| (v as f64 / 1000.0).round_ties_even() as i64)
}

/// The sensors of this computer that have a plain meaning, and every fan that turns or has turned.
pub struct Cooling { pub temps: Vec<(&'static str, String)>, pub fans: Vec<(String, String, bool)> }

pub fn cooling_files() -> Cooling {
    let mut c = Cooling { temps: Vec::new(), fans: Vec::new() };
    for d in hwmons() {
        let kind = read(&format!("{d}/name"));
        let kind = kind.trim();
        if kind == "nvme" && !c.temps.iter().any(|(k, _)| *k == "ssd") {
            c.temps.push(("ssd", format!("{d}/temp1_input")));
        }
        // The chips that watch a board, and the makers' own drivers. The first sensor is the board itself.
        let board = ["it8", "nct", "w83", "f71", "asus", "thinkpad", "dell_smm", "hp", "applesmc", "cros_ec"].iter().any(|k| kind.starts_with(k));
        if !board {
            continue;
        }
        if !c.temps.iter().any(|(k, _)| *k == "board") && (1..=120).contains(&degrees(Some(&format!("{d}/temp1_input")))) {
            c.temps.push(("board", format!("{d}/temp1_input")));
        }
        for n in 1..=12 {
            let f = format!("{d}/fan{n}_input");
            if std::path::Path::new(&f).exists() {
                let label = read(&format!("{d}/fan{n}_label")).trim().to_string();
                c.fans.push((if label.is_empty() { n.to_string() } else { label }, f, false));
            }
        }
    }
    c
}

fn cooling(c: &mut Cooling, out: &mut Vec<u8>) {
    out.extend(b"{\"temps\":{");
    for (i, (k, f)) in c.temps.iter().enumerate() {
        let _ = write!(out, "{}\"{k}\":{}", if i > 0 { "," } else { "" }, degrees(Some(f)));
    }
    out.extend(b"},\"fans\":[");
    let mut first = true;
    for (name, f, seen) in &mut c.fans {
        let Ok(speed) = read(f).trim().parse::<i64>() else { continue };
        // A header with nothing on it reads zero for ever.
        *seen |= speed > 0;
        if *seen {
            out.extend(if first { &b"["[..] } else { &b",["[..] });
            first = false;
            quote(out, name);
            let _ = write!(out, ",{speed}]");
        }
    }
    out.extend(b"]}");
}

pub fn statvfs(at: &str) -> Option<(u64, u64)> {
    let c = std::ffi::CString::new(at).ok()?;
    let mut v: libc::statvfs = unsafe { std::mem::zeroed() };
    (unsafe { libc::statvfs(c.as_ptr(), &mut v) } == 0).then(|| (v.f_blocks * v.f_frsize, v.f_bavail * v.f_frsize))
}

/// Mounted disks, each device once, by its shortest mount point.
fn volumes(out: &mut Vec<u8>) {
    let mut by: Vec<(String, String)> = Vec::new();
    for l in read("/proc/mounts").lines() {
        let mut f = l.split_whitespace();
        let (Some(dev), Some(at)) = (f.next(), f.next()) else { continue };
        if !dev.starts_with("/dev/") || dev.starts_with("/dev/loop") {
            continue;
        }
        let at = at.replace("\\040", " ");
        match by.iter_mut().find(|(d, _)| d == dev) {
            Some((_, old)) => if at.chars().count() < old.chars().count() { *old = at },
            None => by.push((dev.to_string(), at)),
        }
    }
    let mut spots: Vec<String> = by.into_iter().map(|(_, a)| a).collect();
    spots.sort();
    let mut first = true;
    out.push(b'[');
    for at in spots {
        let Some((total, free)) = statvfs(&at) else { continue };
        if total as f64 >= 4e9 {
            out.extend(if first { &b"{\"at\":"[..] } else { &b",{\"at\":"[..] });
            first = false;
            quote(out, &at);
            let _ = write!(out, ",\"total\":{total},\"free\":{free}}}");
        }
    }
    out.push(b']');
}

fn frequency(buf: &mut Vec<u8>) -> f64 {
    slurp("/proc/cpuinfo", buf);
    let top = buf.split(|c| *c == b'\n').filter(|l| l.starts_with(b"cpu MHz")).filter_map(|l| {
        let i = l.iter().position(|c| *c == b':')?;
        std::str::from_utf8(&l[i + 1..]).ok()?.trim().parse::<f64>().ok()
    }).fold(0.0, f64::max);
    top / 1000.0
}

struct Seen { ticks: u64, moved: u64, key: u64, kind: &'static str, app: String, turn: u32 }

struct Processes { seen: HashMap<u32, Seen>, users: HashMap<u32, String>, turn: u32, me: u32, hz: f64, page: u64, cores: f64, buf: Vec<u8>, more: Vec<u8> }

impl Processes {
    fn user(&mut self, uid: u32) -> &str {
        self.users.entry(uid).or_insert_with(|| unsafe {
            let mut e: libc::passwd = std::mem::zeroed();
            let mut found = std::ptr::null_mut();
            let mut b = vec![0 as libc::c_char; 4096];
            if libc::getpwuid_r(uid, &mut e, b.as_mut_ptr(), b.len(), &mut found) == 0 && !found.is_null() {
                std::ffi::CStr::from_ptr(e.pw_name).to_string_lossy().into_owned()
            } else {
                uid.to_string()
            }
        })
    }

    /// Adds the rows to `out` and gives the number of threads. The first pass only takes notes.
    fn pass(&mut self, span: f64, out: Option<&mut Vec<u8>>) -> u64 {
        self.turn = self.turn.wrapping_add(1);
        let mut sink = Vec::new();
        let show = out.is_some();
        let out = out.unwrap_or(&mut sink);
        let (mut threads, mut first) = (0, true);
        let mut path = String::new();
        let pids: Vec<u32> = std::fs::read_dir("/proc").into_iter().flatten().flatten().filter_map(|e| e.file_name().to_str()?.parse().ok()).collect();
        for pid in pids {
            use std::fmt::Write as _;
            let mut at = |f: &str| -> String { path.clear(); let _ = write!(path, "/proc/{pid}/{f}"); path.clone() };
            if !slurp(&at("stat"), &mut self.buf) || self.buf.is_empty() {
                continue;
            }
            let (Some(open), Some(close)) = (self.buf.iter().position(|c| *c == b'('), self.buf.iter().rposition(|c| *c == b')')) else { continue };
            let f: Vec<&[u8]> = fields(&self.buf[close + 1..]).take(20).collect();
            if f.len() < 20 {
                continue;
            }
            threads += number(f[17]);
            if f[1] == b"2" || pid == 2 {
                continue;
            }
            let (state, ppid, ticks, key) = (f[0][0], number(f[1]), number(f[11]) + number(f[12]), number(f[19]));
            let name = String::from_utf8_lossy(&self.buf[open + 1..close]).into_owned();
            slurp(&at("statm"), &mut self.more);
            let m: Vec<u64> = fields(&self.more).take(3).map(number).collect();
            let mem = if m.len() > 2 { m[1].saturating_sub(m[2]) * self.page } else { 0 };
            slurp(&at("io"), &mut self.more);
            let moved = self.more.split(|c| *c == b'\n').filter_map(|l| l.strip_prefix(b"read_bytes: ").or_else(|| l.strip_prefix(b"write_bytes: "))).map(number).sum::<u64>();
            let Ok(uid) = std::fs::metadata(format!("/proc/{pid}")).map(|m| m.uid()) else { continue };
            let old = self.seen.get(&pid).filter(|o| o.key == key);
            let (mut cpu, mut disk) = (0.0, 0.0);
            if let Some(o) = old && span > 0.0 {
                cpu = ticks.saturating_sub(o.ticks) as f64 / self.hz / span / self.cores * 100.0;
                disk = moved.saturating_sub(o.moved) as f64 / span;
            }
            if old.is_none() {
                let (kind, app) = app_of(&read(&at("cgroup")));
                let app = owner(pid, app);
                self.seen.insert(pid, Seen { ticks, moved, key, kind, app, turn: 0 });
            }
            if show {
                slurp(&at("cmdline"), &mut self.more);
                self.more.iter_mut().filter(|c| **c == 0).for_each(|c| *c = b' ');
                let cmd = String::from_utf8_lossy(&self.more);
                let cmd = cmd.trim();
                let cmd = cmd.char_indices().nth(300).map_or(cmd, |(i, _)| &cmd[..i]);
                let _ = std::io::Write::write_fmt(out, format_args!("{}{{\"pid\":{pid},\"ppid\":{ppid},\"name\":", if first { "" } else { "," }));
                first = false;
                quote(out, &name);
                out.extend(b",\"cmd\":");
                quote(out, cmd);
                out.extend(b",\"user\":");
                let mine = uid == self.me;
                quote(out, self.user(uid));
                let s = &self.seen[&pid];
                let _ = std::io::Write::write_fmt(out, format_args!(",\"mine\":{mine},\"cpu\":{cpu:.1},\"mem\":{mem},\"disk\":{disk},\"kind\":\"{}\",\"app\":", s.kind));
                quote(out, &s.app);
                let _ = std::io::Write::write_fmt(out, format_args!(",\"state\":\"{}\",\"key\":\"{key}\"}}", state as char));
            }
            if let Some(s) = self.seen.get_mut(&pid) {
                (s.ticks, s.moved, s.turn) = (ticks, moved, self.turn);
            }
        }
        let turn = self.turn;
        self.seen.retain(|_, s| s.turn == turn);
        threads
    }
}

fn card(c: &Option<Card>, out: &mut Vec<u8>) {
    let Some(c) = c else { out.extend(b"{}"); return };
    out.extend(b"{\"name\":");
    quote(out, &c.name);
    let _ = write!(out, ",\"use\":{},\"temp\":{},\"used\":{},\"total\":{},\"power\":{},\"clock\":{},\"fan\":{}}}", c.usage, c.temp, c.used, c.total, c.power, c.clock, c.fan);
}

extern "C" fn leave(_: libc::c_int) {
    unsafe { libc::_exit(0) }
}

pub fn run() -> i32 {
    unsafe { libc::signal(libc::SIGINT, leave as *const () as libc::sighandler_t) };
    let cores = unsafe { libc::sysconf(libc::_SC_NPROCESSORS_ONLN) }.max(1) as usize;
    let gpu: Arc<Mutex<Option<Card>>> = Default::default();
    // On its own thread: a driver that hangs must not take the rest along.
    let shared = gpu.clone();
    let _ = std::thread::Builder::new().stack_size(256 << 10).spawn(move || {
        let n = if crate::machine::nvidia_sleeps() { None } else { Nvml::open(&crate::machine::library("libnvidia-ml.so.1")) };
        let m = if n.is_none() { crate::machine::Meter::find() } else { None };
        if n.is_none() && m.is_none() {
            return;
        }
        loop {
            if let Some(c) = n.as_ref().map_or_else(|| m.as_ref().map(|m| m.read()), |n| n.read()) && let Ok(mut g) = shared.lock() {
                *g = Some(c);
            }
            std::thread::sleep(Duration::from_millis(1500));
        }
    });
    let mut buf = Vec::with_capacity(65536);
    let model = read("/proc/cpuinfo").lines().find_map(|l| l.strip_prefix("model name")?.trim_start().strip_prefix(':').map(|n| n.trim().to_string())).unwrap_or_default();
    let mut disk0 = disks();
    let names: HashMap<String, String> = disk0.iter().map(|(d, _)| (d.clone(), read(&format!("/sys/block/{d}/device/model")).split_whitespace().collect::<Vec<_>>().join(" "))).collect();
    let mut procs = Processes {
        seen: HashMap::new(), users: HashMap::new(), turn: 0, me: unsafe { libc::getuid() }, hz: unsafe { libc::sysconf(libc::_SC_CLK_TCK) } as f64,
        page: unsafe { libc::sysconf(libc::_SC_PAGESIZE) } as u64, cores: cores as f64, buf: Vec::with_capacity(16384), more: Vec::with_capacity(16384),
    };
    let (mut cpu0, mut net0, mut t0) = (cpu_times(&mut buf), nets(), Instant::now());
    procs.pass(0.0, None);
    std::thread::sleep(Duration::from_millis(400));
    let (package, inside) = sensors(cores);
    let mut cool = cooling_files();
    let mut stdout = std::io::stdout().lock();
    let (mut list, mut o): (Vec<u8>, Vec<u8>) = (Vec::with_capacity(131072), Vec::with_capacity(131072));
    loop {
        let t = Instant::now();
        let span = (t - t0).as_secs_f64();
        let (cpu1, disk1, net1, mem) = (cpu_times(&mut buf), disks(), nets(), read("/proc/meminfo"));
        let load: Vec<f64> = cpu0.iter().zip(&cpu1).map(|(a, b)| (100.0 * (1.0 - (b.1 as f64 - a.1 as f64) / (b.0 as f64 - a.0 as f64).max(1.0))).clamp(0.0, 100.0)).collect();
        list.clear();
        let threads = procs.pass(span, Some(&mut list));
        let m = |k: &str| mem.lines().find_map(|l| l.strip_prefix(k)?.strip_prefix(':')?.split_whitespace().next()?.parse::<u64>().ok()).unwrap_or(0);
        o.clear();
        o.extend(b"{\"cpu\":{\"name\":");
        quote(&mut o, &model);
        let _ = write!(o, ",\"use\":{:.1},\"cores\":[", load.first().unwrap_or(&0.0));
        for (i, v) in load.iter().skip(1).enumerate() {
            let _ = write!(o, "{}{v:.1}", if i > 0 { "," } else { "" });
        }
        let _ = write!(o, "],\"freq\":{:.2},\"temp\":{},\"temps\":[", frequency(&mut buf), degrees(package.as_deref()));
        for (i, f) in inside.iter().enumerate() {
            let _ = write!(o, "{}{}", if i > 0 { "," } else { "" }, degrees(f.as_deref()));
        }
        let avg = read("/proc/loadavg");
        let _ = write!(o, "],\"load\":[{}],\"threads\":{threads},\"up\":{}}}", avg.split_whitespace().take(3).collect::<Vec<_>>().join(","), read("/proc/uptime").split_whitespace().next().unwrap_or("0"));
        let _ = write!(o, ",\"mem\":{{\"total\":{},\"free\":{},\"cached\":{},\"swapTotal\":{},\"swapFree\":{}}}", m("MemTotal"), m("MemAvailable"), m("Cached") + m("Buffers"), m("SwapTotal"), m("SwapFree"));
        o.extend(b",\"disks\":[");
        let mut first = true;
        for (d, v) in &disk1 {
            let Some((_, a)) = disk0.iter().find(|(n, _)| n == d) else { continue };
            o.extend(if first { &b"{\"id\":"[..] } else { &b",{\"id\":"[..] });
            first = false;
            quote(&mut o, d);
            o.extend(b",\"name\":");
            quote(&mut o, names.get(d).filter(|n| !n.is_empty()).unwrap_or(d));
            let gain = |i: usize| v[i].saturating_sub(a[i]) as f64 / span;
            let _ = write!(o, ",\"read\":{},\"write\":{},\"use\":{}}}", gain(0), gain(1), (gain(2) / 10.0).min(100.0));
        }
        let root = statvfs("/").unwrap_or((0, 0));
        let _ = write!(o, "],\"root\":{{\"total\":{},\"free\":{}}},\"volumes\":", root.0, root.1);
        volumes(&mut o);
        o.extend(b",\"nets\":[");
        first = true;
        for (n, v) in &net1 {
            let Some((_, a)) = net0.iter().find(|(m, _)| m == n) else { continue };
            o.extend(if first { &b"{\"id\":"[..] } else { &b",{\"id\":"[..] });
            first = false;
            quote(&mut o, n);
            let live = read(&format!("/sys/class/net/{n}/operstate")).trim() != "down";
            let _ = write!(o, ",\"down\":{},\"up\":{},\"total\":{},\"live\":{live}}}", v.0.saturating_sub(a.0) as f64 / span, v.1.saturating_sub(a.1) as f64 / span, v.0 + v.1);
        }
        o.extend(b"],\"gpu\":");
        card(&gpu.lock().map(|g| g.clone()).unwrap_or(None), &mut o);
        o.extend(b",\"cool\":");
        cooling(&mut cool, &mut o);
        o.extend(b",\"list\":[");
        o.extend(&list);
        o.extend(b"]}\n");
        if stdout.write_all(&o).and_then(|_| stdout.flush()).is_err() {
            return 0;
        }
        (cpu0, disk0, net0, t0) = (cpu1, disk1, net1, t);
        std::thread::sleep(Duration::from_secs_f64((TICK - t.elapsed().as_secs_f64()).max(0.2)));
    }
}
