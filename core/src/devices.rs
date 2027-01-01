// devices: what sound comes out of and goes into, for the page of the settings. It only reads.
//   (nothing)                        every device, the programs that play, what is plugged but not in use, and what was put away
//   try <node>   <channel> <layout>  a short soft note on one side only, as in: try NODE FL FL,FR
// The serial number of a device never leaves here: the page keeps its answers by the code of the product.
use crate::util::{capture, emit, read};
use serde_json::{Value, json};
use std::collections::HashMap;
use std::process::{Command, Stdio};
use std::time::Duration;

/// Where the files of the system are; the tests give a computer of their own.
fn at(path: &str) -> String {
    std::env::var("SKERRY_ROOT").unwrap_or_default() + path
}

/// A property as text, whichever way it was written.
fn text(v: &Value, key: &str) -> String {
    match &v[key] {
        Value::String(s) => s.trim().into(),
        Value::Number(n) => n.to_string(),
        Value::Bool(b) => b.to_string(),
        _ => String::new(),
    }
}
fn list(v: &Value) -> &[Value] {
    v.as_array().map_or(&[], Vec::as_slice)
}
fn hex(s: &str) -> Option<u32> {
    s.strip_prefix("0x").map_or_else(|| s.parse().ok(), |h| u32::from_str_radix(h, 16).ok()).filter(|n| *n > 0)
}

/// Everything known about one end of the sound before anybody is asked.
#[derive(Default, Clone)]
struct Clues { out: bool, link: String, form: String, port: String, name: String, most: u64, says: Vec<u16>, both: bool, portable: bool }

/// Whole words only: "mic" is not in "microsoft".
fn said(name: &str, words: &[&str]) -> bool {
    let name = format!(" {} ", name.to_lowercase().chars().map(|c| if c.is_alphanumeric() { c } else { ' ' }).collect::<String>());
    words.iter().any(|w| name.contains(&format!(" {w} ")) || name.contains(&format!(" {w}s ")))
}

/// What it is, and whether that is certain. When it is not, the page asks.
fn kind(c: &Clues) -> (&'static str, bool) {
    let headset = said(&c.name, &["headset", "hands free", "handsfree"]);
    match c.form.as_str() {
        "headset" | "hands-free" | "handset" => return ("headset", true),
        "headphone" => return ("headphones", true),
        "speaker" | "portable" | "hifi" | "car" => return ("speaker", true),
        "tv" => return ("monitor", true),
        "webcam" if !c.out => return ("camera", true),
        "microphone" if !c.out => return ("mic", true),
        // The jack of a desk microphone, to hear oneself.
        "microphone" => return ("headphones", false),
        _ => {}
    }
    let inner = c.link == "inner";
    match c.port.as_str() {
        "hdmi" if said(&c.name, &["soundbar", "sound bar", "speaker"]) => return ("speaker", true),
        "hdmi" if said(&c.name, &["avr", "receiver", "denon", "marantz", "onkyo", "yamaha", "pioneer"]) => return ("receiver", true),
        "hdmi" => return if c.most >= 6 { ("receiver", false) } else { ("monitor", true) },
        "headset" | "headset-mic" | "handsfree" => return ("headset", true),
        "headphones" => return ("headphones", true),
        "spdif" if inner => return ("receiver", false),
        "speaker" if inner => return (if c.portable { "laptop" } else { "speaker" }, true),
        "line" if inner => return ("speaker", false),
        _ => {}
    }
    // What the device itself declares over USB. A plain "speaker" there means nothing: headsets say it too.
    if headset || c.says.iter().any(|t| (0x0402..=0x0404).contains(t)) {
        return ("headset", true);
    }
    if c.out && c.says.contains(&0x0302) {
        return ("headphones", true);
    }
    if !c.out && said(&c.name, &["webcam", "camera", "cam", "facecam"]) {
        return ("camera", true);
    }
    if c.out && said(&c.name, &["headphone", "earphone", "earbud", "bud", "airpod", "fone", "auricular", "auriculare", "kopfhörer"]) { // pt
        return ("headphones", true);
    }
    if c.out && said(&c.name, &["speaker", "soundbar", "subwoofer", "monitor speaker", "caixa de som", "altavoz", "lautsprecher"]) { // pt
        return ("speaker", true);
    }
    if !c.out && said(&c.name, &["mic", "microphone", "microfone", "micrófono", "mikrofon"]) && !inner { // pt
        return ("mic", true);
    }
    match c.link.as_str() {
        "inner" if c.portable => ("laptop", true),
        "inner" => (if c.out { "speaker" } else { "mic" }, false),
        "bluetooth" => (if c.out && !c.both { "headphones" } else { "headset" }, false),
        // It hears one mouth and speaks to two ears.
        "usb" if c.both => ("headset", false),
        "usb" if !c.out => ("mic", false),
        "usb" if c.most >= 6 => ("receiver", false),
        "usb" => ("other", false),
        _ => ("other", true),
    }
}

