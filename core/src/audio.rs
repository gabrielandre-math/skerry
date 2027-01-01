// audio: the engine behind the sound page. It puts filters inside the devices themselves, so no new device shows up, and
// keeps the profile of each one. What is known about the filters of PipeWire was measured on a bench: see INTERFACE.md.
//   A rule file makes them come by themselves when WirePlumber starts; from then on they are sent straight to the device,
//   because WirePlumber reads its rules only once. A device that comes back gets the old rule, and the watch corrects it.
use crate::controls;
use crate::graph::{self, Clean, Engine, GATE, LANES, NOISE, DYNAMICS, SLOTS};
use crate::profile::{self, Profile, Side};
use crate::hearing;
use crate::util::{capture, emit, home, md5, me, read, save};
use serde_json::{Map, Value, json};
use std::io::Read;
use std::os::unix::fs::{DirBuilderExt, PermissionsExt};
use std::os::unix::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::time::Duration;

type Fault = &'static str;
const PAST: usize = 10;
pub const ROOM: &str = "skerry.seven";

fn config() -> PathBuf {
    std::env::var_os("XDG_CONFIG_HOME").filter(|s| !s.is_empty()).map_or_else(|| PathBuf::from(home()).join(".config"), PathBuf::from)
}
fn runtime() -> PathBuf {
    let d = PathBuf::from(std::env::var_os("XDG_RUNTIME_DIR").unwrap_or_else(|| "/tmp".into())).join("skerry");
    let _ = std::fs::DirBuilder::new().recursive(true).mode(0o700).create(&d);
    d
}
fn store_at() -> PathBuf { PathBuf::from(home()).join(".config/omarchy/skerry/sound.json") }
fn rules_at() -> PathBuf { config().join("wireplumber/wireplumber.conf.d/70-skerry-sound.conf") }
fn load(p: &Path) -> Value {
    let v = std::fs::read(p).ok().and_then(|b| serde_json::from_slice(&b).ok()).unwrap_or(Value::Null);
    if v.is_object() { v } else { json!({}) }
}
/// Private from the first byte: the name of a device can carry its serial number.
fn keep(p: &Path, text: &str) -> Result<(), Fault> {
    let _ = std::fs::create_dir_all(p.parent().unwrap_or(Path::new("/")));
    if !p.exists() {
        std::fs::write(p, "").map_err(|_| "write")?;
        let _ = std::fs::set_permissions(p, std::fs::Permissions::from_mode(0o600));
    }
    save(p, text.as_bytes(), ".new").map_err(|_| "write")?;
    let _ = std::fs::set_permissions(p, std::fs::Permissions::from_mode(0o600));
    Ok(())
}
fn lock(name: &str, wait: bool) -> Option<std::fs::File> {
    use std::os::fd::AsRawFd;
    let f = std::fs::OpenOptions::new().create(true).truncate(false).write(true).open(runtime().join(name)).ok()?;
    (unsafe { libc::flock(f.as_raw_fd(), libc::LOCK_EX | if wait { 0 } else { libc::LOCK_NB }) } == 0).then_some(f)
}
fn now() -> i64 { crate::repair::now() }
fn pause(ms: u64) { std::thread::sleep(Duration::from_millis(ms)); }

// ---- what is there

fn text(v: &Value, k: &str) -> String {
    match &v[k] { Value::String(s) => s.trim().into(), Value::Number(n) => n.to_string(), Value::Bool(b) => b.to_string(), _ => String::new() }
}
fn list(v: &Value) -> &[Value] { v.as_array().map_or(&[], |a| a) }

#[derive(Clone, Default, Debug)]
struct Node { id: u64, serial: String, name: String, key: String, label: String, out: bool, channels: usize, rate: u64, running: bool }
#[derive(Clone, Default, Debug)]
struct Stream { id: u64, serial: String, app: String, out: bool, at: Option<u64>, channels: usize, deaf: bool }
#[derive(Default, Debug)]
struct Look { nodes: Vec<Node>, streams: Vec<Stream>, defaults: [String; 2], room: Option<u64>, pipewire: String, manager: (String, u64), all: Vec<String> }

/// The first name that says something, without the number that belongs to one person's device.
fn clean(names: &[String], serial: &str) -> String {
    names.iter().map(|n| if serial.len() > 3 { n.replace(serial, "") } else { n.clone() }).map(|n| n.split_whitespace().collect::<Vec<_>>().join(" ")).find(|n| !n.is_empty()).unwrap_or_default()
}
fn code(p: &Value) -> Option<String> {
    let hex = |k: &str| { let s = text(p, k); s.strip_prefix("0x").map_or_else(|| s.parse().ok(), |h| u32::from_str_radix(h, 16).ok()) };
    Some(format!("{:04x}:{:04x}", hex("device.vendor.id")?, hex("device.product.id")?))
}
fn places(v: &Value) -> usize {
    match v { Value::Array(a) => a.len(), Value::String(s) => s.split(|c: char| !c.is_alphanumeric()).filter(|w| !w.is_empty()).count(), _ => 0 }
}
fn told(route: &Value, key: &str) -> String {
    let all = list(&route["info"]);
    all.iter().skip(1).step_by(2).position(|k| k == key).and_then(|i| all.get(2 + 2 * i)).and_then(Value::as_str).unwrap_or("").trim().into()
}

