//! The gadgets of the desktop, for the assistant: what is on them, and the small things it can do to them at once, without
//! handing out any work. The shell holds the data, so everything goes through its one door.
use crate::assistant::{cut, many, object, word};
use crate::guard::words as texts;
use crate::repair::text;
use crate::util::{capture, home, read};
use serde_json::{Value, json};
use std::process::Command;
use std::time::Duration;

const DEEDS: [&str; 20] = ["todo_add", "todo_done", "todo_drop", "event_add", "event_drop", "note_add", "note_write", "focus_start", "timer_start", "timer_stop", "count_add", "count_drop", "habit_add", "habit_mark", "habit_drop", "zone_add", "zone_drop", "gadget_put", "gadget_drop", "board_drop"];

fn door(args: &[&str]) -> Option<String> {
    let r = capture(Command::new("omarchy-shell").arg("gadgets").args(args), Duration::from_secs(4))?;
    r.0.then(|| String::from_utf8_lossy(&r.1).trim().to_string())
}
fn act(a: &Value) -> Option<bool> { door(&["act", &a.to_string()]).map(|s| s == "ok") }

/// The note may hold anything, so it is only read out when it is what is being talked about.
fn about_note(ask: &str) -> bool {
    let a = ask.to_lowercase();
    a.split(|c: char| !c.is_alphanumeric()).any(|w| ["note", "notes", "nota", "notas", "anote", "anotei", "anotado", "anotação", "anotações"].contains(&w)) // pt
}
/// What is on the desktop now, in lines. Empty when the shell does not answer.
pub fn facts(ask: &str) -> String {
    let Some(v) = door(&["facts"]).and_then(|s| serde_json::from_str::<Value>(&s).ok()) else { return String::new() };
    let note = if about_note(ask) { read(&format!("{}/.local/state/skerry/note.txt", home())) } else { String::new() };
    told(&v, &note)
}
fn told(v: &Value, note: &str) -> String {
    let all = |k: &str| v[k].as_array().cloned().unwrap_or_default();
    let names = |k: &str| all(k).iter().filter_map(Value::as_str).map(String::from).collect::<Vec<_>>().join(", ");
    let at = |i: &Value| [text(i, "day"), text(i, "time")].into_iter().filter(|s| !s.is_empty()).collect::<Vec<_>>().join(" ");
    let mut out = format!("gadgets on it: {}\nothers that can be put there: {}\n", names("on"), names("can"));
    let mut part = |name: &str, lines: Vec<String>| if !lines.is_empty() { out += &format!("{name}:\n{}\n", lines.iter().map(|l| format!("- {l}")).collect::<Vec<_>>().join("\n")) };
    part("to-dos", all("todos").iter().map(|t| format!("{}{}{}", cut(&text(t, "text"), 160), Some(at(t)).filter(|a| !a.is_empty()).map(|a| format!(" ({a})")).unwrap_or_default(), if t["done"] == true { ", done" } else if t["late"] == true { ", late" } else { "" })).collect());
    part("calendar of this computer", all("events").iter().map(|e| format!("{} {}", at(e), cut(&text(e, "title"), 120))).collect());
    part("countdowns", all("counts").iter().map(|c| format!("{}: {}, {} days left", cut(&text(c, "title"), 60), text(c, "day"), c["left"])).collect());
    part("habits", all("habits").iter().map(|h| format!("{}: {}, {} days in a row", cut(&text(h, "title"), 40), if h["today"] == true { "done today" } else { "not yet today" }, h["streak"])).collect());
    part("places of the world clock", all("zones").iter().map(|z| format!("{} ({})", text(z, "name"), text(z, "zone"))).collect());
    part("boards", all("boards").iter().map(|b| text(b, "title")).collect());
    part("what the gadget Now shows", all("now").iter().filter_map(Value::as_str).map(|s| cut(s, 160)).collect());
    if v["timer"].is_object() { out += &format!("timer: {} min left{}\n", v["timer"]["left"], if v["timer"]["focus"] == true { ", of focus" } else { "" }); }
    if v["focused"].as_i64().unwrap_or(0) > 0 { out += &format!("focus today: {} min\n", v["focused"]); }
    if !note.trim().is_empty() { out += &format!("the note:\n{}\n", cut(note, 1500)); }
    out
}