/// What every USB sound device declares its ends to be: 0x0302 headphones, 0x0402 headset...
fn declared(bytes: &[u8]) -> Vec<u16> {
    let (mut i, mut face, mut all) = (0, (0, 0), Vec::new());
    while i + 2 <= bytes.len() && bytes[i] >= 2 {
        let d = &bytes[i..bytes.len().min(i + bytes[i] as usize)];
        if d[1] == 4 && d.len() > 6 {
            face = (d[5], d[6]);
        } else if d[1] == 0x24 && face == (1, 1) && d.len() > 5 && (d[2] == 2 || d[2] == 3) {
            let t = u16::from_le_bytes([d[4], d[5]]);
            if t != 0x0101 {
                all.push(t);
            }
        }
        i += bytes[i] as usize;
    }
    all
}
fn ports_of_usb() -> HashMap<String, Vec<u16>> {
    std::fs::read_dir(at("/sys/bus/usb/devices")).into_iter().flatten().flatten().filter_map(|e| {
        let dir = e.path().to_string_lossy().into_owned();
        let (v, p) = (read(&format!("{dir}/idVendor")), read(&format!("{dir}/idProduct")));
        if v.is_empty() {
            return None;
        }
        Some((format!("{}:{}", v.trim(), p.trim()), declared(&std::fs::read(format!("{dir}/descriptors")).unwrap_or_default())))
    }).collect()
}

/// The keys and values that a route carries, one after the other.
fn told(route: &Value, key: &str) -> String {
    let all = list(&route["info"]);
    all.iter().skip(1).step_by(2).position(|k| k == key).and_then(|i| all.get(2 + 2 * i)).and_then(Value::as_str).unwrap_or_default().trim().into()
}

struct Card<'a> { id: u64, props: &'a Value, params: &'a Value }
impl Card<'_> {
    fn profile(&self) -> &Value {
        &self.params["Profile"][0]
    }
    /// Whether what the card is set to has this end.
    fn has(&self, class: &str) -> bool {
        list(&self.profile()["classes"]).iter().any(|c| c[0] == class && c[1].as_u64() > Some(0))
    }
    /// The best way to have a port in use.
    fn best(&self, wanted: &[Value]) -> Option<&Value> {
        list(&self.params["EnumProfile"]).iter().filter(|p| wanted.contains(&p["index"]) && p["available"] != "no" && p["name"] != "off" && p["name"] != "pro-audio").max_by_key(|p| p["priority"].as_u64())
    }
    fn link(&self) -> String {
        link(self.props)
    }
    fn code(&self) -> String {
        match (hex(&text(self.props, "device.vendor.id")), hex(&text(self.props, "device.product.id"))) {
            (Some(v), Some(p)) => format!("{v:04x}:{p:04x}"),
            _ => String::new(),
        }
    }
    fn number(&self) -> String {
        ["api.alsa.card", "alsa.card"].iter().map(|k| text(self.props, k)).find(|s| !s.is_empty()).unwrap_or_else(|| text(self.props, "api.alsa.path").trim_start_matches("hw:").into())
    }
    fn label(&self) -> String {
        clean(&["device.nick", "device.description"].map(|k| text(self.props, k)), &text(self.props, "device.serial"))
    }
}

fn link(p: &Value) -> String {
    let (bus, api) = (text(p, "device.bus"), text(p, "device.api"));
    if bus == "usb" { "usb" } else if bus == "bluetooth" || api.starts_with("bluez") { "bluetooth" } else if ["pci", "isa", "platform", "soc"].contains(&bus.as_str()) || api == "alsa" { "inner" } else { "virtual" }.into()
}

