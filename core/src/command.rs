// The `skerry` command: turns the islands on and off, changes the wallpaper, the accent, the screens' colours, the window
// organizer. Talks straight to Hyprland's and the wallpaper player's sockets; what belongs to Omarchy is still called.
// Err(code) ends the command with that code, as a failed line used to.
use crate::level;
use crate::util::{capture, home, hypr, save};
use serde_json::{Value, json};
use std::io::{IsTerminal, Read, Write};
use std::os::unix::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::time::{Duration, Instant};

type Go = Result<(), i32>;

macro_rules! say { ($($t:tt)*) => { let _ = writeln!(std::io::stdout(), $($t)*); } }

fn var(name: &str, or: &str) -> String {
    std::env::var(name).ok().filter(|s| !s.is_empty()).unwrap_or_else(|| format!("{}/{or}", home()))
}
fn cfg() -> String {
    format!("{}/omarchy", var("XDG_CONFIG_HOME", ".config"))
}
fn runtime() -> String {
    std::env::var("XDG_RUNTIME_DIR").unwrap_or_default()
}
fn current() -> String {
    format!("{}/.local/state/omarchy/current", home())
}
fn text(path: &str) -> String {
    std::fs::read(path).map(|b| String::from_utf8_lossy(&b).into_owned()).unwrap_or_default()
}
fn filled(path: &str) -> bool {
    std::fs::metadata(path).is_ok_and(|m| m.len() > 0)
}
fn is_file(path: &str) -> bool {
    !path.is_empty() && Path::new(path).is_file()
}
fn data(path: &str) -> Option<Value> {
    serde_json::from_slice(&std::fs::read(path).ok()?).ok()
}
fn put(path: &str, content: &str) -> Go {
    save(Path::new(path), content.as_bytes(), ".new").map_err(|e| {
        eprintln!("skerry: {path}: {e}");
        1
    })
}
fn real(path: &str) -> String {
    std::fs::canonicalize(path).map_or_else(|_| path.to_string(), |p| p.to_string_lossy().into_owned())
}
fn truthy(v: &Value) -> bool {
    !matches!(v, Value::Null | Value::Bool(false))
}
fn wait(ms: u64) {
    std::thread::sleep(Duration::from_millis(ms));
}

/// Runs a program in view and stops here when it fails.
fn call(name: &str, args: &[&str]) -> Go {
    match Command::new(name).args(args).status() {
        Ok(s) if s.success() => Ok(()),
        Ok(s) => Err(s.code().unwrap_or(1)),
        Err(e) => {
            eprintln!("skerry: {name}: {e}");
            Err(127)
        }
    }
}
fn quiet(name: &str, args: &[&str]) -> Go {
    let s = Command::new(name).args(args).stdout(Stdio::null()).stderr(Stdio::null()).status();
    s.map_err(|_| 127).and_then(|s| if s.success() { Ok(()) } else { Err(s.code().unwrap_or(1)) })
}
fn told(name: &str, args: &[&str]) -> Result<String, i32> {
    let o = Command::new(name).args(args).stderr(Stdio::inherit()).output().map_err(|_| 127)?;
    if !o.status.success() {
        return Err(o.status.code().unwrap_or(1));
    }
    Ok(String::from_utf8_lossy(&o.stdout).trim_end_matches('\n').to_string())
}
/// Becomes another program.
fn become_(name: &str, args: &[&str]) -> Go {
    let e = Command::new(name).args(args).exec();
    eprintln!("skerry: {name}: {e}");
    Err(127)
}

/// Same answers and codes as hyprctl.
fn hy(request: &str) -> Result<String, i32> {
    if std::env::var("HYPRLAND_INSTANCE_SIGNATURE").is_err() {
        eprintln!("HYPRLAND_INSTANCE_SIGNATURE not set! (is hyprland running?)");
        return Err(1);
    }
    let Some(said) = hypr(request) else {
        eprintln!("skerry: Hyprland did not answer");
        return Err(4);
    };
    if said.starts_with("error") { Err(7) } else { Ok(said) }
}
fn hy_json(what: &str) -> Result<Value, i32> {
    serde_json::from_str(&hy(&format!("j/{what}"))?).map_err(|_| 5)
}
/// Is the wallpaper covered by the frame the bar holds during a change?
fn veiled() -> bool {
    hypr("/layers").is_some_and(|t| t.contains("skerry-veil"))
}

/// The wallpaper player: "owed" answers for the service and "render" for what draws.
fn owe(socket: &str, order: &Value) -> Option<Value> {
    let mut s = std::os::unix::net::UnixStream::connect(format!("{}/owe/{socket}.sock", runtime())).ok()?;
    s.set_read_timeout(Some(Duration::from_secs(10))).ok()?;
    s.write_all(format!("{order}\n").as_bytes()).ok()?;
    let (mut all, mut part) = (Vec::new(), [0u8; 4096]);
    while !all.contains(&b'\n') {
        match s.read(&mut part) {
            Ok(n) if n > 0 => all.extend(&part[..n]),
            _ => break,
        }
    }
    serde_json::from_slice(all.split(|c| *c == b'\n').next()?).ok()
}
fn render(cmd: &str) -> bool {
    owe("render", &json!({ "cmd": cmd })).is_some_and(|r| r["status"] == "ok")
}
fn player(cmd: &str) -> Value {
    owe("owed", &json!({ "cmd": cmd })).filter(|r| r["status"] == "ok").unwrap_or(Value::Null)
}
fn past(v: &Value, least: f64) -> bool {
    v["time_pos"].as_f64().is_some_and(|t| t > least)
}