/// The key of a device: the one the page uses, and which way the sound goes. It has no serial number and is the same
/// every time the device is plugged in.
fn read_dump(dump: &Value) -> Look {
    let of = |kind: &str| list(dump).iter().filter(|o| o["type"].as_str().is_some_and(|t| t.ends_with(kind))).filter_map(|o| Some((o["id"].as_u64()?, &o["info"]))).collect::<Vec<_>>();
    let nodes = of(":Node");
    let cards = of(":Device");
    let links: Vec<(u64, u64)> = of(":Link").iter().filter_map(|(_, i)| Some((i["output-node-id"].as_u64()?, i["input-node-id"].as_u64()?))).collect();
    let mut l = Look::default();
    for (id, i) in &nodes {
        let p = &i["props"];
        let (class, name) = (text(p, "media.class"), text(p, "node.name"));
        let format = &i["params"]["Format"][0];
        let channels = [format["channels"].as_u64().unwrap_or(0) as usize, places(&p["audio.position"]), text(p, "audio.channels").parse().unwrap_or(0)].into_iter().find(|n| *n > 0).unwrap_or(0);
        l.all.push(name.clone());
        if name == ROOM { l.room = Some(*id); }
        // The two halves of a filter chain are not devices, and what they do is their own business.
        if !text(p, "node.link-group").is_empty() { continue; }
        let serial = text(p, "object.serial");
        if class == "Audio/Sink" || class == "Audio/Source" {
            let out = class == "Audio/Sink";
            let card = cards.iter().find(|(c, _)| c.to_string() == text(p, "device.id")).map(|(_, c)| *c);
            let of = |k: &str| Some(text(p, k)).filter(|s| !s.is_empty()).or_else(|| card.map(|c| text(&c["props"], k))).unwrap_or_default();
            let part = text(p, "card.profile.device");
            let route = card.and_then(|c| list(&c["params"]["Route"]).iter().find(|r| text(r, "device") == part && (r["direction"] == "Output") == out));
            let port = route.map(|r| told(r, "port.type")).unwrap_or_default();
            let screen = route.map(|r| told(r, "device.product.name")).unwrap_or_default();
            let (bus, api) = (of("device.bus"), of("device.api"));
            let link = if bus == "usb" { "usb" } else if bus == "bluetooth" || api.starts_with("bluez") { "bluetooth" } else if ["pci", "isa", "platform", "soc"].contains(&bus.as_str()) || api == "alsa" { "inner" } else { "virtual" };
            let nick = clean(&[text(p, "node.nick"), of("device.nick"), text(p, "node.description"), of("device.description")], &of("device.serial"));
            let label = if port == "hdmi" && !screen.is_empty() { screen } else { nick };
            let code = card.and_then(|c| code(&c["props"])).or_else(|| code(p)).unwrap_or_default();
            let base = match link {
                _ if port == "hdmi" => format!("hdmi:{label}"),
                "usb" | "bluetooth" if !code.is_empty() => format!("{link}:{code}"),
                "inner" => format!("inner:{code}:{port}"),
                _ => format!("{link}:{label}"),
            };
            l.nodes.push(Node { id: *id, serial, name, key: format!("{base}:{}", if out { "out" } else { "in" }), label, out, channels, rate: format["rate"].as_u64().or_else(|| text(p, "audio.rate").parse().ok()).unwrap_or(0), running: i["state"] == "running" });
        } else if class.starts_with("Stream/") && class.ends_with("/Audio") {
            let out = class == "Stream/Output/Audio";
            let at = links.iter().find_map(|(a, b)| if out && a == id { Some(*b) } else if !out && b == id { Some(*a) } else { None });
            let app = clean(&[text(p, "application.name"), text(p, "node.description"), name], "");
            l.streams.push(Stream { id: *id, serial, app, out, at, channels, deaf: text(p, "stream.capture.sink") == "true" || text(p, "stream.monitor") == "true" });
        }
    }
    for m in list(dump).iter().filter(|o| o["props"]["metadata.name"] == "default").flat_map(|o| list(&o["metadata"])) {
        for (i, k) in ["default.audio.sink", "default.audio.source"].iter().enumerate() { if m["key"] == *k { l.defaults[i] = text(&m["value"], "name"); } }
    }
    for (_, c) in of(":Client") {
        if text(&c["props"], "application.name") == "WirePlumber" { l.manager = (text(&c["props"], "object.serial"), text(&c["props"], "application.process.id").parse().unwrap_or(0)); }
    }
    l.pipewire = of(":Core").first().map(|(_, c)| text(c, "version")).unwrap_or_default();
    l
}
fn look() -> Result<Look, Fault> {
    let (good, o, _) = capture(&mut Command::new("pw-dump"), Duration::from_secs(8)).ok_or("no-pipewire")?;
    let v: Value = serde_json::from_slice(&o).map_err(|_| "no-pipewire")?;
    if !good || list(&v).is_empty() { return Err("no-pipewire"); }
    Ok(read_dump(&v))
}
fn send(id: u64, params: Vec<Value>) -> bool {
    capture(Command::new("pw-cli").args(["set-param", &id.to_string(), "Props", &json!({ "params": params }).to_string()]), Duration::from_secs(5)).is_some_and(|(good, _, e)| good && !String::from_utf8_lossy(&e).contains("rror"))
}
fn slot(i: usize) -> Value { json!(format!("audioconvert.filter-graph.{i}")) }

// ---- what should be there

/// What goes in the places of one device.
#[derive(Clone, PartialEq, Debug)]
struct Want { noise: String, bands: Vec<graph::Band>, before: f64, dynamics: String }
impl Want {
    fn of(p: &Profile, channels: usize) -> Want {
        Want { noise: p.rest().and_then(|rest| Some(graph::clean(&Clean { engine: engine()?, rest }))).unwrap_or_default(), bands: p.all(), before: p.before(), dynamics: graph::dynamics(channels, &p.chain()) }
    }
    /// The sound as it was, only as soft as the profile makes it: without the same volume the louder one always wins.
    fn plain(p: &Profile, channels: usize) -> Want {
        Want { noise: String::new(), bands: Vec::new(), before: if p.side() == Side::Out { p.louder().min(0.0) } else { 0.0 }, dynamics: graph::dynamics(channels, &graph::Chain { ceiling: p.chain().ceiling, ..Default::default() }) }
    }
    fn mark(&self) -> Value { json!([md5(self.noise.as_bytes()), md5(graph::lane(0, &self.bands, self.before).as_bytes()), md5(self.dynamics.as_bytes())]) }
    fn graphs(&self) -> [String; SLOTS] {
        let or = |s: &String| if s.is_empty() { graph::nothing() } else { s.clone() };
        let mut o: [String; SLOTS] = std::array::from_fn(|_| graph::nothing());
        o[GATE] = graph::gate();
        o[DYNAMICS] = or(&self.dynamics);
        o[LANES[0]] = graph::lane(0, &self.bands, self.before);
        o[NOISE] = or(&self.noise);
        o
    }
}

/// The one in use, of those that are installed; they are packages of the system. With speech in Portuguese and real noise
/// both had the same mark (3.03 and 3.02, from 2.71), and RNNoise takes 1% of a core where the other takes 17%.
const ENGINES: [Engine; 2] = [Engine::Rnnoise, Engine::DeepFilter];
fn engine() -> Option<Engine> {
    ENGINES.into_iter().find(|e| Path::new(e.file()).is_file())
}
fn profile_of(v: &Value) -> Option<Profile> {
    profile::check(v, ears(v)).ok().map(|r| r.0)
}
fn ears(v: &Value) -> bool { ["headphones", "headset"].contains(&v["kind"].as_str().unwrap_or("")) }

struct Book { v: Value }
impl Book {
    fn open() -> Book { Book { v: load(&store_at()) } }
    fn devices(&self) -> impl Iterator<Item = (&String, &Value)> { self.v["devices"].as_object().into_iter().flatten() }
    /// What was settled for a device, without what is still being tried.
    fn settled(&self, key: &str) -> Option<Profile> { profile_of(&self.v["devices"][key]["profile"]) }
    fn trial(&self, key: &str) -> Option<Profile> {
        let t = &self.v["devices"][key]["trial"];
        (t["until"].as_i64()? > now()).then(|| profile_of(&t["profile"]))?
    }
    fn current(&self, key: &str) -> Option<Profile> { self.trial(key).or_else(|| self.settled(key)) }
    fn save(&self) -> Result<(), Fault> { keep(&store_at(), &serde_json::to_string_pretty(&self.v).unwrap_or_default()) }
    /// The microphone whose profile leaves some programs out. The filters go to the programs then, and only one such
    /// profile can be told in a rule; the watch puts the others right.
    fn shared(&self) -> Option<Profile> { self.devices().filter_map(|(k, _)| self.settled(k)).find(|p| !p.raw.is_empty()) }
}

// ---- the rule