/// The first name that says something, without the number that belongs to one person's device.
fn clean(names: &[String], serial: &str) -> String {
    names.iter().map(|n| if serial.len() > 3 { n.replace(serial, "") } else { n.clone() }).map(|n| n.split_whitespace().collect::<Vec<_>>().join(" ")).find(|n| !n.is_empty()).unwrap_or_default()
}

/// ["FL","FR"], "FL,FR" and "[ FL, FR ]" are the same thing.
fn places(v: &Value) -> Vec<String> {
    match v {
        Value::Array(a) => a.iter().filter_map(Value::as_str).map(Into::into).collect(),
        Value::String(s) => s.split(|c: char| !c.is_alphanumeric()).filter(|w| !w.is_empty()).map(Into::into).collect(),
        _ => Vec::new(),
    }
}

/// How the card itself is running, when it is. The lines of a closed one say so and nothing more.
fn running(card: &str, device: &str, out: bool) -> (u64, String, u64) {
    let all = if card.is_empty() || device.is_empty() { String::new() } else { read(&at(&format!("/proc/asound/card{card}/pcm{device}{}/sub0/hw_params", if out { 'p' } else { 'c' }))) };
    let of = |k: &str| all.lines().find_map(|l| l.strip_prefix(k)).map(|v| v.trim().split(' ').next().unwrap_or("").to_string()).unwrap_or_default();
    (of("rate:").parse().unwrap_or(0), of("format:"), of("channels:").parse().unwrap_or(0))
}

/// S16_LE, S24_3LE, F32P: only the number matters to a person.
fn bits(format: &str) -> u64 {
    format.trim_start_matches(|c: char| !c.is_ascii_digit()).chars().take_while(char::is_ascii_digit).collect::<String>().parse().unwrap_or(0)
}