fn on() -> bool {
    let Some(v) = data(&format!("{}/shell.json", cfg())) else { return false };
    let groups: Vec<&Value> = match &v["bar"]["layout"] {
        Value::Object(o) => o.values().collect(),
        Value::Array(a) => a.iter().collect(),
        _ => return false,
    };
    groups.into_iter().filter_map(Value::as_array).flatten().any(|p| p["id"] == "io.github.gabrielandre-math.skerry")
}

/// The dock has the size chosen in Settings, and Omarchy's bar keeps the room for it.
fn height(with: bool) -> Go {
    let file = format!("{}/shell.toml", cfg());
    let old = text(&file);
    let (mut new, mut inside) = (String::new(), false);
    for l in old.split_inclusive('\n') {
        let bare = l.trim_end_matches('\n');
        if inside {
            inside = bare != "# end skerry";
        } else if bare.starts_with("# skerry:") {
            inside = true;
        } else {
            new.push_str(l);
        }
    }
    if with {
        let tall = data(&format!("{}/skerry/settings.json", cfg())).map_or(62, |p| {
            let dock = if truthy(&p["dock"]) { p["dock"].as_f64().unwrap_or(1.0) } else { 1.0 };
            ((if p["tiles"] == false { 38.0 } else { 54.0 }) * dock.clamp(0.8, 1.6) + 8.0).round() as i64
        });
        new += &format!("# skerry: height of the bar, with no background from side to side\n[bar]\nsize-horizontal = {tall}\nsize-vertical = {tall}\nbackground-alpha = 0\n# end skerry\n");
    }
    if new == old {
        return Ok(());
    }
    // A configuration kept elsewhere is a link here, and stays one.
    let file = std::fs::canonicalize(&file).map_or(file, |p| p.to_string_lossy().into_owned());
    let side = format!("{file}.{}", std::process::id());
    let done = std::fs::write(&side, new).and_then(|_| {
        std::fs::set_permissions(&side, std::os::unix::fs::PermissionsExt::from_mode(0o644))?;
        std::fs::rename(&side, real(&file))
    });
    done.map_err(|e| {
        eprintln!("skerry: {file}: {e}");
        1
    })
}

fn pretty(v: &Value) -> String {
    serde_json::to_string_pretty(v).unwrap_or_default() + "\n"
}

fn swap(to: &str) -> Go {
    let (cfg, from) = (cfg(), if on() { "with" } else { "without" });
    let dir = format!("{cfg}/skerry");
    if from == to {
        say!("skerry: nothing to change");
        return Ok(());
    }
    if !filled(&format!("{dir}/{to}.json")) {
        eprintln!("skerry: {dir}/{to}.json is missing");
        return Err(1);
    }
    if let Some(v) = data(&format!("{cfg}/shell.json")) {
        put(&format!("{dir}/{from}.json"), &pretty(&v))?;
    }
    height(to == "with")?;
    put(&format!("{cfg}/shell.json"), &text(&format!("{dir}/{to}.json")))?;
    call("omarchy-shell", &["-q", "shell", "rescanPlugins"])?;
    // Alt+Tab, search and the clipboard follow the bar (bindings.lua).
    hy("/reload").map(drop)
}

fn hexa(s: &str) -> bool {
    !s.is_empty() && s.bytes().all(|c| c.is_ascii_hexdigit())
}
fn address(s: &str) -> bool {
    s.strip_prefix("0x").is_some_and(hexa)
}

fn minimize(at: &str) -> Go {
    if !at.is_empty() && !address(at) && !hexa(at) {
        eprintln!("skerry: not the address of a window: {at}");
        return Err(2);
    }
    // Done by ~/.config/omarchy/skerry/windows.lua, which is only there with the islands on.
    if hy(&format!("/dispatch skerry_windows.minimize(\"{at}\")")).is_ok_and(|r| r.starts_with("ok")) {
        return Ok(());
    }
    become_("omarchy-hyprland-window-minimize", if at.is_empty() { &[] } else { std::slice::from_ref(&at) })
}

/// A click on the dock: the window in view on that screen is put away; one that is covered, away or elsewhere comes to the front.
fn icon(at: &str, screen: &str) -> Go {
    if !address(at) || !screen.bytes().all(|c| c.is_ascii_alphanumeric() || c == b'-') {
        return Err(2);
    }
    hy(&format!("/dispatch skerry_windows.icon(\"{at}\", \"{screen}\")")).map(drop)
}

