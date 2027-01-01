// How far a job on files is, told to the window one JSON line at a time, and what the window answers while it runs:
// "stop", or what to do with a name that is taken. Away from a window all of this stays quiet.
use crate::util::emit;
use serde_json::{Value, json};
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering::Relaxed};
use std::sync::mpsc::{Receiver, channel};
use std::sync::{Mutex, OnceLock};
use std::time::{Duration, Instant};

static LIVE: AtomicBool = AtomicBool::new(false);
static STOP: AtomicBool = AtomicBool::new(false);
static AT: AtomicU64 = AtomicU64::new(0);
static OF: AtomicU64 = AtomicU64::new(0);
static DONE: AtomicU64 = AtomicU64::new(0);
static ALL: AtomicU64 = AtomicU64::new(0);
static LAST: Mutex<Option<Instant>> = Mutex::new(None);
static SAID: OnceLock<Mutex<Receiver<String>>> = OnceLock::new();

extern "C" fn halt(_: libc::c_int) {
    STOP.store(true, Relaxed);
}

/// From here on the window listens. Its going away is an order to stop, so that nothing is left half done.
pub fn begin() {
    LIVE.store(true, Relaxed);
    let (tx, rx) = channel();
    let _ = SAID.set(Mutex::new(rx));
    for s in [libc::SIGTERM, libc::SIGHUP, libc::SIGINT] {
        unsafe { libc::signal(s, halt as *const () as libc::sighandler_t) };
    }
    std::thread::spawn(move || {
        for line in std::io::stdin().lines().map_while(Result::ok) {
            if line.trim() == "stop" {
                STOP.store(true, Relaxed);
            }
            if tx.send(line).is_err() {
                return;
            }
        }
        STOP.store(true, Relaxed);
    });
}
/// The next thing the window says. None once it is gone, or when there is no window.
pub fn heard() -> Option<String> {
    SAID.get()?.lock().ok()?.recv().ok()
}
pub fn live() -> bool {
    LIVE.load(Relaxed)
}
pub fn stopped() -> bool {
    STOP.load(Relaxed)
}
/// More to do than was known.
pub fn expect(items: u64, bytes: u64) {
    ALL.fetch_add(items, Relaxed);
    OF.fetch_add(bytes, Relaxed);
}
pub fn bytes(n: u64, name: &str) {
    AT.fetch_add(n, Relaxed);
    tell(name);
}
pub fn item(name: &str) {
    DONE.fetch_add(1, Relaxed);
    tell(name);
}
/// How far something is that another program does.
pub fn reached(at: u64, name: &str) {
    AT.store(at.min(OF.load(Relaxed)), Relaxed);
    tell(name);
}
/// Eight times a second at most.
pub fn tell(name: &str) {
    if !live() {
        return;
    }
    let Ok(mut last) = LAST.lock() else { return };
    if last.is_some_and(|t| t.elapsed() < Duration::from_millis(125)) {
        return;
    }
    *last = Some(Instant::now());
    emit(&json!({ "at": AT.load(Relaxed), "of": OF.load(Relaxed), "done": DONE.load(Relaxed), "all": ALL.load(Relaxed), "name": name }));
}
/// A question, and its answer. None when it is to stop.
pub fn ask(q: Value) -> Option<String> {
    if stopped() || !emit(&json!({ "ask": q })) {
        return None;
    }
    heard().filter(|a| a.trim() != "stop" && !stopped())
}
