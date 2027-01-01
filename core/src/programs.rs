// Programs with colours of their own, dressed in those of the theme: OBS, Kdenlive, LocalSend, Moonlight and the
// dialogs of Hyprland. Each one is only touched where the person has not chosen another look.
use crate::util::{home, read, save};
use std::os::unix::process::CommandExt;
use std::path::Path;
use std::process::Command;

type Rgb = [f64; 3];

pub struct Paint {
    pub light: bool,
    back: Rgb,
    deep: Rgb,
    fore: Rgb,
    accent: Rgb,
    ink: Rgb,
    warn: Rgb,
}

fn rgb(hex: &str) -> Option<Rgb> {
    let h = hex.strip_prefix('#').filter(|h| h.len() == 6)?;
    let one = |i: usize| u8::from_str_radix(h.get(i..i + 2)?, 16).ok().map(f64::from);
    Some([one(0)?, one(2)?, one(4)?])
}
fn mix(a: Rgb, b: Rgb, part: f64) -> Rgb {
    std::array::from_fn(|i| a[i] + (b[i] - a[i]) * part)
}
fn hex(c: Rgb) -> String {
    format!("{:02x}{:02x}{:02x}", c[0].round() as u8, c[1].round() as u8, c[2].round() as u8)
}

impl Paint {
    /// `theme` is a colors.toml; the accent and the ink over it were worked out before.
    pub fn new(theme: &str, accent: &str, ink: &str) -> Option<Paint> {
        let of = |key: &str| theme.lines().find_map(|l| crate::gtk::value(l, key));
        let back = rgb(of("background")?)?;
        Some(Paint {
            light: of("mode") == Some("light"),
            back,
            deep: of("dark_background").and_then(rgb).unwrap_or(back),
            fore: rgb(of("foreground")?)?,
            accent: rgb(accent)?,
            ink: rgb(ink)?,
            warn: of("red").and_then(rgb).unwrap_or([255.0, 105.0, 97.0]),
        })
    }
    /// The background with some of the foreground in it.
    fn step(&self, part: f64) -> String {
        hex(mix(self.back, self.fore, part))
    }
}

fn write(path: &str, text: &str) {
    if read(path) != text {
        let _ = save(Path::new(path), text.as_bytes(), ".new");
    }
}

/// `key` of `[group]` in an ini, set only when it is not there yet. None when nothing has to change.
fn settle(ini: &str, group: &str, key: &str, value: &str) -> Option<String> {
    let head = format!("[{group}]");
    let line = format!("{key}={value}");
    let Some(at) = ini.lines().position(|l| l.trim() == head) else {
        let gap = if ini.is_empty() || ini.ends_with("\n\n") { "" } else if ini.ends_with('\n') { "\n" } else { "\n\n" };
        return Some(format!("{ini}{gap}{head}\n{line}\n"));
    };
    let start = format!("{key}=");
    if ini.lines().skip(at + 1).take_while(|l| !l.trim_start().starts_with('[')).any(|l| l.trim_start().starts_with(&start)) {
        return None;
    }
    let mut out: Vec<&str> = ini.lines().collect();
    out.insert(at + 1, &line);
    Some(out.join("\n") + "\n")
}

const WRITTEN: &str = "# Written with each theme.";
/// The dialogs of Hyprland: a program that does not answer, a permission that is asked for.
fn dialogs(p: &Paint) -> String {
    let c = |c: Rgb| format!("rgb({})", hex(c));
    let raised = if p.light { mix(p.back, [255.0; 3], 0.6) } else { mix(p.back, p.fore, 0.1) };
    format!(
        "{WRITTEN}\nbackground = {}\nbase = {}\nalternate_base = {}\ntext = {}\nbright_text = {}\naccent = {}\naccent_secondary = {}\nfont_family = Inter\nrounding_large = 12\nrounding_small = 8\n",
        c(p.back), c(raised), c(mix(p.back, p.fore, 0.16)), c(p.fore), c(p.ink), c(p.accent), c(mix(p.accent, p.fore, 0.18))
    )
}