fn bring(at: &str) -> Go {
    if !address(at) {
        return Err(2);
    }
    if hy(&format!("/dispatch skerry_windows.bring(\"{at}\")")).is_ok_and(|r| r.starts_with("ok")) {
        return Ok(());
    }
    hy(&format!("/dispatch hl.dsp.focus({{ window = \"address:{at}\" }})")).map(drop)
}

/// Lays the windows of a workspace side by side with Omarchy's organizer, or lets each one go back to where it was.
fn organize(space: &str, to: &str) -> Go {
    let space = if space.is_empty() { hy_json("activeworkspace")?["id"].to_string() } else { space.to_string() };
    if !space.bytes().all(|c| c.is_ascii_digit()) || space.is_empty() || space.starts_with('0') {
        return Ok(());
    }
    let was = told("omarchy-hyprland-workspace-layout-current", &[&space])?;
    let usual = told("omarchy-hyprland-workspace-layout-default", &[])?;
    let to = if !to.is_empty() { to } else if was == "floating" { "dwindle" } else { "floating" };
    if !["floating", "dwindle", "scrolling"].contains(&to) {
        say!("usage: skerry arrange [workspace] [floating | dwindle | scrolling]");
        return Err(2);
    }
    if to == was {
        return Ok(());
    }
    let number: i64 = space.parse().unwrap_or(0);
    let here = |all: &Value| -> Vec<Value> {
        all.as_array().into_iter().flatten().filter(|c| c["workspace"]["id"] == number && truthy(&c["floating"])).cloned().collect()
    };
    let loose = format!("{}/skerry-loose-{space}.json", runtime());
    if was == "floating" {
        let mine = here(&hy_json("clients")?);
        let spots: Vec<Value> = mine.iter().filter(|c| c["fullscreen"] == 0).map(|c| json!({ "address": c["address"], "at": c["at"], "size": c["size"] })).collect();
        std::fs::write(&loose, format!("{}\n", Value::Array(spots))).map_err(|_| 1)?;
        // Omarchy only fits the windows it floated itself; ours go along.
        let extra: Vec<String> = mine.iter().filter(|c| !truthy(&c["pinned"]) && c["class"].as_str().is_some_and(|k| k.starts_with("skerry-")))
            .map(|c| format!("hl.dispatch(hl.dsp.window.tag({{ tag = \"+omarchy-mode-floated\", window = \"address:{}\" }})) ", c["address"].as_str().unwrap_or(""))).collect();
        if !extra.is_empty() {
            hy(&format!("/eval {}", extra.join("\n")))?;
        }
    }
    hy(&format!("/eval o.workspace_mode({{ workspace = \"{space}\", mode = \"{to}\" }})"))?;
    let modes = format!("{}/omarchy/workspace-layouts", var("XDG_STATE_HOME", ".local/state"));
    let note = format!("{modes}/{space}.lua");
    if to == usual {
        let _ = std::fs::remove_file(&note);
    } else {
        std::fs::create_dir_all(&modes).and_then(|_| std::fs::write(&note, format!("o.workspace_mode({{ workspace = \"{space}\", mode = \"{to}\" }})\n"))).map_err(|_| 1)?;
    }
    if to == "floating" && filled(&loose) {
        let alive = here(&hy_json("clients")?);
        let extra: Vec<String> = data(&loose).unwrap_or_default().as_array().into_iter().flatten().filter(|s| alive.iter().any(|c| c["address"] == s["address"])).map(|s| {
            let (w, at, size) = (format!("window = \"address:{}\"", s["address"].as_str().unwrap_or("")), &s["at"], &s["size"]);
            format!("hl.dispatch(hl.dsp.window.resize({{ x = {}, y = {}, relative = false, {w} }})) hl.dispatch(hl.dsp.window.move({{ x = {}, y = {}, relative = false, {w} }})) ", size[0], size[1], at[0], at[1])
        }).collect();
        if !extra.is_empty() {
            hy(&format!("/eval {}", extra.join("\n")))?;
        }
        let _ = std::fs::remove_file(&loose);
    }
    hy("/dispatch hl.dsp.event(\"skerry:modes\")").map(drop)
}

fn files(which: &str) -> Go {
    let own = format!("{}/applications/folio.desktop", var("XDG_DATA_HOME", ".local/share"));
    match which {
        "skerry" => {
            // Which program it was, for the day the person takes all of this out.
            let list = format!("{}/mimeapps-before", level::state());
            if !Path::new(&list).exists() {
                let _ = std::fs::create_dir_all(level::state());
                let _ = std::fs::write(&list, text(&format!("{}/.config/mimeapps.list", home())));
            }
            call("xdg-mime", &["default", "skerry-files.desktop", "inode/directory"])?;
            std::fs::write(own, text("/usr/share/applications/folio.desktop") + "NoDisplay=true\n").map_err(|_| 1)
        }
        "folio" => {
            call("xdg-mime", &["default", "folio.desktop", "inode/directory"])?;
            let _ = std::fs::remove_file(own);
            Ok(())
        }
        _ => {
            say!("usage: skerry files skerry | folio");
            Err(2)
        }
    }
}

