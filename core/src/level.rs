// How much the islands ask of the computer: full, light or low. The word lives in one small file that the bar and Hyprland's
// Lua read too. Here are the lighter forms of a wallpaper, kept apart from the person's own files:
//   ~/.local/state/skerry/paper/light/<mark>/  the picture and loops/<name>.mp4, smaller and at half the frames
//   ~/.local/state/skerry/paper/photo/<mark>/  the picture alone, so that nobody finds a video beside it
// `from` in each of them says which picture it came from.
use crate::util::{home, md5, save, which};
use serde_json::Value;
use std::io::Read;
use std::os::unix::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};

const MOVING: [&str; 7] = ["mp4", "m4v", "mov", "webm", "mkv", "avi", "gif"];
/// How many of each stay. A light copy takes about 15 MB.
const KEPT: usize = 60;

pub fn state() -> String {
    format!("{}/.local/state/skerry", home())
}
pub fn now() -> &'static str {
    match std::fs::read_to_string(format!("{}/level", state())).unwrap_or_default().trim() {
        "light" => "light",
        "low" => "low",
        _ => "full",
    }
}
pub fn set(level: &str) -> bool {
    let _ = std::fs::create_dir_all(state());
    save(Path::new(&format!("{}/level", state())), format!("{level}\n").as_bytes(), ".new").is_ok()
}

fn shelf(kind: &str) -> PathBuf {
    PathBuf::from(state()).join("paper").join(kind)
}
fn text_of(p: &Path, f: fn(&Path) -> Option<&std::ffi::OsStr>) -> String {
    f(p).unwrap_or_default().to_string_lossy().into_owned()
}
pub fn moving(file: &str) -> bool {
    MOVING.contains(&text_of(Path::new(file), Path::extension).to_lowercase().as_str())
}
/// The same for every copy of a file: a theme that is put on again brings new ones.
fn mark(file: &str) -> Option<String> {
    let mut part = Vec::new();
    let f = std::fs::File::open(file).ok()?;
    let size = f.metadata().ok()?.len();
    f.take(256 << 10).read_to_end(&mut part).ok()?;
    part.extend(format!("{size} {}", text_of(Path::new(file), Path::file_stem)).bytes());
    Some(md5(&part)[..16].into())
}
fn place(file: &str) -> Option<PathBuf> {
    let all = PathBuf::from(state()).join("paper");
    let mut rest = Path::new(file).strip_prefix(&all).ok()?.components();
    Some(all.join(rest.next()?).join(rest.next()?))
}
pub fn ours(file: &str) -> bool {
    place(file).is_some()
}
/// The picture that a lighter form was made from, while it is still there.
pub fn origin(file: &str) -> Option<String> {
    let from = std::fs::read_to_string(place(file)?.join("from")).ok()?;
    Path::new(from.trim_end()).is_file().then(|| from.trim_end().into())
}

/// The picture beside a light copy: the same file under one more name, or a copy on another disk.
fn beside(dir: &Path, picture: &str) -> Option<PathBuf> {
    std::fs::create_dir_all(dir).ok()?;
    let to = dir.join(Path::new(picture).file_name()?);
    if !to.is_file() {
        std::fs::hard_link(picture, &to).or_else(|_| std::fs::copy(picture, &to).map(drop)).ok()?;
    }
    note(dir, picture);
    Some(to)
}
fn note(dir: &Path, picture: &str) {
    if std::fs::read_to_string(dir.join("from")).unwrap_or_default().trim_end() != picture {
        let _ = save(&dir.join("from"), format!("{picture}\n").as_bytes(), ".new");
    }
}

fn photo(picture: &str) -> Option<PathBuf> {
    let dir = shelf("photo").join(mark(picture)?);
    if !dir.exists() {
        tidy("photo", &dir);
    }
    if !moving(picture) {
        return beside(&dir, picture);
    }
    // A video of the person with no picture of its own: its first frame.
    let to = dir.join(text_of(Path::new(picture), Path::file_stem) + ".jpg");
    std::fs::create_dir_all(&dir).ok()?;
    if !to.is_file() {
        let _ = Command::new("ffmpeg").args(["-nostdin", "-v", "error", "-y", "-i"]).arg(format!("file:{picture}")).args(["-frames:v", "1", "-q:v", "2", "-update", "1"]).arg(&to).stdout(Stdio::null()).stderr(Stdio::null()).status();
    }
    note(&dir, picture);
    to.is_file().then_some(to)
}

/// What to put on the screen for this picture at the present level. While a light copy is not ready, the video itself.
pub fn form(picture: &str) -> String {
    let p = Path::new(picture);
    let video = if moving(picture) { picture.to_string() } else { p.with_file_name("loops").join(text_of(p, Path::file_stem) + ".mp4").to_string_lossy().into_owned() };
    if !Path::new(&video).is_file() {
        return picture.into();
    }
    match now() {
        "low" => photo(picture).map_or_else(|| picture.into(), |f| f.to_string_lossy().into_owned()),
        "light" if !video.to_lowercase().ends_with(".gif") => {
            let Some(dir) = mark(&video).map(|m| shelf("light").join(m)) else { return video };
            let light = dir.join("loops").join(text_of(Path::new(&video), Path::file_stem) + ".mp4");
            if light.is_file() {
                note(&dir, picture);
                return light.to_string_lossy().into_owned();
            }
            if !dir.join("same").exists() && which("ffmpeg") && let Ok(me) = std::env::current_exe() {
                let mut c = Command::new(me);
                c.args(["light", &video, picture]).stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null());
                unsafe { c.pre_exec(|| { libc::setsid(); Ok(()) }) };
                let _ = c.spawn();
            }
            video
        }
        _ => video,
    }
}

