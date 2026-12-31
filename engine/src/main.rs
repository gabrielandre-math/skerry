//! The engine of the wallpaper manager. The window calls it, it answers in one JSON line each time and leaves: nothing stays running.
mod family;
mod look;
mod media;
mod net;
mod shelf;

use serde_json::{Value, json};
use std::io::{Read, Write};

/// A reason the window knows how to say, and the detail for whoever looks deeper.
#[derive(Debug)]
pub struct Fail(pub &'static str, pub String);
pub type Res<T> = Result<T, Fail>;
impl From<std::io::Error> for Fail {
    fn from(e: std::io::Error) -> Self {
        Fail(if e.raw_os_error() == Some(28) { "space" } else { "other" }, e.to_string())
    }
}
pub fn fail<T>(why: &'static str) -> Res<T> {
    Err(Fail(why, String::new()))
}

pub fn say(v: Value) {
    let mut o = std::io::stdout().lock();
    // A window that closed no longer listens: there is nobody left to work for.
    if writeln!(o, "{v}").and_then(|_| o.flush()).is_err() {
        std::process::exit(0);
    }
}
pub fn done(undo: Value) -> Res<()> {
    say(json!({ "ok": true, "undo": undo }));
    Ok(())
}
fn stdin() -> Res<String> {
    let mut s = String::new();
    std::io::stdin().lock().take(1 << 20).read_to_string(&mut s)?;
    Ok(s.trim().to_string())
}
fn stdin_json() -> Res<Value> {
    serde_json::from_str(&stdin()?).map_err(|e| Fail("other", e.to_string()))
}

fn work(a: &[&str]) -> Res<()> {
    match a {
        ["themes"] => shelf::themes(),
        ["list", place] => shelf::list(place),
        ["queue"] => shelf::queue(),
        ["import", place, file] => shelf::import(place, file),
        ["download", place] => shelf::fetch(place, stdin_json()?),
        ["search", source, least, words] => net::search(source, least.parse().unwrap_or(1920), words, None),
        ["alike", source, least, place, key] => net::alike(source, least.parse().unwrap_or(1920), place, key),
        ["preview", video] => media::preview(video),
        ["net-preview"] => net::preview(stdin_json()?),
        ["take", place, key] => shelf::remove(place, key),
        ["delete", key] => shelf::erase(key),
        ["back", rest @ ..] => shelf::back(rest),
        ["hide", theme, key] => shelf::hide(theme, key, true),
        ["show", theme, key] => shelf::hide(theme, key, false),
        ["order", place, keys @ ..] => shelf::order(place, keys),
        ["name", key, name] => shelf::rename(key, name),
        ["in", key, themes] => shelf::put_in(key, themes),
        ["open", theme, key] => shelf::opens_with(theme, key),
        ["remember", theme, path] => shelf::remember(theme, path),
        ["places"] => shelf::places(),
        ["folder", path] => shelf::folder(path),
        ["sources"] => net::sources(),
        ["key", source] => net::keep_key(source, &stdin()?),
        ["sweep"] => {
            shelf::sweep();
            media::sweep_cache();
            done(json!([]))
        }
        _ => {
            eprintln!("usage: skerry-wallpapers-engine themes | list | queue | import | download | search | alike | preview | take | delete | back | hide | show | order | name | in | open | places | folder | sources | key | sweep");
            std::process::exit(2)
        }
    }
}

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let a: Vec<&str> = args.iter().map(String::as_str).collect();
    if let Err(Fail(why, detail)) = work(&a) {
        say(json!({ "ok": false, "error": why, "detail": detail }));
        std::process::exit(1);
    }
}