/// "a/b.c" without its last ending.
fn stem(path: &str) -> &str {
    path.rfind('.').map_or(path, |i| &path[..i])
}
fn split(path: &str) -> (&str, &str) {
    path.rsplit_once('/').unwrap_or((".", path))
}

/// The still of the wallpaper in use. With a video on directly, it is the picture beside it.
fn still() -> String {
    let link = PathBuf::from(format!("{}/background", current()));
    let f = std::fs::canonicalize(&link).or_else(|_| std::fs::read_link(&link)).unwrap_or(link).to_string_lossy().into_owned();
    // A lighter form of it, made for this computer, counts as the picture it came from.
    if let Some(p) = level::origin(&f) {
        return p;
    }
    if let Some(i) = f.rfind("/loops/") {
        for e in ["jpg", "jpeg", "png", "webp"] {
            let p = format!("{}/{}.{e}", &f[..i], stem(split(&f).1));
            if is_file(&p) {
                return p;
            }
        }
    }
    f
}

unsafe extern "C" {
    fn strcoll(a: *const libc::c_char, b: *const libc::c_char) -> libc::c_int;
}

/// The wallpapers of this theme, the person's own first, in the order of the language.
fn wallpapers() -> Vec<String> {
    // The manager knows the order and what is hidden; without it, the folders as they are.
    let run = std::process::Command::new(format!("{}/.local/share/skerry/skerry-wallpapers-engine", home())).arg("queue").output();
    let list: Vec<String> = run.map(|o| o.stdout.split(|b| *b == 0).filter(|p| !p.is_empty()).map(|p| String::from_utf8_lossy(p).into_owned()).collect()).unwrap_or_default();
    if !list.is_empty() {
        return list;
    }
    const KINDS: [&str; 11] = ["jpg", "jpeg", "png", "webp", "gif", "bmp", "mp4", "m4v", "mov", "webm", "mkv"];
    let theme = text(&format!("{}/theme.name", current()));
    let mut all: Vec<std::ffi::CString> = Vec::new();
    for dir in [format!("{}/.config/omarchy/backgrounds/{}/", home(), theme.trim_end_matches('\n')), format!("{}/theme/backgrounds/", current())] {
        for e in std::fs::read_dir(&dir).into_iter().flatten().flatten() {
            let name = e.file_name().to_string_lossy().into_owned();
            if name.rsplit_once('.').is_some_and(|(_, k)| KINDS.contains(&k.to_ascii_lowercase().as_str())) && e.path().is_file() {
                all.extend(std::ffi::CString::new(dir.clone() + &name));
            }
        }
    }
    unsafe { libc::setlocale(libc::LC_ALL, c"".as_ptr()) };
    all.sort_by(|a, b| unsafe { strcoll(a.as_ptr(), b.as_ptr()) }.cmp(&0).then_with(|| a.cmp(b)));
    all.into_iter().map(|c| c.to_string_lossy().into_owned()).collect()
}

/// First half of a change: keeps the frame on the screen and says which one is next. A video is turned on directly,
/// because by way of the still the player waits 1.5 s.
fn paper_copy(which: &str) -> Go {
    let dir = format!("{}/skerry", runtime());
    std::fs::create_dir_all(&dir).map_err(|_| 1)?;
    for e in std::fs::read_dir(&dir).into_iter().flatten().flatten() {
        if e.file_name().to_string_lossy().starts_with("paper-") {
            let _ = std::fs::remove_file(e.path());
        }
    }
    let now = still();
    let next = if is_file(which) {
        real(which)
    } else {
        let list = wallpapers();
        if list.len() < 2 {
            return Ok(());
        }
        let step = if which == "prev" { list.len() - 1 } else { 1 };
        let at = list.iter().position(|p| real(p) == now).map_or(0, |i| (i + step) % list.len());
        list[at].clone()
    };
    if real(&next) == now && settled(&now) {
        return Ok(());
    }
    let video = level::form(&next);
    // For a still picture Omarchy's own passage stays.
    if video == next || !level::moving(&video) {
        say!("-\n{video}");
        return Ok(());
    }
    let mut frame = now.clone();
    let state = owe("owed", &json!({ "cmd": "render-status" })).unwrap_or(Value::Null);
    if truthy(&state["has_video"]) && truthy(&state["ready"]) && !truthy(&state["paused"]) {
        let mut shapes: Vec<i64> = hy_json("monitors")?.as_array().into_iter().flatten().map(|m| {
            let (w, h) = (m["width"].as_f64().unwrap_or(1.0), m["height"].as_f64().unwrap_or(1.0));
            (if m["transform"].as_i64().unwrap_or(0) % 2 == 1 { h / w } else { w / h } * 50.0).round() as i64
        }).collect();
        shapes.sort_unstable();
        shapes.dedup();
        render("pause");
        let ns = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_or(0, |d| d.as_nanos());
        frame = format!("{dir}/paper-{ns}.ppm");
        // The player copies in the shape of one screen only; with different screens, the whole frame comes from the file.
        if shapes.len() == 1 {
            owe("render", &json!({ "cmd": "snapshot", "path": frame }));
        } else {
            let at = (player("render-status")["time_pos"].as_f64().unwrap_or(0.0) - 0.01).max(0.0).to_string();
            let _ = Command::new("ffmpeg").args(["-v", "error", "-ss", &at, "-i", state["path"].as_str().unwrap_or(""), "-frames:v", "1", &frame]).stdin(Stdio::null()).stdout(Stdio::null()).status();
        }
        if !filled(&frame) {
            frame = now;
            render("resume");
        }
    }
    say!("{frame}\n{video}");
    Ok(())
}

