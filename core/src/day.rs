// What the person finds when they arrive: since when they were away and what happened in the meantime, from what this computer
// already keeps. The brief of the day is asked for here too, once, so that it is on its way while the screen comes up.
use crate::repair::{load, now, text};
use crate::util::{capture, home, read, save};
use crate::{assistant, guard, history};
use serde_json::{Value, json};
use std::path::PathBuf;
use std::process::Command;
use std::time::Duration;

/// Nothing older than this is news.
const FAR: i64 = 3 * 86400;

fn file() -> PathBuf {
    PathBuf::from(home()).join(".local/state/skerry/day.json")
}
fn kept() -> Value {
    Some(load(&file())).filter(Value::is_object).unwrap_or_else(|| json!({}))
}
fn mark(key: &str, v: Value) {
    let mut all = kept();
    all[key] = v;
    let _ = std::fs::create_dir_all(file().parent().unwrap_or(&PathBuf::from("/")));
    let _ = save(&file(), all.to_string().as_bytes(), ".new");
}
fn booted() -> i64 {
    now() - read("/proc/uptime").split('.').next().and_then(|s| s.parse::<i64>().ok()).unwrap_or(0)
}

/// When the person left: when the screen was locked, or, with the computer off since then, the last sign of life before it.
/// Nothing, on the first time of all: nobody was away from a computer that has just been set up.
fn left(marked: i64, start: i64, last: Option<i64>, now: i64) -> i64 {
    let at = if marked > start { marked } else { last.unwrap_or(marked).max(marked) };
    if at <= 0 { 0 } else { at.clamp(now - FAR, now) }
}

/// Who called while nobody was there, the one who called most first. What was said stays where it is.
fn callers(all: &[Value], from: i64) -> Vec<Value> {
    let mut met: Vec<(String, String, i64)> = Vec::new();
    for n in all {
        let t = n["ts"].as_f64().unwrap_or(0.0);
        let own = text(n, "app");
        if (if t > 1e11 { t / 1000.0 } else { t }) < from as f64 || own.starts_with("omarchy") || own.starts_with("oma") || own == "notify-send" { continue; }
        let name = Some(text(n, "source")).filter(|s| !s.is_empty()).unwrap_or(own.clone());
        if name.is_empty() { continue; }
        match met.iter_mut().find(|m| m.0 == name) {
            Some(m) => m.2 += 1,
            None => met.push((name, Some(text(n, "appIcon")).filter(|s| !s.is_empty()).unwrap_or(own), 1)),
        }
    }
    met.sort_by_key(|m| -m.2);
    met.into_iter().take(6).map(|(name, icon, n)| json!({ "name": name, "icon": icon, "n": n })).collect()
}

fn page() -> Value {
    let from = left(kept()["left"].as_i64().unwrap_or(0), booted(), history::last_before(booted()), now());
    let news = if from > 0 { from } else { now() };
    let after = |v: &Value| v["at"].as_i64().unwrap_or(0) >= news;
    let history = load(&PathBuf::from(home()).join(".local/state/omarchy/notifications/history.json"));
    let notices = history.as_array().cloned().unwrap_or_else(|| ["items", "entries", "history", "notifications"].iter().find_map(|k| history[*k].as_array().cloned()).unwrap_or_default());
    // What fell and was put right is told once, as put right.
    let did: Vec<Value> = history::done().into_iter().filter(after).take(4).collect();
    let fell: Vec<Value> = guard::list_of().into_iter().filter(|a| after(a) && !history::mended(a)).take(3).map(|a| json!({ "at": a["at"], "title": a["title"], "times": a["times"], "open": a["done"] == "alone" || a["done"] == "reopened" || a["done"] == "open" })).collect();
    json!({ "since": from, "booted": booted(), "callers": callers(&notices, news), "did": did, "fell": fell, "brief": assistant::day(false) })
}

/// Whether the answer is one of a lock that works.
fn answers(said: &str) -> bool {
    serde_json::from_str::<Value>(said.trim()).is_ok_and(|v| v["locked"].is_boolean())
}

/// A computer must always be able to lock. When our screen is on and the lock does not answer, the one of Omarchy comes back.
pub fn door() -> bool {
    let shell: Value = serde_json::from_str(&read(&format!("{}/.config/omarchy/shell.json", home()))).unwrap_or_default();
    if !shell["plugins"].as_array().is_some_and(|p| p.iter().any(|x| x["id"] == "io.github.gabrielandre-math.skerry-lock")) { return true; }
    let said = |cmd: &str, args: &[&str]| capture(Command::new(cmd).args(args), Duration::from_secs(4)).map(|(_, o, _)| String::from_utf8_lossy(&o).into_owned()).unwrap_or_default();
    for turn in 0..5 {
        if turn > 0 { std::thread::sleep(Duration::from_secs(2)); }
        if answers(&said("omarchy-shell", &["lock", "status"])) { return true; }
    }
    // Without a shell there is nothing to repair here.
    if said("omarchy-shell", &["shell", "ping"]).trim().is_empty() { return true; }
    said("omarchy-plugin-disable", &["io.github.gabrielandre-math.skerry-lock"]);
    said("omarchy-plugin-enable", &["omarchy.lock"]);
    false
}

pub fn run(args: &[&str]) -> i32 {
    match args {
        ["left"] => mark("left", json!(now())),
        ["seen"] => mark("seen", json!(now())),
        ["door"] => return i32::from(!door()),
        ["open"] => { let ask = assistant::day(true); let mut p = page(); p["brief"] = json!(ask); println!("{p}"); }
        _ => println!("{}", page()),
    }
    0
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn away_starts_when_the_screen_locked_or_the_computer_stopped() {
        assert_eq!(left(900, 500, Some(480), 1000), 900);
        assert_eq!(left(300, 500, Some(480), 1000), 480);
        assert_eq!(left(300, 500, None, 1000), 300);
        assert_eq!(left(0, 500, None, 100000), 0);
        assert_eq!(left(1, 2, None, 10_000_000), 10_000_000 - FAR);
    }
    #[test]
    fn a_lock_that_works_says_whether_it_is_locked() {
        assert!(answers("{\"locked\":false,\"requested\":false}\n"));
        assert!(!answers(""));
        assert!(!answers("Target not found."));
        assert!(!answers("{}"));
    }
    #[test]
    fn who_called_and_how_often() {
        let all = vec![json!({"app":"Chat","source":"","ts":200,"appIcon":"chat"}), json!({"app":"Chat","source":"","ts":300,"appIcon":"chat"}), json!({"app":"Browser","source":"mail.example","ts":300000000000000f64,"appIcon":""}), json!({"app":"omarchy-action","ts":400}), json!({"app":"Chat","ts":50})];
        let c = callers(&all, 100);
        assert_eq!(c.len(), 2);
        assert_eq!((text(&c[0], "name"), c[0]["n"].as_i64()), ("Chat".into(), Some(2)));
        assert_eq!((text(&c[1], "name"), text(&c[1], "icon")), ("mail.example".into(), "Browser".into()));
    }
}