fn survey(dump: &Value, usb: &HashMap<String, Vec<u16>>, asound: &str, portable: bool) -> Value {
    let of = |kind: &str| -> Vec<(u64, &Value)> { list(dump).iter().filter(|o| o["type"].as_str().is_some_and(|t| t.ends_with(kind))).filter_map(|o| Some((o["id"].as_u64()?, &o["info"]))).collect() };
    let nodes = of(":Node");
    let class = |i: &Value| text(&i["props"], "media.class");
    let cards: Vec<Card> = of(":Device").into_iter().filter(|(_, i)| class(i) == "Audio/Device").map(|(id, i)| Card { id, props: &i["props"], params: &i["params"] }).collect();
    let ends: Vec<(u64, &Value, bool)> = nodes.iter().filter(|(_, i)| class(i).starts_with("Audio/")).map(|(id, i)| (*id, *i, class(i) == "Audio/Sink")).collect();
    let links: Vec<(u64, u64)> = of(":Link").iter().filter_map(|(_, i)| Some((i["output-node-id"].as_u64()?, i["input-node-id"].as_u64()?))).collect();
    let name = |id: u64| nodes.iter().find(|(n, _)| *n == id).map(|(_, i)| text(&i["props"], "node.name")).unwrap_or_default();

    // The device under a virtual one: the other half of the same filter says where it is tied.
    let under = |info: &Value, out: bool| -> Option<u64> {
        let group = text(&info["props"], "node.link-group");
        if group.is_empty() {
            return None;
        }
        let (id, half) = nodes.iter().find(|(_, i)| text(&i["props"], "node.link-group") == group && class(i).starts_with("Stream/"))?;
        let tied = links.iter().find_map(|(a, b)| if out && a == id { Some(*b) } else if !out && b == id { Some(*a) } else { None });
        let named = ["target.object", "node.target"].map(|k| text(&half["props"], k));
        tied.or_else(|| ends.iter().find(|(_, i, _)| { let p = &i["props"]; named.iter().any(|n| !n.is_empty() && (*n == text(p, "node.name") || *n == text(p, "object.serial"))) }).map(|e| e.0)).filter(|r| ends.iter().any(|e| e.0 == *r))
    };

    let describe = |id: u64, info: &Value, out: bool| -> Value {
        let p = &info["props"];
        let card = cards.iter().find(|c| c.id.to_string() == text(p, "device.id"));
        let of = |k: &str| Some(text(p, k)).filter(|s| !s.is_empty()).or_else(|| card.map(|c| text(c.props, k))).unwrap_or_default();
        let part = text(p, "card.profile.device");
        let route = card.and_then(|c| list(&c.params["Route"]).iter().find(|r| text(r, "device") == part && (r["direction"] == "Output") == out));
        let link = card.map_or_else(|| link(p), Card::link);
        let port = route.map(|r| told(r, "port.type")).unwrap_or_default();
        let (serial, screen) = (of("device.serial"), route.map(|r| told(r, "device.product.name")).unwrap_or_default());
        let nick = clean(&[text(p, "node.nick"), of("device.nick"), text(p, "node.description"), of("device.description")], &serial);
        let label = if port == "hdmi" && !screen.is_empty() { screen.clone() } else { nick.clone() };
        let code = card.map(Card::code).filter(|c| !c.is_empty()).or_else(|| Some(format!("{:04x}:{:04x}", hex(&of("device.vendor.id"))?, hex(&of("device.product.id"))?))).unwrap_or_default();
        // The channels of the port that counts: what the screen or the amplifier at the other end takes.
        let most = route.and_then(|r| told(r, "audio.channels.detected").parse().ok()).unwrap_or(places(&p["audio.position"]).len() as u64);
        // The same thing seen from the other end: one card, or the same product where there is no card.
        let kin = |i: &Value| if card.is_some() { text(&i["props"], "device.id") == text(p, "device.id") } else { !code.is_empty() && text(&i["props"], "device.product.id") == of("device.product.id") };
        let both = match link.as_str() {
            "usb" => places(&p["audio.position"]).len() <= 2 && ends.iter().any(|(_, i, s)| *s != out && kin(i)) && ends.iter().any(|(_, i, s)| !*s && kin(i) && places(&i["props"]["audio.position"]).len() == 1),
            "bluetooth" => ends.iter().any(|(_, i, s)| *s != out && kin(i)),
            _ => false,
        };
        let form = Some(of("device.form-factor")).filter(|f| !f.is_empty()).unwrap_or_else(|| of("api.bluez5.icon").trim_start_matches("audio-").replace("headphones", "headphone").replace("card", ""));
        let clues = Clues { out, link: link.clone(), form, port: port.clone(), name: [&nick, &label, &of("device.description"), &of("device.product.name")].map(String::as_str).join(" "), most, says: usb.get(&code).cloned().unwrap_or_default(), both, portable };
        let (what, sure) = kind(&clues);
        let format = &info["params"]["Format"][0];
        let (rate, shape, width) = running(&of("api.alsa.pcm.card"), &text(p, "alsa.device"), out);
        let channels = [&format["position"], &p["audio.position"]].map(places).into_iter().find(|c| !c.is_empty()).unwrap_or_default();
        let ours = link != "virtual";
        // On a screen the name is what tells one from the other; over Bluetooth the address would be the person's.
        let key = match link.as_str() {
            _ if port == "hdmi" => format!("hdmi:{label}"),
            "usb" | "bluetooth" if !code.is_empty() => format!("{link}:{code}"),
            "inner" => format!("inner:{code}:{port}"),
            _ => format!("{link}:{label}"),
        };
        json!({
            "id": id, "serial": text(p, "object.serial"), "name": text(p, "node.name"), "way": if out { "out" } else { "in" },
            // The chip inside the computer has a name that says nothing to anybody.
            "label": if link == "inner" && port != "hdmi" { String::new() } else { label }, "chip": nick, "maker": Some(of("device.vendor.name")).filter(|m| m.chars().any(char::is_alphabetic)).unwrap_or_default(),
            // A jack with nothing in it.
            "awake": info["state"] == "running",
            "there": route.is_none_or(|r| r["available"] != "no"),
            "kind": what, "sure": sure, "key": key, "code": if link == "usb" { code } else { String::new() }, "link": link, "port": port,
            "rate": if rate > 0 { rate } else if ours { format["rate"].as_u64().unwrap_or(0) } else { format["rate"].as_u64().or_else(|| text(p, "audio.rate").parse().ok()).unwrap_or(0) },
            "bits": if shape.is_empty() { if ours { bits(&text(format, "format")) } else { 0 } } else { bits(&shape) },
            "channels": if channels.is_empty() && width > 0 { vec!["MONO".to_string(); width as usize] } else { channels },
            "under": Value::Null
        })
    };
    let mut all: Vec<Value> = ends.iter().map(|(id, i, out)| describe(*id, i, *out)).collect();
    for i in 0..all.len() {
        let Some(real) = under(ends[i].1, ends[i].2).and_then(|r| ends.iter().position(|e| e.0 == r)).filter(|r| *r != i) else { continue };
        let real = all[real].clone();
        for k in ["kind", "sure", "key", "code", "port", "link", "maker"] {
            all[i][k] = real[k].clone();
        }
        all[i]["under"] = real["name"].clone();
        if all[i]["channels"].as_array().is_some_and(Vec::is_empty) {
            all[i]["channels"] = real["channels"].clone();
        }
    }

    // Where each program is heard, and whether somebody chose that for it.
    let chosen: HashMap<u64, String> = list(dump).iter().filter(|o| o["props"]["metadata.name"] == "default").flat_map(|o| list(&o["metadata"])).filter(|m| m["key"] == "target.object" || m["key"] == "target.node")
        .filter_map(|m| Some((m["subject"].as_u64()?, text(m, "value")))).filter(|(_, v)| !v.is_empty() && v != "-1").collect();
    let streams: Vec<Value> = nodes.iter().filter(|(_, i)| class(i).starts_with("Stream/")).map(|(id, i)| {
        let out = class(i) == "Stream/Output/Audio";
        let tied = links.iter().find_map(|(a, b)| if out && a == id { Some(*b) } else if !out && b == id { Some(*a) } else { None });
        json!({ "id": id, "at": tied.map(name).unwrap_or_default(), "chosen": chosen.contains_key(id) })
    }).collect();

    // Plugged and ready, but the card is set to another port: only one plays at a time.
    let mut spare = Vec::new();
    let mut away = Vec::new();
    for c in &cards {
        let (now, set) = (&c.profile()["index"], text(c.profile(), "name"));
        if set == "pro-audio" {
            continue;
        }
        for r in list(&c.params["EnumRoute"]).iter().filter(|r| r["direction"] == "Output" && r["available"] == "yes" && !list(&r["profiles"]).contains(now)) {
            let Some(p) = c.best(list(&r["profiles"])) else { continue };
            let screen = told(r, "device.product.name");
            let port = told(r, "port.type");
            let clues = Clues { out: true, link: c.link(), port: port.clone(), name: format!("{} {screen}", c.label()), most: told(r, "audio.channels.detected").parse().unwrap_or(0), portable, ..Clues::default() };
            let label = if screen.is_empty() { text(r, "description") } else { screen };
            spare.push(json!({ "label": label, "kind": kind(&clues).0, "key": if port == "hdmi" { format!("hdmi:{label}") } else { format!("{}:{}", c.link(), c.code()) }, "link": c.link(), "port": port, "card": c.id, "profile": p["index"] }));
        }
        let missing = |class: &str| c.has(class) && !ends.iter().any(|(_, i, out)| text(&i["props"], "device.id") == c.id.to_string() && *out == (class == "Audio/Sink"));
        if set == "off" {
            let every: Vec<Value> = list(&c.params["EnumProfile"]).iter().map(|p| p["index"].clone()).collect();
            away.push(json!({ "label": c.label(), "link": c.link(), "why": "off", "way": "", "card": c.id, "profile": c.best(&every).map(|p| p["index"].clone()) }));
        } else {
            for (class, way) in [("Audio/Sink", "out"), ("Audio/Source", "in")] {
                if missing(class) {
                    away.push(json!({ "label": c.label(), "link": c.link(), "why": "rule", "way": way }));
                }
            }
        }
    }
    // The kernel knows of cards that never came to the sound server: a rule put them away.
    let mut lines = asound.lines();
    while let Some(l) = lines.next() {
        let Some((n, rest)) = l.trim_start().split_once(" [") else { continue };
        lines.next();
        if n.parse::<u32>().is_err() || cards.iter().any(|c| c.number() == n) {
            continue;
        }
        let (driver, label) = rest.split_once("]: ").and_then(|(_, r)| r.split_once(" - ")).unwrap_or(("", rest));
        away.push(json!({ "label": label.trim(), "link": if driver == "USB-Audio" { "usb" } else { "inner" }, "why": "rule", "way": "" }));
    }
    json!({ "ends": all, "streams": streams, "spare": spare, "away": away })
}