/// Is what lies on the screen the form that the present level asks for?
fn settled(picture: &str) -> bool {
    // Without a lighter one, the picture and its video are the same thing: the player finds one by the other.
    let (at, to) = (real(&format!("{}/background", current())), real(&level::form(picture)));
    if level::ours(&to) { at == to } else { !level::ours(&at) }
}
/// Puts the wallpaper in the form of the present level, with the bar's own passage when it is there.
pub fn dress() -> Go {
    let now = still();
    if !is_file(&now) || settled(&now) {
        return Ok(());
    }
    if on() && quiet("omarchy-shell", &["skerry", "paper", &now]).is_ok() {
        return Ok(());
    }
    call("omarchy-theme-bg-set", &[&level::form(&now)])
}

/// Second half: turns the next one on, and only returns when it is moving.
fn paper_swap(path: &str) -> Go {
    if !is_file(path) {
        return Err(1);
    }
    let next = real(path);
    let video = next.contains("/loops/");
    render("resume");
    // Behind the veil the old video leaves the graphics card before the new one enters: both may not fit.
    if video && veiled() {
        render("park");
    }
    if !video {
        return call("omarchy-theme-bg-set", &[&next]);
    }
    // From one video to another Omarchy raises a cover that waits for a still which never comes, and for ten seconds holds
    // the next change. A video has no intro to sequence, so the link moves here, under the same lock as a theme change.
    let (lock, link) = (format!("{}/omarchy-theme-set.lock", runtime()), format!("{}/background", current()));
    if quiet("flock", &["-w", "8", &lock, "ln", "-nsf", "--", &next, &link]).is_ok() {
        let _ = quiet("omarchy-shell", &["-q", "background", "set", &next]);
    } else {
        call("omarchy-theme-bg-set", &[&next])?;
    }
    let start = Instant::now();
    while start.elapsed() < Duration::from_secs(4) {
        let s = player("render-status");
        if s["path"] == next.as_str() && truthy(&s["has_video"]) && (truthy(&s["paused"]) || past(&s, 0.06)) {
            break;
        }
        wait(20);
    }
    paper_alive()
}

/// Is the video really in view and read by the graphics card? A bar that restarts draws the still over it, and without
/// room on the card the reading falls on the processor.
fn paper_alive() -> Go {
    let s = player("status");
    if s["engine"] != "renderer" || !truthy(&s["media_ready"]) {
        return Ok(());
    }
    if Path::new("/proc/driver/nvidia").is_dir() {
        let r = player("render-status");
        if truthy(&r["has_video"]) && r["hwdec"] == "no" {
            // The loop starts on the still: with it in front, the new start does not show.
            if !veiled() {
                call("omarchy-shell", &["-q", "background", "setSuspended", "false"])?;
                wait(150);
            }
            if player("render-restart").is_null() {
                return Err(1);
            }
            for _ in 0..60 {
                wait(50);
                let r = player("render-status");
                if truthy(&r["has_video"]) && r["time_pos"].as_f64().is_some_and(|t| t >= 0.0) {
                    break;
                }
            }
        }
    }
    call("omarchy-shell", &["-q", "background", "setSuspended", "true"])?;
    hy("/dispatch skerry_windows.paper()").map(drop)
}

/// Which screens need not move (paper.lua decides); with all of them so, the video is not even read.
fn paper_rest(screens: &str, all: bool) {
    owe("render", &json!({ "cmd": "skip", "outputs": screens.split(' ').filter(|s| !s.is_empty()).collect::<Vec<_>>() }));
    if all {
        render("pause");
    } else {
        let s = player("status");
        if !s.is_null() && !truthy(&s["manual_pause"]) && !truthy(&s["paused"]) {
            render("resume");
        }
    }
}

fn paper(args: [&str; 3]) -> Go {
    match args[0] {
        "copy" => paper_copy(args[1]),
        "swap" => paper_swap(args[1]),
        "rest" => {
            paper_rest(args[1], args[2] == "all");
            Ok(())
        }
        "alive" => paper_alive(),
        "" | "next" => call("omarchy-shell", &["skerry", "paper", "next"]),
        "prev" => call("omarchy-shell", &["skerry", "paper", "prev"]),
        f if is_file(f) => call("omarchy-shell", &["skerry", "paper", &real(f)]),
        _ => {
            say!("usage: skerry paper next | prev | <file>");
            Err(2)
        }
    }
}