/// A value that matches this text and nothing else: names come from outside, and `~` and `!` mean something in a rule.
fn exactly(name: &str) -> String {
    if name.starts_with(['~', '!']) { json!(format!("~^{}$", plain(name))).to_string() } else { json!(name).to_string() }
}
fn plain(name: &str) -> String {
    name.chars().flat_map(|c| if c.is_alphanumeric() || " _-".contains(c) { vec![c] } else { vec!['\\', c] }).collect()
}
/// WirePlumber changed the name of the section after 0.5.19; its own script says which one it reads.
fn section() -> &'static str {
    let own = read("/usr/share/wireplumber/scripts/node/filter-graph.lua") + &read("/usr/share/wireplumber/scripts/node/stream-filter-graph.lua");
    if own.contains("\"stream.filter-graph.rules\"") && !own.contains("\"node.filter-graph.rules\"") { "stream.filter-graph.rules" } else { "node.filter-graph.rules" }
}
fn rule(matches: &str, w: &Want) -> String {
    format!("  {{ matches = [ {{ {matches} }} ]\n    actions = {{ create-filter-graph = [\n      {}\n    ] }}\n  }}\n", w.graphs().join("\n      "))
}
fn rules(b: &Book, channels: &dyn Fn(&str) -> usize) -> String {
    let mut o = String::new();
    for (key, d) in b.devices() {
        let Some(p) = b.settled(key).filter(|p| p.raw.is_empty()) else { continue };
        for n in list(&d["names"]).iter().filter_map(Value::as_str) { o += &rule(&format!("node.name = {}", exactly(n)), &Want::of(&p, channels(n))); }
    }
    if let Some(p) = b.shared() {
        let all = p.raw.iter().map(|n| plain(n)).collect::<Vec<_>>().join("|");
        // Not what records the sound that plays, and not the inside of other filters.
        o += &rule(&format!("media.class = \"Stream/Input/Audio\" stream.capture.sink = \"!true\" stream.monitor = \"!true\" node.link-group = \"!~.*\" application.name = {}", json!(format!("!~^({all})$"))), &Want::of(&p, 0));
    }
    if o.is_empty() { return o; }
    format!("# Written by the sound page of the settings. Changes made here are lost: use the page.\n{} = [\n{o}]\n", section())
}
fn write_rules(b: &Book, l: Option<&Look>) -> Result<(), Fault> {
    let ledger = load(&ledger_at());
    let channels = |n: &str| l.and_then(|l| l.nodes.iter().find(|x| x.name == n)).map(|x| x.channels).filter(|c| *c > 0).or_else(|| ledger["channels"][n].as_u64().map(|c| c as usize)).unwrap_or(0);
    let new = rules(b, &channels);
    let at = rules_at();
    if new.is_empty() { let _ = std::fs::remove_file(&at); return Ok(()); }
    // Its date tells whether WirePlumber knows it, so it only changes when it has to.
    if read(&at.to_string_lossy()) == new { return Ok(()); }
    keep(&at, &new)
}

// ---- making it so

fn ledger_at() -> PathBuf { runtime().join("sound-engine.json") }
/// When a process began, in seconds since 1970.
fn began(pid: u64) -> f64 {
    let ticks: f64 = read(&format!("/proc/{pid}/stat")).rsplit(')').next().and_then(|s| s.split_whitespace().nth(19)?.parse().ok()).unwrap_or(0.0);
    let boot: f64 = read("/proc/stat").lines().find_map(|l| l.strip_prefix("btime ")?.trim().parse().ok()).unwrap_or(0.0);
    boot + ticks / unsafe { libc::sysconf(libc::_SC_CLK_TCK) } as f64
}
/// Whether what WirePlumber has in memory is what the file says now.
fn fresh(l: &Look) -> bool {
    let at = std::fs::metadata(rules_at()).and_then(|m| m.modified()).ok().and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok()).map(|d| d.as_secs_f64());
    let start = began(l.manager.1);
    // No file now does not mean there was none when it started: the ledger remembers that one was taken away.
    match at { Some(t) => t + 1.0 < start, None => load(&ledger_at())["gone"].as_f64().is_none_or(|t| t + 1.0 < start) }
}

/// Puts one device as it should be, in the way that is heard the least. `had` is what is known to be in it.
fn put(id: u64, running: bool, had: &Value, want: Option<&Want>) -> Option<Value> {
    let same = |i: usize, w: &Want| had["mark"][i] == w.mark()[i];
    let lane = had["lane"].as_u64().unwrap_or(0) as usize;
    let Some(w) = want else {
        if had.is_null() { return Some(Value::Null); }
        // Everything out, behind the closed gate; and then the gate, which changes nothing while it is open.
        let mut p = vec![];
        for i in 1..SLOTS { p.extend([slot(i), json!("")]); }
        if running { send(id, vec![json!("door:Add"), json!(1.0)]); pause(90); }
        if !send(id, p) { return None; }
        if running { pause(60); send(id, vec![json!("door:Add"), json!(0.0)]); pause(120); }
        send(id, vec![slot(GATE), json!("")]);
        return Some(Value::Null);
    };
    if same(0, w) && same(1, w) && same(2, w) { return Some(had.clone()); }
    if same(0, w) && same(2, w) {
        let next = 1 - lane;
        let good = send(id, vec![slot(LANES[next]), json!(graph::lane(next, &w.bands, w.before)), json!(format!("{}:Add", ["va", "vb"][lane])), json!(0.0)]);
        if !good { return None; }
        // The old one is silent by now. Left there, it would wake up with the device.
        pause(if running { 120 } else { 30 });
        send(id, vec![slot(LANES[lane]), json!("")]);
        return Some(json!({ "lane": next, "mark": w.mark() }));
    }
    let g = w.graphs();
    let mut p = vec![];
    for (i, g) in g.iter().enumerate().skip(1) { p.extend([slot(i), json!(g)]); }
    if running {
        if had.is_null() || had["mark"].is_null() { send(id, vec![slot(GATE), json!(g[GATE])]); pause(50); }
        send(id, vec![json!("door:Add"), json!(1.0)]);
        pause(90);
        if !send(id, p) { send(id, vec![json!("door:Add"), json!(0.0)]); return None; }
        pause(if w.noise.is_empty() { 60 } else { 180 });
        send(id, vec![json!("door:Add"), json!(0.0)]);
    } else {
        p.extend([slot(GATE), json!(g[GATE])]);
        if !send(id, p) { return None; }
    }
    Some(json!({ "lane": 0, "mark": w.mark() }))
}