const OBS: &str = "org.skerry.Theme";
/// A variant of OBS's own theme, which goes on being drawn by OBS: only the colours and the corners are ours.
fn obs(p: &Paint) -> String {
    let base = if p.light { "com.obsproject.Yami.Light" } else { "com.obsproject.Yami" };
    let mut s = format!("@OBSThemeMeta {{\n    name: 'Skerry';\n    id: '{OBS}';\n    extends: '{base}';\n    author: 'Skerry';\n    dark: '{}';\n}}\n\n@OBSThemeVars {{\n", !p.light);
    let mut put = |k: &str, v: String| s += &format!("    --{k}: #{v};\n");
    // From the most raised to the deepest, as OBS counts them.
    let field = if p.light { hex(mix(p.back, [255.0; 3], 0.7)) } else { p.step(0.11) };
    for (k, part) in [("grey1", 0.3), ("grey2", 0.22), ("grey3", 0.17), ("grey5", 0.09)] {
        put(k, p.step(part));
    }
    put("grey4", field.clone());
    put("grey6", p.step(0.05));
    put("grey7", hex(p.back));
    put("grey8", hex(p.deep));
    put("bg_window", hex(p.back));
    put("bg_base", if p.light { hex(mix(p.back, [255.0; 3], 0.55)) } else { p.step(0.05) });
    put("bg_preview", hex(p.deep));
    let chosen = hex(mix(p.back, p.accent, if p.light { 0.3 } else { 0.5 }));
    put("primary", chosen.clone());
    put("primary_light", hex(mix(p.back, p.accent, if p.light { 0.42 } else { 0.64 })));
    put("primary_lighter", hex(p.accent));
    put("primary_dark", hex(mix(p.back, p.accent, if p.light { 0.22 } else { 0.38 })));
    put("primary_darker", hex(mix(p.back, p.accent, if p.light { 0.16 } else { 0.28 })));
    for k in ["text", "text_light", "text_inactive", "separator_hover"] {
        put(k, hex(p.fore));
    }
    put("text_muted", p.step(0.62));
    put("text_disabled", p.step(0.42));
    put("border_color", p.step(0.13));
    put("input_bg", field.clone());
    put("input_bg_hover", p.step(0.15));
    put("input_bg_focus", p.step(0.07));
    put("input_border", p.step(0.2));
    put("input_border_hover", p.step(0.34));
    put("input_border_focus", hex(p.accent));
    put("button_bg", p.step(0.11));
    put("button_bg_hover", p.step(0.18));
    put("button_bg_down", p.step(0.24));
    put("button_bg_disabled", p.step(0.05));
    put("button_border", p.step(0.11));
    put("button_border_hover", p.step(0.24));
    put("scrollbar_bg", hex(p.back));
    put("scrollbar_handle", p.step(0.24));
    put("scrollbar_hover", p.step(0.34));
    put("scrollbar_down", p.step(0.42));
    put("palette_link", hex(p.accent));
    put("palette_linkVisited", hex(p.accent));
    put("palette_highlight", chosen);
    put("red1", hex(p.warn));
    s + "    --border_radius: 7px;\n    --border_radius_small: 5px;\n    --border_radius_large: 10px;\n}\n"
}