/// The accent on the border of the focused window and on Omarchy's surfaces. "theme" gives both back to the theme.
fn accent(which: &str) -> Go {
    let dir = format!("{}/skerry", cfg());
    let mut new = if which.is_empty() { "theme".to_string() } else { which.to_string() };
    // "auto" takes it from the wallpaper; when that has no colour, the theme's stays.
    if new == "auto" {
        let theme = format!("{}/theme", current());
        // A theme may ask for its own colour even so (skerry.json).
        let own = data(&format!("{theme}/skerry.json")).is_some_and(|v| v["accent"] == "theme");
        let light = text(&format!("{theme}/colors.toml")).contains("mode = \"light\"");
        new = if own { None } else { crate::accent::colour(&still(), light) }.unwrap_or_else(|| "theme".into());
        let prefs = format!("{dir}/settings.json");
        let old = text(&prefs);
        if let Ok(Value::Object(mut o)) = serde_json::from_str(if old.is_empty() { "{}" } else { &old }) {
            o.insert("accent".into(), json!(if new == "theme" { "" } else { &new }));
            o.insert("auto".into(), json!(true));
            // Written only when it changed: the bar rereads everything each time.
            let text = pretty(&Value::Object(o));
            if text != old {
                put(&prefs, &text)?;
            }
        }
    }
    if new != "theme" && !new.strip_prefix('#').is_some_and(|h| h.len() == 6 && hexa(h)) {
        say!("usage: skerry accent theme | auto | #rrggbb");
        return Err(2);
    }
    let mark = format!("{dir}/accent");
    let before = if filled(&mark) { text(&mark).trim_end_matches('\n').to_string() } else { "accent".into() };
    std::fs::create_dir_all(&dir).map_err(|_| 1)?;
    let toml = format!("{}/shell.toml", cfg());
    let (from, to) = (format!("\"{before}\""), format!("\"{}\"", if new == "theme" { "accent" } else { &new }));
    let old = text(&toml);
    let changed: String = old.split_inclusive('\n').map(|l| l.replacen(&from, &to, 1)).collect();
    if changed != old {
        put(&toml, &changed)?;
    }
    if new == "theme" {
        let _ = std::fs::remove_file(&mark);
    } else if before != new {
        std::fs::write(&mark, &new).map_err(|_| 1)?;
    }
    hy(&format!("/eval dofile(\"{dir}/border.lua\")"))?;
    // GTK programs opened from here on use the same colour.
    crate::gtk::run();
    Ok(())
}

/// The screens' colours, worked out for the panel of each one. Without a mode, does again what the preferences say.
pub fn colours(which: &str) -> Go {
    let base = home();
    let kept = || data(&format!("{base}/.config/omarchy/skerry/settings.json")).and_then(|v| v["colors"].as_str().map(String::from)).unwrap_or_else(|| "auto".into());
    let mode = if which.is_empty() { kept() } else { which.to_string() };
    if !["auto", "exact", "monitor"].contains(&mode.as_str()) {
        say!("usage: skerry colors auto | exact | monitor");
        return Err(2);
    }
    // The lowest level leaves each screen as it is.
    let mode = if level::now() == "low" { "monitor".into() } else { mode };
    let before = text(&format!("{base}/.cache/skerry/colors/now"));
    let now = crate::colors::write(&mode).ok_or(1)?;
    if before.trim_end_matches('\n') != now || !which.is_empty() {
        hy(&format!("/eval dofile(\"{base}/.config/omarchy/skerry/colors.lua\")"))?;
    }
    Ok(())
}

/// How much the islands may ask of the computer. "auto" looks at the machine, and goes one step down on battery.
fn power(which: &str) -> Go {
    let to = match which {
        "" => "",
        "paper" => return dress(),
        "auto" => "auto",
        "full" => "full",
        "light" => "light",
        "low" => "low",
        _ => {
            say!("usage: skerry level auto | full | light | low");
            return Err(2);
        }
    };
    let dir = format!("{}/skerry", cfg());
    let file = format!("{dir}/settings.json");
    let mut prefs = data(&file).filter(Value::is_object).unwrap_or_else(|| json!({}));
    if !to.is_empty() && prefs["power"] != to {
        prefs["power"] = json!(to);
        std::fs::create_dir_all(&dir).map_err(|_| 1)?;
        put(&file, &pretty(&prefs))?;
    }
    let chosen = prefs["power"].as_str().filter(|p| ["full", "light", "low"].contains(p));
    let new = chosen.unwrap_or_else(|| crate::machine::Machine::read().level());
    let old = level::now();
    if (old != new || !Path::new(&format!("{}/level", level::state())).exists()) && !level::set(new) {
        return Err(1);
    }
    say!("skerry: level {new}{}", if chosen.is_none() { ", chosen for this computer" } else { "" });
    if on() {
        colours("")?;
        if old != new {
            // Going up gives back what the person's own files say, such as the light along the border.
            if new == "full" {
                hy("/reload")?;
            } else {
                hy(&format!("/eval dofile(\"{dir}/border.lua\")"))?;
                let _ = hy("/dispatch skerry_windows.paper()");
            }
        }
    }
    dress()
}