/// Makes every device and program sound as it was settled. Gives back how many had to change.
fn settle(b: &Book) -> Result<usize, Fault> {
    let _one = lock("sound-engine.lock", true);
    let l = look()?;
    let mut ledger = load(&ledger_at());
    if ledger["manager"] != l.manager.0.as_str() {
        ledger = json!({ "manager": l.manager.0, "gone": ledger["gone"], "channels": ledger["channels"], "compare": ledger["compare"] });
    }
    let known = fresh(&l);
    let comparing = |k: &str| ledger["compare"][k] == true;
    let mut nodes = Map::new();
    let mut changed = 0;
    let mut bad = false;
    let mut go = |id: u64, serial: &str, running: bool, want: Option<Want>, ruled: Option<Want>| {
        let had = match &ledger["nodes"][serial] {
            Value::Null if known => ruled.map_or(Value::Null, |w| json!({ "lane": 0, "mark": w.mark() })),
            // It may have anything from an older rule: say all of it again.
            Value::Null => json!({ "lane": 0, "mark": Value::Null }),
            v if v["none"] == true => Value::Null,
            v => v.clone(),
        };
        match put(id, running, &had, want.as_ref()) {
            Some(v) => { if v != had { changed += 1; } nodes.insert(serial.into(), if v.is_null() { json!({ "none": true }) } else { v }); }
            None => bad = true,
        }
    };
    for n in &l.nodes {
        let of = |p: Option<Profile>| p.filter(|p| p.raw.is_empty()).map(|p| Want::of(&p, n.channels));
        let want = if comparing(&n.key) { b.current(&n.key).filter(|p| p.raw.is_empty()).map(|p| Want::plain(&p, n.channels)) } else { of(b.current(&n.key)) };
        go(n.id, &n.serial, n.running, want, of(b.settled(&n.key)));
    }
    let shared = b.shared();
    for s in l.streams.iter().filter(|s| !s.out && !s.deaf) {
        let Some(at) = s.at.and_then(|at| l.nodes.iter().find(|n| n.id == at)) else { continue };
        let of = |p: Option<Profile>| p.filter(|p| !p.raw.is_empty() && !p.raw.contains(&s.app)).map(|p| Want::of(&p, 0));
        let want = if comparing(&at.key) { None } else { of(b.current(&at.key)) };
        go(s.id, &s.serial, true, want, of(shared.clone()));
    }
    ledger["nodes"] = Value::Object(nodes);
    for n in &l.nodes { if n.channels > 0 { ledger["channels"][&n.name] = json!(n.channels); } }
    keep(&ledger_at(), &ledger.to_string())?;
    if bad { return Err("refused"); }
    Ok(changed)
}

/// Changes what is written about a device, the rule and the sound, in this order: if anything stops halfway, the next
/// start has the new one whole.
fn change(key: &str, f: impl FnOnce(&mut Value) -> Result<(), Fault>) -> Result<Book, Fault> {
    let _one = lock("sound-book.lock", true);
    let mut b = Book::open();
    let l = look().ok();
    if b.v["devices"][key].is_null() { b.v["devices"][key] = json!({ "names": [], "past": [] }); }
    let d = &mut b.v["devices"][key];
    for n in l.iter().flat_map(|l| &l.nodes).filter(|n| n.key == key) {
        d["label"] = json!(n.label);
        if !list(&d["names"]).iter().any(|x| *x == n.name) && let Some(a) = d["names"].as_array_mut() { a.push(json!(n.name)); }
    }
    f(d)?;
    b.save()?;
    let was = rules_at().exists();
    write_rules(&b, l.as_ref())?;
    if was && !rules_at().exists() { let mut g = load(&ledger_at()); g["gone"] = json!(now()); keep(&ledger_at(), &g.to_string())?; }
    Ok(b)
}
fn compare(key: &str, on: bool) -> Result<(), Fault> {
    let _one = lock("sound-engine.lock", true);
    let mut g = load(&ledger_at());
    g["compare"][key] = json!(on);
    keep(&ledger_at(), &g.to_string())
}
fn push(d: &mut Value, old: Value) {
    if let Some(p) = d["past"].as_array_mut() { p.push(old); let n = p.len(); if n > PAST { p.drain(..n - PAST); } }
}
fn apart(args: &[&str]) {
    let Some(me) = me() else { return };
    let mut c = Command::new(me);
    c.arg("audio").args(args).stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null());
    unsafe { c.pre_exec(|| { libc::setsid(); Ok(()) }) };
    let _ = c.spawn();
}
/// The watch is only needed while something may have to be put again.
fn watched(b: &Book) -> bool { b.devices().any(|(_, d)| d["profile"].is_object() || d["trial"].is_object()) || b.v["room"]["on"] == true || !load(&ledger_at())["gone"].is_null() }
fn guard(b: &Book) { if watched(b) && lock("sound-watch.lock", false).is_some() { apart(&["watch"]); } }

fn put_on(v: &Value, back: Option<i64>) -> Result<Value, Fault> {
    let (p, cuts) = profile::check(v, ears(v))?;
    let mut clean = p.json();
    if let Some(k) = v["kind"].as_str() { clean["kind"] = json!(k); }
    let key = p.device.clone();
    let token = format!("{}-{}", now(), std::process::id());
    let b = change(&key, |d| {
        if let Some(s) = back { d["trial"] = json!({ "profile": clean, "until": now() + s, "token": token }); return Ok(()); }
        let old = d["profile"].take();
        if old != clean { push(d, old); }
        d["profile"] = clean.clone();
        d["trial"] = Value::Null;
        Ok(())
    })?;
    compare(&key, false)?;
    let n = settle(&b)?;
    if let Some(s) = back { apart(&["back", &key, &token, &s.to_string()]); }
    guard(&b);
    Ok(json!({ "ok": true, "profile": clean, "cuts": cuts, "changed": n, "trial": back.unwrap_or(0), "here": look().is_ok_and(|l| l.nodes.iter().any(|n| n.key == key)) }))
}
fn confirm(key: &str) -> Result<Value, Fault> {
    let b = change(key, |d| {
        let t = d["trial"].take();
        if !t["profile"].is_object() || t["until"].as_i64().unwrap_or(0) <= now() { return Err("no-trial"); }
        let old = d["profile"].take();
        push(d, old);
        d["profile"] = t["profile"].clone();
        Ok(())
    })?;
    settle(&b)?;
    guard(&b);
    Ok(json!({ "ok": true }))
}
fn undo(key: &str) -> Result<Value, Fault> {
    let b = change(key, |d| {
        // Taking back something that is being tried only ends the trial.
        if d["trial"].is_object() { d["trial"] = Value::Null; return Ok(()); }
        d["profile"] = d["past"].as_array_mut().and_then(Vec::pop).ok_or("nothing")?;
        Ok(())
    })?;
    compare(key, false)?;
    settle(&b)?;
    Ok(json!({ "ok": true, "profile": b.v["devices"][key]["profile"], "undo": list(&b.v["devices"][key]["past"]).len() }))
}
fn take(key: &str) -> Result<Value, Fault> {
    let b = change(key, |d| {
        d["trial"] = Value::Null;
        let old = d["profile"].take();
        if !old.is_object() { return Err("nothing"); }
        push(d, old);
        Ok(())
    })?;
    compare(key, false)?;
    settle(&b)?;
    Ok(json!({ "ok": true }))
}
fn swap(key: &str, plain: bool) -> Result<Value, Fault> {
    let b = Book::open();
    if b.current(key).is_none() { return Err("nothing"); }
    compare(key, plain)?;
    settle(&b)?;
    Ok(json!({ "ok": true, "using": if plain { "original" } else { "profile" } }))
}