const RATE: u32 = 48000;

/// Two soft notes, one after the other, on a single channel; the low one is what a subwoofer can say.
fn note(which: usize, channels: usize, deep: bool) -> Vec<u8> {
    let long = RATE as usize * 11 / 10;
    let tone = |t: f32, start: f32, hz: f32| {
        let t = t - start;
        if t < 0.0 { 0.0 } else { (t * hz * std::f32::consts::TAU).sin() * (-t * 5.5).exp() * (t / 0.006).min(1.0) }
    };
    let mut all = Vec::with_capacity(long * channels * 2);
    for i in 0..long {
        let t = i as f32 / RATE as f32;
        let end = ((long - i) as f32 / (RATE as f32 * 0.05)).min(1.0);
        let v = if deep { tone(t, 0.0, 55.0) + tone(t, 0.32, 70.0) } else { tone(t, 0.0, 523.25) + 0.25 * tone(t, 0.0, 1046.5) + tone(t, 0.18, 783.99) + 0.2 * tone(t, 0.18, 1567.98) };
        for c in 0..channels {
            all.extend(((if c == which { v * end * 0.16 } else { 0.0 } * 32767.0) as i16).to_le_bytes());
        }
    }
    all
}

fn try_side(node: &str, side: &str, layout: &str) -> i32 {
    use std::io::Write;
    let all: Vec<&str> = layout.split(',').filter(|c| !c.is_empty()).collect();
    let Some(which) = all.iter().position(|c| *c == side) else { return 1 };
    let child = Command::new("pw-play").args(["--raw", "--format=s16", "--media-role=Test", &format!("--rate={RATE}"), &format!("--channels={}", all.len()), &format!("--channel-map={}", all.join(",")), &format!("--target={node}")])
        // Neither the volume nor the output of an earlier test come back with this one.
        .args(["-P", "{ media.name = test node.name = skerry-test node.description = test state.restore-props = false state.restore-target = false stream.dont-remix = true node.dont-move = true }", "-"])
        .stdin(Stdio::piped()).stdout(Stdio::null()).spawn();
    let Ok(mut child) = child else { return 1 };
    let sent = child.stdin.take().is_some_and(|mut i| i.write_all(&note(which, all.len(), side == "LFE")).is_ok());
    if child.wait().is_ok_and(|s| s.success()) && sent { 0 } else { 1 }
}