/// After an Omarchy update: if the bar or the notices of the islands do not come up, goes back to the system's and says so.
fn check() -> Go {
    if !on() {
        say!("skerry: off");
        return Ok(());
    }
    let tries: u32 = std::env::var("SKERRY_WAIT").ok().and_then(|s| s.parse().ok()).unwrap_or(20);
    let mut up = false;
    for _ in 0..tries {
        let said = capture(Command::new("omarchy-shell").args(["skerry", "health"]), Duration::from_secs(3)).map(|(_, o, _)| String::from_utf8_lossy(&o).into_owned()).unwrap_or_default();
        up = said.find("apps").is_some_and(|i| said[i..].contains("side"));
        if up {
            break;
        }
        wait(1000);
    }
    if !up {
        swap("without")?;
        let _ = quiet("omarchy-restart-shell", &[]);
        wait(3000);
        let _ = call("omarchy-notification-send", &["-u", "critical", "The Skerry bar did not open after the update", "Omarchy's own bar is back. To try again: skerry on"]);
        say!("skerry: it did not open, Omarchy's own bar is back");
        return Ok(());
    }
    let ours = data(&format!("{}/shell.json", cfg())).is_some_and(|v| v["plugins"].as_array().is_some_and(|p| p.iter().any(|x| x["id"] == "io.github.gabrielandre-math.skerry-notices")));
    if ours && !capture(Command::new("busctl").args(["--user", "status", "org.freedesktop.Notifications"]), Duration::from_secs(5)).is_some_and(|(ok, ..)| ok) {
        let _ = quiet("omarchy-plugin-disable", &["io.github.gabrielandre-math.skerry-notices"]);
        let _ = quiet("omarchy-restart-shell", &[]);
        say!("skerry: Omarchy's own notifications are back");
        return Ok(());
    }
    if !crate::day::door() {
        say!("skerry: Omarchy's own lock screen is back");
        return Ok(());
    }
    say!("skerry: everything is up");
    Ok(())
}

/// Runs in a terminal, in view: says what it is, asks, and removes with the tool it came from.
fn uninstall(id: &str) -> Go {
    if id.is_empty() || !id.bytes().all(|c| c.is_ascii_alphanumeric() || b"._-".contains(&c)) {
        say!("usage: skerry remove-app <program>");
        return Err(2);
    }
    let h = home();
    let places = [format!("{h}/.local/share"), format!("{h}/.local/share/flatpak/exports/share"), "/var/lib/flatpak/exports/share".into(), "/usr/local/share".into(), "/usr/share".into()];
    let Some(file) = places.iter().map(|d| format!("{d}/applications/{id}.desktop")).find(|f| Path::new(f).exists()) else {
        say!("{id} was not found.");
        return Err(1);
    };
    let entry = text(&file);
    let name = entry.lines().find_map(|l| l.strip_prefix("Name=")).unwrap_or("");
    if file.contains("/flatpak/") {
        say!("{name} (Flatpak)");
        return become_("flatpak", &["uninstall", id]);
    }
    let owner = |f: &str| Command::new("pacman").args(["-Qoq", f]).stderr(Stdio::null()).output().ok().filter(|o| o.status.success()).map(|o| String::from_utf8_lossy(&o.stdout).trim_end().to_string());
    if let Some(package) = owner(&file).or_else(|| owner(&format!("/usr/share/applications/{id}.desktop"))) {
        say!("{name} comes from the package {package}. pacman shows what goes and asks before it removes anything.");
        return become_("sudo", &["pacman", "-Rs", &package]);
    }
    if std::io::stdin().is_terminal() {
        eprint!("Remove the launcher \"{name}\"? It goes to the trash. [y/N] ");
    }
    let mut answer = String::new();
    if !std::io::stdin().read_line(&mut answer).is_ok_and(|_| answer.ends_with('\n')) {
        return Err(1);
    }
    if !answer.trim_start().starts_with(['y', 'Y']) {
        say!("Nothing was removed.");
        return Ok(());
    }
    call("gio", &["trash", &file])?;
    say!("The launcher is in the trash.");
    Ok(())
}