fn lock(path: &Path, wait: bool) -> Option<std::fs::File> {
    use std::os::fd::AsRawFd;
    let f = std::fs::OpenOptions::new().create(true).truncate(false).write(true).open(path).ok()?;
    (unsafe { libc::flock(f.as_raw_fd(), libc::LOCK_EX | if wait { 0 } else { libc::LOCK_NB }) } == 0).then_some(f)
}

/// lighten <video> <picture>: makes the light copy when nobody needs the computer, and puts it on if the picture is still the one in use.
pub fn lighten(args: &[String]) -> i32 {
    let [video, picture] = args else { return 2 };
    let Some(dir) = mark(video).map(|m| shelf("light").join(m)) else { return 1 };
    if std::fs::create_dir_all(dir.join("loops")).is_err() {
        return 1;
    }
    // One of each, and one at a time.
    let Some(_mine) = lock(&dir.join("turn"), false) else { return 0 };
    let Some(_turn) = lock(&shelf("light").join("turn"), true) else { return 1 };
    unsafe {
        libc::nice(19);
        libc::syscall(libc::SYS_ioprio_set, 1, 0, 3 << 13);
    }
    let name = text_of(Path::new(video), Path::file_stem);
    let to = dir.join("loops").join(format!("{name}.mp4"));
    if !to.is_file() && !dir.join("same").exists() {
        let input = format!("file:{video}");
        let said = Command::new("ffprobe").args(["-v", "error", "-select_streams", "v:0", "-show_entries", "stream=width,height,avg_frame_rate", "-of", "json", &input]).stdin(Stdio::null()).output();
        let v: Value = said.ok().and_then(|o| serde_json::from_slice(&o.stdout).ok()).unwrap_or_default();
        let v = &v["streams"][0];
        let (w, h) = (v["width"].as_f64().unwrap_or(0.0), v["height"].as_f64().unwrap_or(0.0));
        let Some((over, under)) = v["avg_frame_rate"].as_str().and_then(|r| r.split_once('/')).and_then(|(a, b)| Some((a.parse::<u32>().ok()?, b.parse::<u32>().ok()?))).filter(|(a, b)| *a > 0 && *b > 0 && w > 1.0 && h > 1.0) else { return 1 };
        // Whole halves, so that no frame lasts longer than its neighbour.
        let mut half = 1;
        while over as f64 / under as f64 / half as f64 > 31.0 {
            half *= 2;
        }
        let k = (1920.0 / w).max(1080.0 / h).min(1.0);
        if half == 1 && k > 0.95 {
            let _ = std::fs::write(dir.join("same"), "");
        } else {
            let even = |n: f64| ((n * k / 2.0).round() * 2.0) as u32;
            let part = dir.join("part.mp4");
            let beat = ((over as f64 / under as f64 / half as f64).round() as u32).max(1).to_string();
            let threads = std::thread::available_parallelism().map_or(2, |n| n.get() / 2).clamp(1, 4).to_string();
            let done = Command::new("ffmpeg").args(["-nostdin", "-v", "error", "-y", "-threads", &threads, "-i", &input, "-map", "0:v:0", "-an", "-sn", "-dn", "-vf"])
                .arg(format!("fps={over}/{},scale={}:{}:flags=lanczos,setsar=1,format=yuv420p", under * half, even(w), even(h)))
                .args(["-c:v", "libx264", "-preset", "medium", "-crf", "20", "-refs", "1", "-bf", "0", "-g", &beat, "-maxrate", "14M", "-bufsize", "20M", "-threads", &threads])
                .args(["-color_primaries", "bt709", "-color_trc", "bt709", "-colorspace", "bt709", "-map_metadata", "-1", "-movflags", "+faststart"]).arg(&part).stdin(Stdio::null()).status();
            if !done.is_ok_and(|s| s.success()) || std::fs::rename(&part, &to).is_err() {
                let _ = std::fs::remove_file(part);
                return 1;
            }
            if moving(picture) { note(&dir, picture) } else { let _ = beside(&dir, picture); }
        }
    }
    tidy("light", &dir);
    crate::command::dress().err().unwrap_or(0)
}

/// The oldest go when there are too many, never the one on the screen.
fn tidy(kind: &str, mine: &Path) {
    let used = std::fs::read_link(format!("{}/.local/state/omarchy/current/background", home())).unwrap_or_default();
    let mut all: Vec<_> = std::fs::read_dir(shelf(kind)).into_iter().flatten().flatten().filter(|e| e.path().is_dir()).filter_map(|e| Some((e.metadata().ok()?.modified().ok()?, e.path()))).collect();
    all.sort();
    let extra = all.len().saturating_sub(KEPT);
    for (_, d) in all.into_iter().take(extra).filter(|(_, d)| d != mine && !used.starts_with(d)) {
        let _ = std::fs::remove_dir_all(d);
    }
}