pub fn run(args: &[String]) -> i32 {
    match args {
        [] => {
            let Some((true, dump, _)) = capture(&mut Command::new("pw-dump"), Duration::from_secs(4)) else { return 1 };
            let Ok(dump) = serde_json::from_slice(&dump) else { return 1 };
            let case: u32 = read(&at("/sys/class/dmi/id/chassis_type")).trim().parse().unwrap_or(0);
            emit(&survey(&dump, &ports_of_usb(), &read(&at("/proc/asound/cards")), [8, 9, 10, 14, 30, 31, 32].contains(&case)));
            0
        }
        [what, node, side, layout] if what == "try" => try_side(node, side, layout),
        _ => {
            eprintln!("usage: devices | devices try <node> <channel> <channels>");
            2
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn clues(out: bool, link: &str, name: &str) -> Clues {
        Clues { out, link: link.into(), name: name.into(), ..Clues::default() }
    }
    fn node(id: u64, class: &str, props: Value) -> Value {
        let mut p = json!({ "media.class": class, "object.serial": id });
        p.as_object_mut().unwrap().extend(props.as_object().unwrap().clone());
        json!({ "id": id, "type": "PipeWire:Interface:Node", "info": { "props": p, "params": {} } })
    }
    fn see(objects: Vec<Value>) -> Value {
        survey(&Value::Array(objects), &HashMap::new(), "", false)
    }

    #[test]
    fn every_kind_of_device() {
        let k = |c: &Clues| kind(c);
        let form = |f: &str, out| Clues { form: f.into(), ..clues(out, "usb", "") };
        assert_eq!(k(&form("headset", true)), ("headset", true));
        assert_eq!(k(&form("headphone", true)), ("headphones", true));
        assert_eq!(k(&form("microphone", false)), ("mic", true));
        assert_eq!(k(&form("microphone", true)), ("headphones", false));
        assert_eq!(k(&form("webcam", false)), ("camera", true));
        let port = |p: &str, link: &str, out| Clues { port: p.into(), ..clues(out, link, "") };
        assert_eq!(k(&port("headphones", "inner", true)), ("headphones", true));
        assert_eq!(k(&port("headset-mic", "inner", false)), ("headset", true));
        assert_eq!(k(&port("speaker", "inner", true)), ("speaker", true));
        assert_eq!(k(&Clues { portable: true, ..port("speaker", "inner", true) }), ("laptop", true));
        assert_eq!(k(&Clues { portable: true, ..port("mic", "inner", false) }), ("laptop", true));
        assert_eq!(k(&port("mic", "inner", false)), ("mic", false));
        assert_eq!(k(&port("hdmi", "inner", true)), ("monitor", true));
        assert_eq!(k(&Clues { most: 8, ..port("hdmi", "inner", true) }), ("receiver", false));
        assert_eq!(k(&Clues { name: "DENON-AVR".into(), ..port("hdmi", "inner", true) }), ("receiver", true));
        assert_eq!(k(&Clues { name: "Living Soundbar".into(), most: 6, ..port("hdmi", "inner", true) }), ("speaker", true));
        // A headset that says it is a speaker: one mouth and two ears, and the page asks.
        assert_eq!(k(&Clues { both: true, says: vec![0x0201, 0x0301], ..clues(true, "usb", "XY-12S") }), ("headset", false));
        assert_eq!(k(&Clues { says: vec![0x0402], ..clues(true, "usb", "XY") }), ("headset", true));
        assert_eq!(k(&Clues { says: vec![0x0302], ..clues(true, "usb", "XY") }), ("headphones", true));
        assert_eq!(k(&clues(true, "usb", "Gaming Headset 7.1")), ("headset", true));
        assert_eq!(k(&clues(true, "bluetooth", "Someone's Buds")), ("headphones", true));
        assert_eq!(k(&clues(false, "usb", "HD Webcam C1")), ("camera", true));
        assert_eq!(k(&clues(true, "usb", "Fone de ouvido")), ("headphones", true)); // pt
        // Neither a name nor a hint: never "unsupported", only a question.
        assert_eq!(k(&clues(true, "usb", "")), ("other", false));
        assert_eq!(k(&clues(false, "usb", "")), ("mic", false));
        assert_eq!(k(&Clues { most: 8, ..clues(true, "usb", "") }), ("receiver", false));
        assert_eq!(k(&clues(true, "usb", "Microsoft LifeChat")), ("other", false));
        assert_eq!(k(&clues(true, "virtual", "")), ("other", true));
    }

    #[test]
    fn descriptors_of_usb() {
        // An interface of audio control with a microphone (0x0201), the stream itself (0x0101) and a headset (0x0402).
        let b = [9, 4, 0, 0, 0, 1, 1, 0, 0, 12, 0x24, 2, 1, 1, 2, 0, 1, 0, 0, 0, 0, 9, 0x24, 3, 2, 1, 1, 0, 1, 0, 9, 0x24, 3, 3, 2, 4, 0, 1, 0, 0];
        assert_eq!(declared(&b), [0x0201, 0x0402]);
        assert!(declared(&[9, 4]).is_empty() && declared(&[0, 0, 0]).is_empty() && declared(&[]).is_empty());
    }

    #[test]
    fn the_serial_stays_here() {
        let dev = json!({ "id": 7, "type": "PipeWire:Interface:Device", "info": { "props": { "media.class": "Audio/Device", "device.api": "alsa", "device.bus": "usb", "device.vendor.id": "0x1b1c", "device.product.id": "0x0a51", "device.serial": "SN99887766", "device.nick": "Thing SN99887766", "api.alsa.path": "hw:2" }, "params": {
            "Profile": [{ "index": 1, "name": "output:analog-stereo+input:mono", "classes": [2, ["Audio/Sink", 1, "card.profile.devices", [3]], ["Audio/Source", 1, "card.profile.devices", [2]]] }] } } });
        let v = see(vec![dev, node(1, "Audio/Sink", json!({ "node.name": "alsa_output.usb-Thing_SN99887766-00", "node.nick": "Thing SN99887766", "device.id": 7, "device.api": "alsa", "audio.position": "[ FL, FR ]" })),
            node(2, "Audio/Source", json!({ "node.name": "alsa_input.usb-Thing_SN99887766-00", "device.id": 7, "device.api": "alsa", "audio.position": "[ MONO ]" }))]);
        let e = &v["ends"][0];
        assert_eq!((e["label"].as_str(), e["key"].as_str(), e["kind"].as_str(), e["sure"].as_bool()), (Some("Thing"), Some("usb:1b1c:0a51"), Some("headset"), Some(false)));
        assert_eq!(v["ends"][1]["kind"], "headset");
        // Only the name of the node, which is how the sound server calls it, still has the number; the page does not show it.
        assert_eq!(v.to_string().matches("SN99887766").count(), 2);
    }

    #[test]
    fn a_filter_shows_the_device_under_it() {
        let v = see(vec![
            node(1, "Audio/Source", json!({ "node.name": "real", "node.nick": "Desk Mic", "device.bus": "usb", "device.vendor.id": "0x0001", "device.product.id": "0x0002", "device.form-factor": "microphone" })),
            node(2, "Audio/Source", json!({ "node.name": "clean", "node.description": "Desk Mic, clean", "node.link-group": "g" })),
            node(3, "Stream/Input/Audio", json!({ "node.name": "half", "node.link-group": "g", "target.object": "real" })),
        ]);
        assert_eq!((v["ends"][1]["under"].as_str(), v["ends"][1]["kind"].as_str(), v["ends"][1]["key"].as_str(), v["ends"][1]["label"].as_str()), (Some("real"), Some("mic"), Some("usb:0001:0002"), Some("Desk Mic, clean")));
    }

    #[test]
    fn what_is_plugged_and_what_was_put_away() {
        let route = |i: u64, name: &str, there: &str, p: u64| json!({ "index": i, "direction": "Output", "available": there, "profiles": [p], "info": [4, "port.type", "hdmi", "device.product.name", name] });
        let card = json!({ "id": 7, "type": "PipeWire:Interface:Device", "info": { "props": { "media.class": "Audio/Device", "device.api": "alsa", "device.bus": "pci", "api.alsa.path": "hw:1", "device.nick": "Card" }, "params": {
            "Profile": [{ "index": 1, "name": "output:hdmi-stereo", "classes": [1, ["Audio/Sink", 1, "card.profile.devices", [4]]] }],
            "EnumProfile": [{ "index": 1, "name": "output:hdmi-stereo", "priority": 5900 }, { "index": 2, "name": "output:hdmi-stereo-extra1", "priority": 5700, "available": "yes" }, { "index": 9, "name": "pro-audio", "priority": 1 }],
            "EnumRoute": [route(0, "First", "yes", 1), route(1, "Second", "yes", 2), route(2, "Third", "no", 3)] } } });
        let cards = " 0 [PCH            ]: HDA-Intel - HDA Intel PCH\n                      HDA Intel PCH at 0x1 irq 1\n 1 [Card           ]: HDA-Intel - Card\n                      Card at 0x2 irq 2\n";
        let v = survey(&json!([card, node(1, "Audio/Sink", json!({ "node.name": "a", "device.id": 7, "device.api": "alsa" }))]), &HashMap::new(), cards, false);
        assert_eq!(v["spare"], json!([{ "label": "Second", "kind": "monitor", "key": "hdmi:Second", "link": "inner", "port": "hdmi", "card": 7, "profile": 2 }]));
        assert_eq!(v["away"], json!([{ "label": "HDA Intel PCH", "link": "inner", "why": "rule", "way": "" }]));
    }

    #[test]
    fn a_note_is_heard_on_one_side_only() {
        let b = note(1, 2, false);
        let s: Vec<i16> = b.chunks(2).map(|c| i16::from_le_bytes([c[0], c[1]])).collect();
        assert!(s.iter().step_by(2).all(|v| *v == 0));
        let top = s.iter().skip(1).step_by(2).map(|v| v.unsigned_abs()).max().unwrap();
        assert!(top > 3000 && top < 13000, "{top}");
    }

    #[test]
    fn nothing_there_is_an_answer_too() {
        assert_eq!(see(vec![]), json!({ "ends": [], "streams": [], "spare": [], "away": [] }));
        let v = see(vec![node(1, "Audio/Sink", json!({ "node.name": "x", "audio.position": "[ FL FR FC LFE RL RR SL SR ]" })), json!({ "id": 2, "type": "PipeWire:Interface:Node", "info": null })]);
        assert_eq!((v["ends"][0]["label"].as_str(), v["ends"][0]["channels"].as_array().map(Vec::len)), (Some(""), Some(8)));
    }
}