/// Everything that is written when the colours change, for who has GTK in the colours of the theme too.
pub fn dress(p: &Paint) {
    let home = home();
    let conf = format!("{home}/.config");
    if !Path::new(&format!("{conf}/omarchy/themed/skerry-gtk4.css.tpl")).exists() {
        return;
    }
    let kit = format!("{conf}/hypr/hyprtoolkit.conf");
    // One that was there before is the person's.
    if !Path::new(&kit).exists() || read(&kit).starts_with(WRITTEN) {
        write(&kit, &dialogs(p));
    }

    let dir = format!("{conf}/obs-studio");
    if Path::new(&dir).is_dir() {
        let _ = std::fs::create_dir_all(format!("{dir}/themes"));
        write(&format!("{dir}/themes/Skerry.ovt"), &obs(p));
        let ini = format!("{dir}/user.ini");
        // OBS writes its settings when it closes: with it open, the next theme does it.
        if Path::new(&ini).is_file() && !running("obs") && let Some(new) = settle(&read(&ini), "Appearance", "Theme", OBS) {
            write(&ini, &new);
        }
    }
    // The colours that Qt programs get already are in the format of KDE's.
    let theme = format!("{home}/.local/state/omarchy/current/theme/qtengine.colors");
    if crate::util::which("kdenlive") && Path::new(&theme).is_file() {
        let dir = format!("{home}/.local/share/color-schemes");
        let link = format!("{dir}/Omarchy.colors");
        let _ = std::fs::create_dir_all(&dir);
        if std::fs::symlink_metadata(&link).is_err() {
            let _ = std::os::unix::fs::symlink(&theme, &link);
        }
        let rc = format!("{conf}/kdenliverc");
        let mut had = read(&rc);
        // Its first page writes a dark scheme that nobody chose. That is changed once; what comes after it was chosen.
        if had.contains("[version]") && had.contains("ColorScheme=BreezeDark\n") && !running("kdenlive") && first(&home, "kdenlive") {
            had = had.replace("ColorScheme=BreezeDark\n", "");
        }
        if !running("kdenlive") && let Some(new) = settle(&had, "UiSettings", "ColorScheme", "Omarchy") {
            write(&rc, &new);
        }
    }
    // LocalSend knows how to follow the colours of GTK, and starts in green.
    let file = format!("{home}/.local/share/org.localsend.localsend_app/shared_preferences.json");
    if Path::new(&file).is_file()
        && let Ok(mut v) = serde_json::from_str::<serde_json::Value>(&read(&file))
        && v["flutter.ls_color"] == "localsend"
        && !running("localsend")
        && first(&home, "localsend")
    {
        v["flutter.ls_color"] = "system".into();
        write(&file, &v.to_string());
    }
    // Moonlight takes its colours from the environment it starts in.
    let entry = "com.moonlight_stream.Moonlight.desktop";
    let ours = format!("{home}/.local/share/applications/{entry}");
    let theirs = read(&format!("/usr/share/applications/{entry}"));
    if !Path::new(&ours).exists() && theirs.contains("\nExec=moonlight\n") && let Some(me) = crate::util::me() {
        write(&ours, &theirs.replace("\nExec=moonlight\n", &format!("\nExec={} wear moonlight\n", me.display())));
    }
}

/// An ini without one of its lines.
fn cut(path: &str, line: &str) {
    let had = read(path);
    let Some(at) = had.lines().position(|l| l == line) else { return };
    let mut all: Vec<&str> = had.split_inclusive('\n').collect();
    all.remove(at);
    // A group that held nothing else goes with it, and so does a file that held no other group.
    let bare = |l: &&str| l.trim().is_empty();
    let after = at + all[at..].iter().take_while(|l| bare(l)).count();
    let head = all[..at].iter().rposition(|l| !bare(l)).filter(|&h| all[h].starts_with('['));
    if let Some(h) = head && all.get(after).is_none_or(|l| l.starts_with('[')) {
        all.drain(h..after);
        if h == all.len() && all.last().is_some_and(bare) {
            all.pop(); // the blank line put before it
        }
    }
    if all.iter().all(bare) {
        let _ = std::fs::remove_file(path);
    } else {
        write(path, &all.concat());
    }
}

/// The way back: what was written goes, and each program returns to its own look.
fn undress() {
    let home = home();
    let conf = format!("{home}/.config");
    let gone = |path: String, ours: bool| {
        if ours {
            let _ = std::fs::remove_file(path);
        }
    };
    let kit = format!("{conf}/hypr/hyprtoolkit.conf");
    gone(kit.clone(), read(&kit).starts_with(WRITTEN));
    cut(&format!("{conf}/obs-studio/user.ini"), &format!("Theme={OBS}"));
    gone(format!("{conf}/obs-studio/themes/Skerry.ovt"), true);
    cut(&format!("{conf}/kdenliverc"), "ColorScheme=Omarchy");
    let link = format!("{home}/.local/share/color-schemes/Omarchy.colors");
    gone(link.clone(), std::fs::read_link(&link).is_ok_and(|to| to.ends_with("current/theme/qtengine.colors")));
    let _ = std::fs::remove_dir(format!("{home}/.local/share/color-schemes")); // only goes when nothing else is in it
    let file = format!("{home}/.local/share/org.localsend.localsend_app/shared_preferences.json");
    if Path::new(&format!("{home}/.local/state/skerry/dressed/localsend")).exists()
        && let Ok(mut v) = serde_json::from_str::<serde_json::Value>(&read(&file))
        && v["flutter.ls_color"] == "system"
    {
        v["flutter.ls_color"] = "localsend".into();
        write(&file, &v.to_string());
    }
    let entry = format!("{home}/.local/share/applications/com.moonlight_stream.Moonlight.desktop");
    gone(entry.clone(), read(&entry).contains(" wear moonlight\n"));
}

