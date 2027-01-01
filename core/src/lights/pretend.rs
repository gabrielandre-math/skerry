// Pretend devices, for a rehearsal: a file says which there are, and another keeps what was painted on them.
use super::{Lamp, Tones};
use crate::util::read;
use serde_json::{Value, json};
use std::io::{self, Write};
use std::path::PathBuf;
use std::time::Duration;

pub struct Pretend { file: PathBuf, id: String }
impl Pretend {
    pub fn new(file: PathBuf, id: &str) -> Pretend { Pretend { file, id: id.into() } }
    fn note(&self, what: &str) -> io::Result<()> {
        let mut to = self.file.clone().into_os_string();
        to.push(".frames");
        writeln!(std::fs::OpenOptions::new().create(true).append(true).open(to)?, "{} {what}", self.id)
    }
    fn change(&self, now: Value) -> io::Result<()> {
        let mut all: Value = serde_json::from_str(&read(&self.file.to_string_lossy()))?;
        for d in all["devices"].as_array_mut().into_iter().flatten().filter(|d| d["id"] == self.id.as_str()) { d["now"] = now.clone() }
        crate::util::save(&self.file, serde_json::to_string_pretty(&all)?.as_bytes(), ".new")
    }
    /// A whole keyboard of pretend: what it answers is under "board", the light and the keys of each layer.
    pub fn control(&self, words: &[&str]) -> Option<Value> {
        let mut all: Value = serde_json::from_str(&read(&self.file.to_string_lossy())).ok()?;
        let board = all["devices"].as_array_mut()?.iter_mut().find(|d| d["id"] == self.id.as_str())?.get_mut("board")?;
        match words {
            ["light", _] => return Some(board["light"].clone()),
            ["keys", _, layer] => return Some(json!({ "keys": board["layers"].get(layer.parse::<usize>().ok()?)?["keys"] })),
            ["light", _, how] => for (k, v) in serde_json::from_str::<Value>(how).ok()?.as_object()? { board["light"][k] = v.clone() },
            ["key", _, layer, row, column, does] => {
                let at = |k: &Value| k["row"].to_string() == *row && k["column"].to_string() == *column;
                board["layers"].get_mut(layer.parse::<usize>().ok()?)?["keys"].as_array_mut()?.iter_mut().find(|k| at(k))?["does"] = serde_json::from_str(does).ok()?;
            }
            _ => return None,
        }
        crate::util::save(&self.file, all.to_string().as_bytes(), ".new").ok()?;
        Some(json!({ "ok": true }))
    }
    fn now(&self) -> Value {
        let all: Value = serde_json::from_str(&read(&self.file.to_string_lossy())).unwrap_or_default();
        all["devices"].as_array().into_iter().flatten().find(|d| d["id"] == self.id.as_str()).map(|d| d["now"].clone()).unwrap_or_default()
    }
}
impl Lamp for Pretend {
    fn look(&mut self) -> io::Result<Option<Value>> { let n = self.now(); Ok((n["mode"] != "off").then_some(n)) }
    fn start(&mut self) -> io::Result<()> { self.note("start")?; self.change(json!({ "mode": "follow" })) }
    fn paint(&mut self, tones: &Tones, time: f32) -> io::Result<()> { let [r, g, b] = tones.led(0.0, time); self.note(&format!("{time:.2} #{r:02x}{g:02x}{b:02x}")) }
    fn dark(&mut self) -> io::Result<()> { self.note("dark")?; self.change(json!({ "mode": "off" })) }
    fn give(&mut self, was: &Value) -> io::Result<()> { self.note("give")?; self.change(was.clone()) }
    fn every(&self) -> Duration { Duration::from_millis(100) }
}