// ---- 7.1 on two ears

fn heads_at() -> Vec<PathBuf> {
    [me().and_then(|p| Some(p.parent()?.join("heads"))), Some(PathBuf::from(home()).join(".local/share/skerry/heads"))].into_iter().flatten().collect()
}
/// The heads there are: the one that comes with the system and those beside this program. `db` makes all equally loud.
fn heads() -> Vec<Value> {
    let mut o: Vec<Value> = Vec::new();
    for d in heads_at() {
        for h in list(&load(&d.join("heads.json"))["heads"]) {
            let file = d.join(text(h, "file"));
            if !text(h, "file").contains('/') && !o.iter().any(|x| x["id"] == h["id"]) { let mut h = h.clone(); h["file"] = json!(file); o.push(h); }
        }
    }
    // Last, so that it is the one used only when there is no other: the heads of people fit people better.
    o.push(json!({ "id": "kemar", "name": "KEMAR", "file": "/usr/share/libmysofa/MIT_KEMAR_normal_pinna.sofa", "db": KEMAR_DB }));
    o.retain(|h| Path::new(&text(h, "file")).is_file());
    o
}
/// What makes the front pair of the KEMAR as loud as plain stereo.
const KEMAR_DB: f64 = -5.7;
/// Where each box stands, in degrees to the left, and its level.
const BOXES: [(&str, f64); 8] = [("FL", 30.0), ("FR", -30.0), ("FC", 0.0), ("LFE", 0.0), ("RL", 145.0), ("RR", -145.0), ("SL", 100.0), ("SR", -100.0)];

fn boxes(v: &Value) -> [(f64, f64); 8] {
    std::array::from_fn(|i| {
        let (name, at) = BOXES[i];
        let b = list(v).iter().find(|b| b["at"] == name).unwrap_or(&Value::Null);
        // The boxes stay on their own side, and none gets louder than the others by more than 6 dB.
        let side = if at == 0.0 { (0.0, 0.0) } else if at > 0.0 { (5.0, 175.0) } else { (-175.0, -5.0) };
        (b["degrees"].as_f64().unwrap_or(at).clamp(side.0, side.1), b["db"].as_f64().unwrap_or(0.0).clamp(-12.0, 6.0))
    })
}
/// Always a real device: following the default one would lead back to the 7.1 itself once it is the default.
fn exit<'a>(key: &str, l: &'a Look) -> Result<&'a Node, Fault> {
    l.nodes.iter().filter(|n| n.out).find(|n| n.key == key).or_else(|| l.nodes.iter().find(|n| n.out && n.name == l.defaults[0])).or_else(|| l.nodes.iter().find(|n| n.out)).ok_or("no-output")
}
fn room_file(b: &Book, l: &Look) -> Result<String, Fault> {
    let r = &b.v["room"];
    let all = heads();
    let head = all.iter().find(|h| h["id"] == r["head"]).or(all.first()).ok_or("no-head")?;
    let g = graph::room(&graph::Room { sofa: text(head, "file"), gain: head["db"].as_f64().unwrap_or(0.0).clamp(-24.0, 12.0), boxes: boxes(&r["boxes"]) });
    let to = exit(&text(r, "to"), l)?;
    let name = if std::env::var("LC_ALL").or_else(|_| std::env::var("LANG")).is_ok_and(|s| s.starts_with("pt")) { "Som em volta (7.1)" } else { "Surround (7.1)" }; // pt
    Ok(format!("context.properties = {{ log.level = 2 }}\ncontext.spa-libs = {{ audio.convert.* = audioconvert/libspa-audioconvert support.* = support/libspa-support }}\ncontext.modules = [\n  {{ name = libpipewire-module-rt args = {{ nice.level = -11 }} flags = [ ifexists nofail ] }}\n  {{ name = libpipewire-module-protocol-native }}\n  {{ name = libpipewire-module-client-node }}\n  {{ name = libpipewire-module-adapter }}\n  {{ name = libpipewire-module-filter-chain args = {{\n    node.description = {name} media.name = {name}\n    filter.graph = {g}\n    capture.props = {{ node.name = \"{ROOM}\" media.class = Audio/Sink audio.channels = 8 audio.position = [ {} ] priority.session = 100 }}\n    playback.props = {{ node.name = \"{ROOM}.out\" node.passive = true audio.channels = 2 audio.position = [ FL FR ] target.object = {} stream.dont-remix = true }}\n  }} }}\n]\n", graph::EIGHT.join(" "), json!(to.name), name = json!(name)))
}
fn room_stop() {
    let at = runtime().join("seven.pid");
    let pid: i32 = read(&at.to_string_lossy()).trim().parse().unwrap_or(0);
    // Only if it is still ours: numbers come back.
    if pid > 1 && read(&format!("/proc/{pid}/cmdline")).contains("seven.conf") {
        unsafe { libc::kill(pid, libc::SIGTERM); }
        for _ in 0..100 { if !Path::new(&format!("/proc/{pid}")).exists() || read(&format!("/proc/{pid}/cmdline")).is_empty() { break; } pause(10); }
    }
    let _ = std::fs::remove_file(at);
}
fn room_start(b: &Book) -> Result<u64, Fault> {
    let l = look()?;
    let file = runtime().join("seven.conf");
    keep(&file, &room_file(b, &l)?)?;
    room_stop();
    // A process of its own: if it falls, only this output goes with it.
    let mut c = Command::new("pipewire");
    c.arg("-c").arg(&file).stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null());
    unsafe { c.pre_exec(|| { libc::setsid(); Ok(()) }) };
    let child = c.spawn().map_err(|_| "no-pipewire")?;
    let _ = std::fs::write(runtime().join("seven.pid"), child.id().to_string());
    for _ in 0..30 { pause(100); if let Some(id) = look()?.room { return Ok(id); } }
    room_stop();
    Err("refused")
}
fn room(args: &[&str]) -> Result<Value, Fault> {
    let one = lock("sound-book.lock", true);
    let mut b = Book::open();
    let on = b.v["room"]["on"] == true;
    let mut i = 1;
    match args.first().copied() {
        Some("on") => b.v["room"]["on"] = json!(true),
        Some("off") => b.v["room"]["on"] = json!(false),
        Some("adjust") => {
            let v = given(args.get(1).copied().unwrap_or("-"))?;
            for k in ["head", "to"] { if v[k].is_string() { b.v["room"][k] = v[k].clone(); } }
            if v["boxes"].is_array() { b.v["room"]["boxes"] = json!(BOXES.iter().zip(boxes(&v["boxes"])).map(|((n, _), (d, l))| json!({ "at": n, "degrees": d, "db": l })).collect::<Vec<_>>()); }
            i = args.len();
        }
        _ => return Err("usage"),
    }
    while i + 1 < args.len() {
        match args[i] { "--head" => b.v["room"]["head"] = json!(args[i + 1]), "--to" => b.v["room"]["to"] = json!(args[i + 1]), _ => return Err("usage") }
        i += 2;
    }
    if b.v["room"]["head"].is_string() && !heads().iter().any(|h| h["id"] == b.v["room"]["head"]) { return Err("no-head"); }
    b.save()?;
    drop(one);
    let want = b.v["room"]["on"] == true;
    let id = if want { Some(room_start(&b).inspect_err(|_| { if !on { b.v["room"]["on"] = json!(false); let _ = b.save(); } })?) } else { room_stop(); None };
    guard(&b);
    Ok(json!({ "ok": true, "on": want, "id": id }))
}