/// Whether this is the first time something is changed that the program had put there by itself.
fn first(home: &str, name: &str) -> bool {
    let mark = format!("{home}/.local/state/skerry/dressed/{name}");
    if Path::new(&mark).exists() {
        return false;
    }
    let _ = std::fs::create_dir_all(format!("{home}/.local/state/skerry/dressed"));
    std::fs::write(&mark, "").is_ok()
}

fn running(name: &str) -> bool {
    std::fs::read_dir("/proc").into_iter().flatten().flatten().any(|e| read(&format!("{}/comm", e.path().display())).trim() == name)
}

/// `wear moonlight ...`: a program that takes its colours when it starts, started with those of now. `--off` undoes it all.
pub fn wear(args: &[&str]) -> i32 {
    if args == ["--off"] {
        undress();
        return 0;
    }
    let Some((name, rest)) = args.split_first() else { return 2 };
    let mut cmd = Command::new(name);
    cmd.args(rest);
    if *name == "moonlight" && let Some(p) = crate::gtk::paint() {
        let q = |c: Rgb| format!("#{}", hex(c));
        // Its page is always dark, whatever is asked: only the bar and what is lit can follow.
        cmd.env("QT_QUICK_CONTROLS_MATERIAL_THEME", "Dark")
            .env("QT_QUICK_CONTROLS_MATERIAL_ACCENT", q(if p.light { mix(p.accent, [255.0; 3], 0.35) } else { p.accent }))
            .env("QT_QUICK_CONTROLS_MATERIAL_PRIMARY", q(if p.light { [38.0, 38.0, 42.0] } else { p.back }));
    }
    eprintln!("{name}: {}", cmd.exec());
    127
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn a_choice_is_kept() {
        let ini = "[A]\nx=1\n\n[Appearance]\nFontScale=10\n\n[Basic]\nTheme=no\n";
        let new = settle(ini, "Appearance", "Theme", "mine").unwrap();
        assert_eq!(new, "[A]\nx=1\n\n[Appearance]\nTheme=mine\nFontScale=10\n\n[Basic]\nTheme=no\n");
        assert!(settle(&new, "Appearance", "Theme", "other").is_none());
        assert_eq!(settle("", "U", "k", "v").unwrap(), "[U]\nk=v\n");
        assert_eq!(settle("a=1", "U", "k", "v").unwrap(), "a=1\n\n[U]\nk=v\n");
    }
    #[test]
    fn a_line_goes_alone() {
        let f = std::env::temp_dir().join(format!("cut-{}.ini", std::process::id()));
        let f = f.to_str().unwrap();
        std::fs::write(f, "[A]\nTheme=mine\nx=Theme=mine\n").unwrap();
        cut(f, "Theme=mine");
        let left = read(f);
        assert_eq!(left, "[A]\nx=Theme=mine\n");
        // What was not there before is not there after.
        for had in ["[A]\nx=1\n", "x=1\n", "[A]\nx=1\n\n[B]\ny=2\n"] {
            std::fs::write(f, settle(had, "U", "Theme", "mine").unwrap()).unwrap();
            cut(f, "Theme=mine");
            assert_eq!(read(f), had);
        }
        std::fs::write(f, settle("", "U", "Theme", "mine").unwrap()).unwrap();
        cut(f, "Theme=mine");
        assert!(!std::path::Path::new(f).exists());
        std::fs::write(f, "[U]\nTheme=mine\n\n[B]\ny=2\n").unwrap();
        cut(f, "Theme=mine");
        assert_eq!(read(f), "[B]\ny=2\n");
        let _ = std::fs::remove_file(f);
    }
    #[test]
    fn colours() {
        let p = Paint::new("mode = \"light\"\nbackground = \"#ffffff\"\nforeground = \"#000000\"\n", "#0a84ff", "#ffffff").unwrap();
        assert!(p.light);
        assert_eq!(p.step(0.5), "808080");
        assert!(obs(&p).contains("extends: 'com.obsproject.Yami.Light'"));
    }
}