pub fn shape() -> Value {
    many(object(&[("do", json!({ "type": "string", "enum": DEEDS })), ("what", word()), ("day", word()), ("time", word()), ("minutes", json!({ "type": "integer" })), ("zone", word())]))
}
pub fn words() -> &'static str {
    "- gadgets: what to change on the desktop now, only when the person asks for it. It is done at once and needs no part, so never hand out a part for it, and say in `reply` what was done. `what` is the thing itself: the text of a to-do, event, habit or note, the name of what is waited for, a city, the id of a gadget. To finish or remove something, `what` is its name as it is in the facts. `day` as YYYY-MM-DD and `time` as HH:MM, when there are any: a to-do with an hour gives a notice then. todo_*: the to-dos. event_*: the calendar of this computer, and not the one of an account. note_add writes below what is there and note_write replaces all of it, keeping what the person did not ask to remove. focus_start also silences notices; `minutes` for it and for timer_start. count_*: days until a date, with `day`. habit_*: something for every day, habit_mark when it was done. zone_*: the hour in another place, with its IANA name in `zone`. gadget_put and gadget_drop: one from the lists in the facts. board_drop: a board. What does not apply is empty, 0 for `minutes`.\n- pin: when the person asks for a gadget, card or board of their own on the desktop with something that is not in the lists (a price, a summary, numbers of this computer, what waits in a service), its `name` in at most four words, and in `text` what the board says by itself, in at most two sentences and without talking to the person, or empty when the `shows` of the answer already tell it, since they go to the board too. So that it stays up to date, add a routine whose `words` are exactly that name and whose `task` is to bring it again. Otherwise both empty."
}

/// Does what was asked. What could not be done is told by the words that come back.
pub fn apply(v: &Value) -> Option<String> {
    let all: Vec<&Value> = v.as_array().into_iter().flatten().filter(|a| DEEDS.contains(&text(a, "do").as_str())).take(12).collect();
    let (mut done, mut missed) = (0, None);
    for a in all {
        match act(a) { Some(true) => done += 1, Some(false) => missed = missed.or(Some("g.miss")), None => { missed = Some("g.shut"); break; } }
    }
    missed.filter(|_| done == 0).map(|k| texts().get(k).to_string())
}
/// An answer that stays on the desktop.
pub fn pin(title: &str, says: &str, told: &Value) -> bool {
    let shows = told["shows"].as_array().cloned().unwrap_or_default();
    let (title, said) = (cut(title, 40), if says.is_empty() && shows.is_empty() { text(told, "cause") } else { says.to_string() });
    !title.is_empty() && act(&json!({ "do": "board_put", "what": title, "text": said, "shows": shows, "at": crate::repair::now() })) == Some(true)
}
/// Whether a board of this name is there: then the routine that renews it writes on it.
pub fn pinned(title: &str) -> bool {
    !title.is_empty() && door(&["facts"]).and_then(|s| serde_json::from_str::<Value>(&s).ok()).is_some_and(|v| v["boards"].as_array().into_iter().flatten().any(|b| text(b, "title").to_lowercase() == title.to_lowercase()))
}

pub fn run(args: &[String]) -> i32 {
    match args.iter().map(String::as_str).collect::<Vec<_>>()[..] {
        [] | ["list"] => { let f = facts("note"); print!("{f}"); i32::from(f.is_empty()) }
        ["do", line] => match serde_json::from_str::<Value>(line).ok().as_ref().and_then(act) { Some(true) => 0, Some(false) => 1, None => 3 },
        _ => { eprintln!("usage: gadgets list | do '{{\"do\":\"todo_add\",\"what\":\"...\",\"day\":\"YYYY-MM-DD\",\"time\":\"HH:MM\"}}'\n{}", DEEDS.join(" ")); 2 }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn the_desktop_in_lines() {
        let v = json!({ "on": ["clock"], "can": ["now"], "todos": [{ "text": "Pay", "day": "2026-10-16", "time": "10:00", "late": true }, { "text": "Call", "done": true }], "habits": [{ "title": "Read", "today": false, "streak": 3 }], "timer": { "left": 12, "focus": true } });
        let s = told(&v, "");
        assert!(s.contains("- Pay (2026-10-16 10:00), late\n- Call, done\n") && s.contains("Read: not yet today, 3 days in a row") && s.contains("timer: 12 min left, of focus") && !s.contains("the note"));
        assert!(told(&v, "milk").contains("the note:\nmilk"));
    }
    #[test]
    fn the_note_only_when_it_is_the_subject() {
        assert!(about_note("Organize a nota") && about_note("what is in my notes?") && !about_note("qual a temperatura?") && !about_note("abre o notebook")); // pt
    }
}