/// "Where did the sound come from?". Nothing sounds by itself and the head in use does not change: the page asks for each.
fn hearing(args: &[&str]) -> Result<Value, Fault> {
    let _one = lock("sound-hearing.lock", true);
    let at = runtime().join("hearing.json");
    let mut s = load(&at);
    let next = |s: &Value| list(&s["answers"]).iter().position(|a| a["heard"].is_null());
    if let ["begin", ref rest @ ..] = *args {
        let to = match *rest { [] => String::new(), ["--to", key] => key.into(), _ => return Err("usage") };
        let to = exit(&to, &look()?)?.key.clone();
        let ids: Vec<String> = heads().iter().take(6).map(|h| text(h, "id")).collect();
        if ids.len() < 2 { return Err("no-head"); }
        let seed = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_or(1, |d| d.as_nanos() as u64) | 1;
        let answers = hearing::order(&ids, &mut hearing::Dice(seed));
        let n = answers.len();
        keep(&at, &json!({ "to": to, "seed": seed, "answers": answers }).to_string())?;
        return Ok(json!({ "ok": true, "total": n, "choices": [0, 45, 90, 135, 180, 225, 270, 315] }));
    }
    let total = list(&s["answers"]).len();
    if total == 0 { return Err("nothing"); }
    match *args {
        ["play"] => {
            let i = next(&s).ok_or("nothing")?;
            let a = &s["answers"][i];
            let all = heads();
            let h = all.iter().find(|h| h["id"] == a["head"]).ok_or("no-head")?;
            // The same noise when the same sound is asked for again.
            let mut dice = hearing::Dice((s["seed"].as_u64().unwrap_or(1) ^ ((i as u64 + 1) << 32)) | 1);
            let x = hearing::sound(&text(h, "file"), h["db"].as_f64().unwrap_or(0.0).clamp(-24.0, 12.0), a["at"].as_f64().unwrap_or(0.0), &mut dice).ok_or("no-head")?;
            let file = runtime().join("hearing.wav");
            std::fs::write(&file, hearing::wav(&x)).map_err(|_| "write")?;
            let l = look()?;
            let to = l.nodes.iter().find(|n| n.out && n.key == text(&s, "to")).ok_or("device")?;
            let ok = capture(Command::new("pw-cat").args(["-p", "--target", &to.name]).arg(&file), Duration::from_secs(8)).is_some_and(|r| r.0);
            let _ = std::fs::remove_file(file);
            if ok { Ok(json!({ "ok": true, "n": i + 1, "total": total })) } else { Err("refused") }
        }
        ["answer", deg] => {
            let i = next(&s).ok_or("nothing")?;
            let d: f64 = deg.parse().ok().filter(|d: &f64| d.is_finite()).ok_or("number")?;
            s["answers"][i]["heard"] = json!(d.rem_euclid(360.0));
            keep(&at, &s.to_string())?;
            Ok(if i + 1 < total { json!({ "ok": true, "n": i + 1, "total": total, "done": false }) } else { json!({ "ok": true, "n": total, "total": total, "done": true, "result": hearing::result(list(&s["answers"])) }) })
        }
        ["result"] => Ok(json!({ "ok": true, "done": next(&s).is_none(), "result": hearing::result(list(&s["answers"])) })),
        ["stop"] => { let _ = std::fs::remove_file(at); Ok(json!({ "ok": true })) }
        _ => Err("usage"),
    }
}

// ---- keeping it so

/// Watches the devices come and go. While nothing happens it sleeps in a read.
fn watch() -> i32 {
    let Some(_one) = lock("sound-watch.lock", false) else { return 0 };
    let mut missing = 0;
    let mut falls: Vec<i64> = Vec::new();
    loop {
        if !watched(&Book::open()) { return 0; }
        let Ok(mut c) = Command::new("pw-dump").arg("-m").stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::null()).spawn() else { return 1 };
        let mut seen = std::collections::HashMap::new();
        if let Some(o) = c.stdout.take() {
            let o: Box<dyn Read> = Box::new(std::io::BufReader::new(o));
            for part in serde_json::Deserializer::from_reader(o).into_iter::<Value>() {
                let Ok(part) = part else { break };
                missing = 0;
                // Only what was not there yet: a volume that moves is not news, and neither are the programs that this
                // one runs to look and to send.
                let (mut new, mut gone) = (false, false);
                for o in list(&part) {
                    let Some(id) = o["id"].as_u64() else { continue };
                    if o["type"].as_str().is_some_and(|t| t.ends_with(":Node") || t.ends_with(":Link")) { new |= seen.insert(id, text(&o["info"]["props"], "object.serial")).is_none_or(|was| was != text(&o["info"]["props"], "object.serial")); } else if o["info"].is_null() { gone |= seen.remove(&id).is_some(); }
                }
                if !new && !gone { continue; }
                // WirePlumber puts its own rule first; ours has to come after it.
                pause(120);
                let b = Book::open();
                let _ = settle(&b);
                if b.v["room"]["on"] == true && look().is_ok_and(|l| l.room.is_none() && !l.nodes.is_empty()) {
                    falls.retain(|t| now() - t < 60);
                    if falls.len() < 3 { falls.push(now()); let _ = room_start(&b); }
                }
                if !watched(&b) { let _ = c.kill(); let _ = c.wait(); return 0; }
            }
        }
        let _ = c.kill();
        let _ = c.wait();
        // The sound server went away; it usually comes right back.
        missing += 1;
        if missing > 20 { return 0; }
        pause(1500);
    }
}

/// At the start of the session: what was being tried when it ended is over, and the 7.1 comes back.
fn begin() -> Result<Value, Fault> {
    let mut b = Book::open();
    if let Some(d) = b.v["devices"].as_object_mut() { for (_, d) in d.iter_mut() { d["trial"] = Value::Null; } b.save()?; }
    if b.devices().next().is_none() && b.v["room"]["on"] != true { return Ok(json!({ "ok": true })); }
    let n = settle(&b)?;
    if b.v["room"]["on"] == true && look()?.room.is_none() { let _ = room_start(&b); }
    guard(&b);
    Ok(json!({ "ok": true, "changed": n }))
}

/// Called once when the session starts. Without a setting kept it does nothing; with one, PipeWire may still be on its way.
pub fn resume() {
    let b = Book::open();
    if b.devices().next().is_none() && b.v["room"]["on"] != true { return; }
    std::thread::spawn(|| for _ in 0..10 { if begin().is_ok() { return } pause(3000) });
}

// ---- what the page reads