/// The system's letters: Inter and Meslo, or the ones that came with Omarchy.
/// `omarchy font set` writes the whole fonts.conf again and would take the sharpness settings along.
fn letters(which: &str) -> Go {
    let (words, mono) = match which {
        "inter" => ("Inter", "MesloLGS Nerd Font"),
        "omarchy" => ("Adwaita Sans", "JetBrainsMono Nerd Font"),
        _ => {
            say!("usage: skerry font inter | omarchy");
            return Err(2);
        }
    };
    if [words, mono].iter().any(|f| told("fc-list", &[&format!(":family={f}"), "file"]).unwrap_or_default().is_empty()) {
        say!("skerry: the font {words} or {mono} is missing");
        return Err(1);
    }
    let h = home();
    remember_letters();
    let sed = |rule: String, file: &str| call("sed", &["-i", "--follow-symlinks", "-E", &rule, &format!("{h}/.config/{file}")]);
    sed(format!("/<edit name=\"family\"/ s#<string>(Adwaita Sans|Inter)</string>#<string>{words}</string>#"), "fontconfig/fonts.conf")?;
    call("gsettings", &["set", "org.gnome.desktop.interface", "font-name", &format!("{words} 11")])?;
    call("gsettings", &["set", "org.gnome.desktop.interface", "document-font-name", &format!("{words} 12")])?;
    if is_file(&format!("{h}/.config/qtengine/config.json")) {
        sed(format!("s#\"family\": \"(Adwaita Sans|Inter)\"#\"family\": \"{words}\"#"), "qtengine/config.json")?;
    }
    if sed(format!("s#^font_family .*#font_family {mono}#"), "kitty/kitty.conf").is_ok() {
        let _ = call("pkill", &["-USR1", "-x", "kitty"]);
    }
    sed(format!("s#^font=[^:]*:#font={mono}:#"), "foot/foot.ini")?;
    sed(format!("s#bar_text_font = \"[^\"]*\"#bar_text_font = \"{words}\"#"), "omarchy/skerry/buttons.lua")?;
    let _ = hy(&format!("/eval hl.config({{ plugin = {{ hyprbars = {{ bar_text_font = \"{words}\" }} }} }})"));
    let _ = quiet("fc-cache", &["-f", &format!("{h}/.local/share/fonts")]);
    Ok(())
}

/// How the letters were before the first change, for the day the person takes all of this out.
fn remember_letters() {
    let (h, dir) = (home(), format!("{}/fonts-before", level::state()));
    if Path::new(&dir).exists() || std::fs::create_dir_all(&dir).is_err() {
        return;
    }
    for f in ["fontconfig/fonts.conf", "qtengine/config.json", "kitty/kitty.conf", "foot/foot.ini"] {
        let _ = std::fs::copy(format!("{h}/.config/{f}"), format!("{dir}/{}", f.replace('/', "--")));
    }
    let of = |k: &str| told("gsettings", &["get", "org.gnome.desktop.interface", k]).unwrap_or_default();
    let _ = std::fs::write(format!("{dir}/gsettings"), format!("font-name {}\ndocument-font-name {}\n", of("font-name"), of("document-font-name")));
}

fn open_files() -> Go {
    if told("xdg-mime", &["query", "default", "inode/directory"]).is_ok_and(|s| s == "skerry-files.desktop") {
        become_("setsid", &["uwsm-app", "--", &format!("{}/.local/bin/skerry-files", home())])
    } else {
        become_("omarchy-launch-files", &[])
    }
}

/// Tells the bar and the programs of the islands that there is a new version of them.
fn renew() -> Go {
    let dir = format!("{}/.local/state/skerry", home());
    let ns = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_or(0, |d| d.as_nanos());
    std::fs::create_dir_all(&dir).and_then(|_| std::fs::write(format!("{dir}/version"), format!("{ns}\n"))).map_err(|_| 1)
}

pub fn run(args: &[String]) -> i32 {
    let a = |i: usize| args.get(i).map_or("", String::as_str);
    let done = match a(0) {
        "accent" => accent(a(1)),
        "colors" => colours(a(1)),
        "level" => power(a(1)),
        "paper" => paper([a(1), a(2), a(3)]),
        "files" => files(a(1)),
        "font" => letters(a(1)),
        "open-files" => open_files(),
        "on" => swap("with"),
        "off" => swap("without"),
        "toggle" => swap(if on() { "without" } else { "with" }),
        "minimize" => minimize(a(1)),
        "icon" => icon(a(1), a(2)),
        "bring" => bring(a(1)),
        "arrange" => organize(a(1), a(2)),
        "height" => if on() { height(true) } else { Err(1) },
        "check" => check(),
        "remove-app" => uninstall(a(1)),
        "doctor" | "uninstall" => become_(&format!("{}/.local/share/skerry/{}", home(), a(0)), &args[1..].iter().map(String::as_str).collect::<Vec<_>>()),
        "refresh" => renew(),
        "day" => hy("/dispatch hl.dsp.event(\"skerry:panel:daily\")").map(drop),
        "status" => {
            say!("{}", if on() { "on" } else { "off" });
            Ok(())
        }
        _ => {
            say!("usage: skerry on | off | toggle | status | day | check | doctor | uninstall | level auto|full|light|low | accent theme|auto|#rrggbb | colors auto|exact|monitor | font inter|omarchy | paper next|prev|<file> | arrange [workspace] [floating|dwindle|scrolling] | files skerry|folio | minimize | remove-app <program> | refresh");
            Err(2)
        }
    };
    done.err().unwrap_or(0)
}
