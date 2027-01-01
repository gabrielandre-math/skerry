// The accent colour of GTK programs, with the ink that reads well over it. The one chosen in Settings counts; without
// a choice, the theme's.
use crate::util::{home, save};
use std::path::Path;

fn hex6(s: &str) -> bool {
    s.len() == 7 && s.starts_with('#') && s[1..].bytes().all(|c| c.is_ascii_hexdigit())
}
/// The value between quotes of `key = "value"` at the start of a line.
pub fn value<'a>(line: &'a str, key: &str) -> Option<&'a str> {
    let rest = line.strip_prefix(key)?.trim_start_matches(' ').strip_prefix('=')?.trim_start_matches(' ').strip_prefix('"')?;
    rest.split_once('"').map(|(v, _)| v)
}
fn light(c: u8) -> f64 {
    let v = c as f64 / 255.0;
    if v <= 0.04045 { v / 12.92 } else { ((v + 0.055) / 1.055).powf(2.4) }
}

fn dir() -> String {
    std::env::var("SKERRY_DIR").ok().filter(|s| !s.is_empty()).unwrap_or_else(|| format!("{}/.config/omarchy/skerry", home()))
}
/// The theme, the accent and the ink that reads over it.
fn now() -> Option<(String, String, &'static str)> {
    let theme = std::fs::read_to_string(format!("{}/.local/state/omarchy/current/theme/colors.toml", home())).unwrap_or_default();
    let chosen = std::fs::read_to_string(format!("{}/accent", dir())).unwrap_or_default();
    let chosen = chosen.trim_end_matches('\n');
    let c = Some(chosen).filter(|c| hex6(c)).or_else(|| theme.lines().filter_map(|l| value(l, "accent")).find(|c| hex6(c)))?.to_string();
    let part = |i: usize| light(u8::from_str_radix(&c[i..i + 2], 16).unwrap_or(0));
    // The same sum as Look.qml: dark ink over a light colour.
    let ink = if 0.2126 * part(1) + 0.7152 * part(3) + 0.0722 * part(5) > 0.26 { "#10121c" } else { "#ffffff" };
    Some((theme, c, ink))
}
pub fn paint() -> Option<crate::programs::Paint> {
    let (theme, c, ink) = now()?;
    crate::programs::Paint::new(&theme, &c, ink)
}

pub fn run() -> i32 {
    let dir = dir();
    let _ = std::fs::create_dir_all(&dir);
    let Some((theme, c, ink)) = now() else { return 0 };
    if let Some(p) = crate::programs::Paint::new(&theme, &c, ink) {
        crate::programs::dress(&p);
    }
    let four = format!(":root {{ --accent-bg-color: {c}; --accent-fg-color: {ink}; --accent-color: color-mix(in srgb, {c} 86%, var(--window-fg-color)); }}\n");
    let mut three = format!("@define-color skerry_accent {c};\n@define-color skerry_accent_text {ink};\n@define-color theme_selected_bg_color {c};\n@define-color theme_selected_fg_color {ink};\n");
    // GTK 3 cannot ask whether the theme is light: there the lists are lighter than the window, not darker.
    if theme.lines().any(|l| value(l, "mode") == Some("light")) {
        three += "@define-color skerry_page mix(@skerry_bg, #ffffff, 0.65);\n@define-color skerry_raised mix(@skerry_bg, #ffffff, 0.75);\n@define-color skerry_bar @skerry_bg;\n";
    }
    for (name, text) in [("gtk4-accent.css", four), ("gtk3-accent.css", three)] {
        let file = format!("{dir}/{name}");
        if std::fs::read(&file).is_ok_and(|old| old == text.as_bytes()) {
            continue;
        }
        let _ = save(Path::new(&file), text.as_bytes(), ".new");
    }
    0
}