fn version(cmd: &str) -> String {
    let o = capture(Command::new(cmd).arg("--version"), Duration::from_secs(3)).map(|r| String::from_utf8_lossy(&r.1).into_owned()).unwrap_or_default();
    o.split(|c: char| !c.is_ascii_digit() && c != '.').find(|w| w.matches('.').count() == 2).unwrap_or("").into()
}
fn at_least(v: &str, least: [u32; 3]) -> bool {
    let n: Vec<u32> = v.split('.').map(|p| p.parse().unwrap_or(0)).collect();
    n.len() == 3 && n[..] >= least[..]
}
fn state() -> Result<Value, Fault> {
    let (b, l) = (Book::open(), look()?);
    let ledger = load(&ledger_at());
    let wp = version("wireplumber");
    let mut warnings = Vec::new();
    // Before 1.6.8 the volume of the device itself fell 30 dB with a filter in it; before 0.5.13 there are no such rules.
    let ready = at_least(&l.pipewire, [1, 6, 8]) && Path::new("/usr/share/wireplumber/scripts/node/filter-graph.lua").is_file();
    if !ready { warnings.push(json!({ "code": "old-pipewire" })); }
    let conf = rules_at();
    if std::fs::read_dir(conf.parent().unwrap_or(Path::new("/"))).into_iter().flatten().flatten().any(|e| e.path() != conf && read(&e.path().to_string_lossy()).lines().any(|x| !x.trim_start().starts_with('#') && x.contains("filter-graph.rules"))) { warnings.push(json!({ "code": "other-rules" })); }
    let one = |key: &str| {
        let d = &b.v["devices"][key];
        let left = (d["trial"]["until"].as_i64().unwrap_or(0) - now()).max(0);
        let using = if ledger["compare"][key] == true { "original" } else if left > 0 { "trial" } else if d["profile"].is_object() { "profile" } else { "none" };
        json!({ "profile": if left > 0 { &d["trial"]["profile"] } else { &d["profile"] }, "using": using, "trial": left, "undo": list(&d["past"]).len() })
    };
    let devices: Vec<Value> = l.nodes.iter().map(|n| {
        let mut o = json!({ "key": n.key, "id": n.id, "name": n.label, "role": if n.out { "output" } else { "input" }, "channels": n.channels, "rate": n.rate, "default": l.defaults[usize::from(!n.out)] == n.name, "active": n.running });
        for (k, v) in one(&n.key).as_object().into_iter().flatten() { o[k] = v.clone(); }
        o
    }).collect();
    let away: Vec<Value> = b.devices().filter(|(k, d)| d["profile"].is_object() && !l.nodes.iter().any(|n| n.key == **k)).map(|(k, d)| json!({ "key": k, "name": d["label"], "role": if k.ends_with(":out") { "output" } else { "input" }, "profile": d["profile"] })).collect();
    let programs: Vec<Value> = l.streams.iter().filter(|s| !s.deaf).map(|s| {
        let at = s.at.and_then(|a| l.nodes.iter().find(|n| n.id == a));
        let p = at.and_then(|n| b.current(&n.key));
        json!({ "id": s.id, "name": s.app, "role": if s.out { "playback" } else { "capture" }, "device": if s.at.is_some() && s.at == l.room { Some(ROOM) } else { at.map(|n| n.key.as_str()) }, "channels": s.channels, "treated": p.is_some_and(|p| s.out || !p.raw.contains(&s.app)) })
    }).collect();
    // A chain of filters that takes noise away, tied to a microphone that has it here too.
    for n in l.nodes.iter().filter(|n| !n.out && b.current(&n.key).is_some_and(|p| p.rest().is_some())) {
        if l.all.iter().any(|x| { let x = x.to_lowercase(); ["rnnoise", "deepfilter", "deep_filter", "denoise", "noise_cancel", "hushmic", "easyeffects_source"].iter().any(|w| x.contains(w)) }) { warnings.push(json!({ "code": "double-noise", "key": n.key })); }
    }
    let noise: Vec<&str> = ENGINES.iter().filter(|e| Path::new(e.file()).is_file()).map(|e| e.name()).collect();
    let r = &b.v["room"];
    let heads: Vec<Value> = heads().iter().map(|h| json!({ "id": h["id"], "name": h["name"] })).collect();
    Ok(json!({
        "ok": true,
        "engine": { "pipewire": l.pipewire, "wireplumber": wp, "ready": ready },
        "can": { "eq": ready, "limiter": ready, "noise": noise, "surround": !heads.is_empty() },
        "devices": devices, "away": away, "programs": programs,
        "surround": { "on": l.room.is_some(), "wanted": r["on"] == true, "id": l.room, "head": if r["head"].is_string() { r["head"].clone() } else { heads.first().map_or(Value::Null, |h| h["id"].clone()) }, "heads": heads, "to": r["to"],
            "boxes": BOXES.iter().zip(boxes(&r["boxes"])).map(|((n, _), (d, db))| json!({ "at": n, "degrees": d, "db": db })).collect::<Vec<_>>() },
        "warnings": warnings
    }))
}
/// What can be set on this device, and where one can start from.
fn things(key: &str, worn: bool) -> Result<Value, Fault> {
    let side = profile::side(key).ok_or("device")?;
    let mut o = controls::list(side, worn);
    o["ok"] = json!(true);
    o["scenes"] = json!(controls::scenes(side, worn));
    Ok(o)
}
fn check(v: &Value) -> Result<Value, Fault> {
    let (p, cuts) = profile::check(v, ears(v))?;
    let late = 256.0 / 48.0 + if p.rest().is_some() { engine().map_or(0.0, late) } else { 0.0 };
    let mut clean = p.json();
    if v["kind"].is_string() { clean["kind"] = v["kind"].clone(); }
    Ok(json!({ "ok": true, "profile": clean, "cuts": cuts, "curve": p.curve(96), "before": (p.before() * 100.0).round() / 100.0, "louder": (p.louder() * 100.0).round() / 100.0, "late": (late * 10.0).round() / 10.0, "press": p.press().map(|c| (0..=30).map(|i| f64::from(i) * 2.0 - 60.0).map(|x| json!([x, ((x + c.at(x)) * 100.0).round() / 100.0])).collect::<Vec<_>>()), "noise": if p.rest().is_some() { json!(engine().map(Engine::name)) } else { Value::Null } }))
}
/// How long the voice takes to pass, in ms.
fn late(e: Engine) -> f64 { match e { Engine::Rnnoise => 30.0, Engine::DeepFilter => 40.0 } }

/// A JSON from a file or, with `-`, from the input. A profile is small: what is not, is not one.
fn given(from: &str) -> Result<Value, Fault> {
    let mut t = Vec::new();
    if from == "-" { std::io::stdin().take(1 << 18).read_to_end(&mut t).map_err(|_| "read")?; } else { std::fs::File::open(from).map_err(|_| "read")?.take(1 << 18).read_to_end(&mut t).map_err(|_| "read")?; }
    serde_json::from_slice(&t).map_err(|_| "json")
}

