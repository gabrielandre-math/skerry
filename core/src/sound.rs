// sound <event> <folder of the sounds>: decides whether what changed is worth a sound, plays it and ends.
// `look` only takes note of how things are now, so that the first change has a before.
use crate::files::unquote;
use crate::util::{home, save};
use std::os::unix::fs::DirBuilderExt;
use std::os::unix::process::CommandExt;
use std::path::Path;
use std::time::{Duration, SystemTime};

struct Notes { dir: String, trash: String }

fn names(dir: &str) -> impl Iterator<Item = std::fs::DirEntry> {
    std::fs::read_dir(dir).into_iter().flatten().flatten()
}

impl Notes {
    /// What was noted last time, and the new note in its place.
    fn before(&self, name: &str, now: &str) -> Option<String> {
        let path = format!("{}/sound-{name}", self.dir);
        let old = std::fs::read(&path).ok().map(|b| String::from_utf8_lossy(&b).into_owned());
        let _ = save(Path::new(&path), now.as_bytes(), ".new");
        old
    }

    /// Where the first things in the trash came from; nothing when it is empty.
    fn thrown(&self) -> String {
        names(&format!("{}/files", self.trash)).take(60).map(|e| {
            let info = std::fs::read(format!("{}/info/{}.trashinfo", self.trash, e.file_name().to_string_lossy())).unwrap_or_default();
            info.split(|c| *c == b'\n').find_map(|l| l.strip_prefix(b"Path=")).map_or_else(|| "?".into(), |p| unquote(p).to_string_lossy().into_owned())
        }).collect::<Vec<_>>().join("\n")
    }

    fn emptied(&self) -> bool {
        let old = self.before("trash", &self.thrown()).unwrap_or_default();
        // Things put back where they were also leave the trash empty, and in silence.
        !old.is_empty() && self.thrown().is_empty() && !old.split('\n').any(|p| p.starts_with('/') && Path::new(p).symlink_metadata().is_ok())
    }

    fn plugged(&self) -> bool {
        let now = names("/sys/bus/usb/devices").filter(|e| !e.file_name().to_string_lossy().contains(':')).count();
        self.before("device", &now.to_string()).is_some_and(|old| now > old.parse().unwrap_or(0))
    }

    fn pictured(&self) -> bool {
        let dir = std::env::var("OMARCHY_SCREENSHOT_DIR").ok().filter(|s| !s.is_empty()).unwrap_or_else(|| format!("{}/Pictures/Screenshots", home()));
        let Some((when, name)) = names(&dir).filter_map(|e| Some((std::fs::metadata(e.path()).ok()?.modified().ok()?, e.file_name().to_string_lossy().into_owned()))).max_by_key(|(t, _)| *t) else { return false };
        recent(when, 3.0) && self.before("shot", &name).as_deref() != Some(&name)
    }

    /// The notice that comes along with another sound, or right after another notice, says nothing.
    fn quiet(&self, event: &str) -> bool {
        let path = format!("{}/sound-played", self.dir);
        if event == "notice" && std::fs::metadata(&path).and_then(|m| m.modified()).is_ok_and(|t| recent(t, 1.5)) {
            return true;
        }
        let _ = std::fs::write(path, "");
        false
    }
}

fn recent(t: SystemTime, seconds: f64) -> bool {
    SystemTime::now().duration_since(t).unwrap_or(Duration::ZERO).as_secs_f64() < seconds
}

pub fn run(args: &[String]) -> i32 {
    let [event, folder] = args else {
        eprintln!("sound: look|notice|sample|trash|device|shot <folder of the sounds>");
        return 1;
    };
    let data = std::env::var("XDG_DATA_HOME").unwrap_or_else(|_| format!("{}/.local/share", home()));
    let n = Notes { dir: format!("{}/skerry", std::env::var("XDG_RUNTIME_DIR").unwrap_or_else(|_| "/tmp".into())), trash: format!("{data}/Trash") };
    let _ = std::fs::DirBuilder::new().recursive(true).mode(0o700).create(&n.dir);
    let play = match event.as_str() {
        "look" => {
            (n.emptied(), n.plugged(), n.pictured());
            false
        }
        "notice" | "sample" => true,
        "trash" => n.emptied(),
        "device" => n.plugged(),
        "shot" => n.pictured(),
        _ => return 1,
    };
    if !play || n.quiet(event) {
        return 0;
    }
    let file = format!("{folder}/{}.wav", if event == "sample" { "notice" } else { event });
    let e = std::process::Command::new("pw-play").args(["--media-role=Notification", "--volume=0.7", &file]).exec();
    eprintln!("sound: pw-play: {e}");
    1
}