pub fn run(args: &[String]) -> i32 {
    let a: Vec<&str> = args.iter().map(String::as_str).collect();
    let r = match a[..] {
        ["status"] => state(),
        ["controls", key] => things(key, false),
        ["controls", key, "--headphones"] => things(key, true),
        ["open", from] => given(from).and_then(|v| { let mut o = profile::check(&v, ears(&v))?.0.open()?.json(); o["kind"] = v["kind"].clone(); check(&o) }),
        ["check", from] => given(from).and_then(|v| check(&v)),
        ["apply", from] => given(from).and_then(|v| put_on(&v, None)),
        ["apply", from, "--back", s] => given(from).and_then(|v| put_on(&v, Some(s.parse::<i64>().unwrap_or(15).clamp(3, 120)))),
        ["keep", key] => confirm(key),
        ["undo", key] => undo(key),
        ["take", key] => take(key),
        ["swap", key, "original"] => swap(key, true),
        ["swap", key, "profile"] => swap(key, false),
        ["ask", ref rest @ ..] => crate::tuner::run(rest, given),
        ["again"] | ["again", _] => settle(&Book::open()).map(|n| json!({ "ok": true, "changed": n })),
        ["start"] => begin(),
        ["seven", "hearing", ref rest @ ..] => hearing(rest),
        ["seven", ref rest @ ..] => room(rest),
        ["watch"] => return watch(),
        ["back", key, token, s] => {
            // Leaves as soon as another try, or an answer, takes the place of this one.
            let mine = || Book::open().v["devices"][key]["trial"]["token"] == token;
            let mut left = s.parse::<u64>().unwrap_or(15).min(120);
            while left > 0 && mine() { pause(1000); left -= 1; }
            pause(300);
            if mine() { undo(key) } else { Ok(json!({ "ok": true })) }
        }
        _ => Err("usage"),
    };
    match r {
        Ok(v) => { emit(&v); 0 }
        Err(e) => {
            if e == "usage" { eprintln!("usage: audio status | controls <key> [--headphones] | check|open|apply <file|-> [--back s] | keep|undo|take <key> | swap <key> original|profile | again | seven on|off|adjust|hearing ... | start | watch"); }
            emit(&json!({ "ok": false, "error": e }));
            1
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn node(id: u64, props: Value) -> Value { json!({ "id": id, "type": "PipeWire:Interface:Node", "info": { "state": "running", "params": { "Format": [{ "channels": 2, "rate": 48000 }] }, "props": props } }) }

    #[test]
    fn what_is_plugged_in_is_read_without_its_number() {
        let l = read_dump(&json!([
            { "id": 0, "type": "PipeWire:Interface:Core", "info": { "version": "1.6.12" } },
            { "id": 40, "type": "PipeWire:Interface:Device", "info": { "props": { "device.bus": "usb", "device.vendor.id": "0x1234", "device.product.id": "0xabcd", "device.serial": "SN99887766", "device.description": "Good Phones SN99887766" }, "params": {} } },
            node(50, json!({ "media.class": "Audio/Sink", "node.name": "alsa_output.usb-Good_SN99887766-00.analog-stereo", "device.id": 40, "object.serial": 900 })),
            node(51, json!({ "media.class": "Audio/Sink", "node.name": "skerry.seven", "node.link-group": "filter-chain-1" })),
            node(60, json!({ "media.class": "Stream/Output/Audio", "node.name": "x", "application.name": "Game" })),
            node(61, json!({ "media.class": "Stream/Input/Audio", "node.name": "y", "application.name": "Meter", "stream.capture.sink": "true" })),
            { "id": 70, "type": "PipeWire:Interface:Link", "info": { "output-node-id": 60, "input-node-id": 51 } },
            { "id": 30, "type": "PipeWire:Interface:Metadata", "props": { "metadata.name": "default" }, "metadata": [{ "key": "default.audio.sink", "value": { "name": "alsa_output.usb-Good_SN99887766-00.analog-stereo" } }] }
        ]));
        assert_eq!(l.nodes.len(), 1);
        let n = &l.nodes[0];
        assert_eq!((n.key.as_str(), n.label.as_str(), n.out, n.channels, n.rate), ("usb:1234:abcd:out", "Good Phones", true, 2, 48000));
        assert_eq!((l.defaults[0].as_str(), l.room, l.pipewire.as_str()), (n.name.as_str(), Some(51), "1.6.12"));
        assert!(l.streams[0].at == l.room && !l.streams[0].deaf && l.streams[1].deaf);
        // What is not a list, or has other things in it, is an empty place and not a fall.
        for v in [json!(null), json!({}), json!([1, "x", { "type": 3 }, { "id": 1, "type": "PipeWire:Interface:Node" }])] { assert!(read_dump(&v).nodes.is_empty()); }
    }
    #[test]
    fn a_name_is_never_read_as_a_pattern() {
        assert_eq!(exactly("alsa_output.usb"), "\"alsa_output.usb\"");
        // These two start the patterns of WirePlumber.
        assert_eq!(exactly("~.*"), r#""~^\\~\\.\\*$""#);
        assert!(exactly("!x").starts_with("\"~^\\\\!"));
        assert_eq!(plain("a|b (c)"), r"a\|b \(c\)");
        let b = Book { v: json!({ "devices": { "usb:1:2:in": { "names": ["mic"], "profile": { "device": "usb:1:2:in", "raw": ["Rec|.*", "a\" } ] x"], "settings": [{ "type": "highpass", "hz": 80 }] } }, "usb:1:2:out": { "names": ["~all", "a\"b"], "profile": { "device": "usb:1:2:out", "settings": [{ "type": "eq", "bands": [{ "hz": 100, "db": 2 }] }] } } } }) };
        let r = rules(&b, &|_| 2);
        assert!(r.contains(r#"application.name = "!~^(Rec\\|\\.\\*|a\\\" \\} \\] x)$""#), "{r}");
        assert!(r.contains(r#"node.name = "a\"b""#) && r.contains(r#"node.name = "~^\\~all$""#));
        // Outside of what is between quotes, every bracket that opens is closed.
        let (mut depth, mut quoted, mut skip) = (0i32, false, false);
        for c in r.chars() {
            if skip { skip = false; continue; }
            match c { '\\' if quoted => skip = true, '"' => quoted = !quoted, '{' | '[' if !quoted => depth += 1, '}' | ']' if !quoted => depth -= 1, _ => {} }
            assert!(depth >= 0);
        }
        assert!(depth == 0 && !quoted);
    }
    #[test]
    fn each_box_stays_on_its_side() {
        let b = boxes(&json!([{ "at": "FL", "degrees": -90 }, { "at": "SR", "degrees": 20, "db": 40 }, { "at": "FC", "degrees": 90 }, { "at": "RL", "degrees": "x" }]));
        assert_eq!((b[0], b[7], b[2], b[4]), ((5.0, 0.0), (-5.0, 6.0), (0.0, 0.0), (145.0, 0.0)));
        assert_eq!(boxes(&Value::Null).map(|x| x.0), BOXES.map(|x| x.1));
    }
    #[test]
    fn versions_are_compared_by_number() {
        assert!(at_least("1.6.12", [1, 6, 8]) && at_least("2.0.0", [1, 6, 8]));
        for old in ["1.6.7", "1.4.20", "", "1.6"] { assert!(!at_least(old, [1, 6, 8]), "{old}"); }
    }
}
