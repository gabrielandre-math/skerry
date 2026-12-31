//! Videos: measuring, choosing the part that repeats best, and preparing it for these screens. The files come from anywhere, so
//! ffmpeg reads only local files of known kinds, always with a list of arguments and a time limit.
use crate::{Fail, Res, fail, look, say, shelf};
use serde_json::{Value, json};
use std::{
    ffi::OsString,
    fs,
    io::{BufRead, BufReader, Read},
    os::unix::process::CommandExt,
    path::{Path, PathBuf},
    process::{Command, Stdio},
    sync::mpsc,
    time::Duration,
};

const KINDS: &str = "mov,mp4,matroska,webm,ogg,avi,gif,mpegts,flv";
/// The longest stretch kept from a file of the user, and from one that was found in a search.
pub const LONGEST: f64 = 120.0;
pub const PART: f64 = 30.0;

pub struct Probe {
    pub w: u32,
    pub h: u32,
    pub fps: (u32, u32),
    pub length: f64,
    codec: String,
    pixels: String,
    transfer: String,
    refs: i64,
    between: i64,
}
impl Probe {
    pub fn rate(&self) -> f64 {
        self.fps.0 as f64 / self.fps.1 as f64
    }
}

/// Low priority, on the slower half of a large processor.
pub fn quietly() {
    unsafe {
        libc::nice(19);
        // Disk access only when nobody else wants it.
        libc::syscall(libc::SYS_ioprio_set, 1, 0, 3 << 13);
        let mut set: libc::cpu_set_t = std::mem::zeroed();
        if libc::sched_getaffinity(0, size_of::<libc::cpu_set_t>(), &mut set) == 0 {
            let all: Vec<usize> = (0..libc::CPU_SETSIZE as usize).filter(|i| libc::CPU_ISSET(*i, &set)).collect();
            if all.len() >= 8 {
                let mut half: libc::cpu_set_t = std::mem::zeroed();
                all[all.len() / 2..].iter().for_each(|i| libc::CPU_SET(*i, &mut half));
                libc::sched_setaffinity(0, size_of::<libc::cpu_set_t>(), &half);
            }
        }
    }
}

/// A program that dies together with this one, which is how a cancel in the window stops everything.
pub fn tool(name: &str) -> Command {
    let mut c = Command::new(name);
    c.stdin(Stdio::null()).stderr(Stdio::null());
    unsafe {
        c.pre_exec(|| {
            libc::prctl(libc::PR_SET_PDEATHSIG, libc::SIGKILL);
            Ok(())
        });
    }
    c
}
/// What a program prints, if it ends well and in time.
pub fn output(mut c: Command, seconds: u64) -> Option<Vec<u8>> {
    let child = c.stdout(Stdio::piped()).spawn().ok()?;
    let pid = child.id() as i32;
    let (over, wait) = mpsc::channel::<()>();
    let guard = std::thread::spawn(move || {
        if wait.recv_timeout(Duration::from_secs(seconds)) == Err(mpsc::RecvTimeoutError::Timeout) {
            unsafe { libc::kill(pid, libc::SIGKILL) };
        }
    });
    let o = child.wait_with_output().ok();
    drop(over);
    let _ = guard.join();
    o.filter(|o| o.status.success()).map(|o| o.stdout)
}
fn local(p: &Path) -> OsString {
    let mut s = OsString::from("file:");
    s.push(p);
    s
}
fn source(c: &mut Command, p: &Path, from: Option<f64>, len: Option<f64>) {
    if let Some(s) = from {
        c.args(["-ss", &format!("{s:.4}")]);
    }
    if let Some(t) = len {
        c.args(["-t", &format!("{t:.4}")]);
    }
    c.args(["-protocol_whitelist", "file", "-format_whitelist", KINDS, "-i"]).arg(local(p));
}
fn ffmpeg() -> Command {
    let mut c = tool("ffmpeg");
    c.args(["-nostdin", "-v", "error", "-y"]);
    c
}

pub fn probe(p: &Path) -> Res<Probe> {
    let mut c = tool("ffprobe");
    // The number of references is known only once a frame is decoded.
    c.args(["-v", "error", "-protocol_whitelist", "file", "-format_whitelist", KINDS, "-count_frames", "-read_intervals", "%+#1", "-select_streams", "v:0", "-show_entries",
        "stream=width,height,avg_frame_rate,r_frame_rate,codec_name,pix_fmt,refs,has_b_frames,color_transfer,duration:stream_side_data=rotation:format=duration", "-of", "json"]).arg(local(p));
    let d: Value = output(c, 20).and_then(|o| serde_json::from_slice(&o).ok()).ok_or(Fail("read", String::new()))?;
    let s = &d["streams"][0];
    let n = |v: &Value| v.as_u64().unwrap_or(0) as u32;
    let text = |k: &str| s[k].as_str().unwrap_or("").to_string();
    let (mut w, mut h) = (n(&s["width"]), n(&s["height"]));
    if w == 0 || h == 0 || w > 16384 || h > 16384 {
        return fail("read");
    }
    let turned = s["side_data_list"].as_array().is_some_and(|l| l.iter().any(|x| x["rotation"].as_f64().is_some_and(|r| (r.abs() as i64) % 180 == 90)));
    if turned {
        std::mem::swap(&mut w, &mut h);
    }
    let rate = |k: &str| {
        let t = text(k);
        let (a, b) = t.split_once('/')?;
        let (a, b): (u32, u32) = (a.parse().ok()?, b.parse().ok()?);
        (a > 0 && b > 0).then_some((a, b))
    };
    let seconds = |v: &Value| v.as_str().and_then(|s| s.parse::<f64>().ok());
    Ok(Probe {
        w,
        h,
        fps: rate("avg_frame_rate").or(rate("r_frame_rate")).unwrap_or((30, 1)),
        length: seconds(&s["duration"]).or(seconds(&d["format"]["duration"])).unwrap_or(0.0),
        codec: text("codec_name"),
        pixels: text("pix_fmt"),
        transfer: text("color_transfer"),
        refs: s["refs"].as_i64().unwrap_or(9),
        between: s["has_b_frames"].as_i64().unwrap_or(9),
    })
}

/// Small frames of a stretch, in grey or in colour.
fn frames(p: &Path, from: f64, len: f64, rate: Option<f64>, size: (usize, usize), colour: bool) -> Vec<Vec<u8>> {
    let mut c = ffmpeg();
    source(&mut c, p, Some(from.max(0.0)), Some(len));
    let fps = rate.map(|r| format!("fps={r},")).unwrap_or_default();
    c.args(["-an", "-vf", &format!("{fps}scale={}:{}:flags=area,format={}", size.0, size.1, if colour { "rgb24" } else { "gray" }), "-f", "rawvideo", "pipe:1"]);
    let one = size.0 * size.1 * if colour { 3 } else { 1 };
    output(c, 240).map(|o| o.chunks_exact(one).map(<[u8]>::to_vec).collect()).unwrap_or_default()
}
fn apart(a: &[u8], b: &[u8]) -> f64 {
    a.iter().zip(b).map(|(x, y)| x.abs_diff(*y) as f64).sum::<f64>() / a.len().max(1) as f64
}

/// How the turn from the last frame to the first compares with any other step: about 1 is a step like the others.
fn seam(p: &Path, from: f64, len: f64, fps: f64) -> Option<f64> {
    let pair = 2.6 / fps;
    let first = frames(p, from, pair, None, (240, 135), false);
    let last = frames(p, from + len - pair - 0.02, pair + 0.4, None, (240, 135), false);
    if first.len() < 2 || last.len() < 2 {
        return None;
    }
    let z = last.len();
    let step = (apart(&first[0], &first[1]) + apart(&last[z - 2], &last[z - 1])) / 2.0;
    let jump = apart(&last[z - 1], &first[0]);
    Some(if jump < 0.6 { 1.0 } else { jump / step.max(0.25) })
}

/// The stretch of a found video worth keeping: with no cut of scene, no black, and whose end looks most like its beginning.
fn stretch(p: &Path, length: f64) -> (f64, f64) {
    const RATE: f64 = 4.0;
    let all = frames(p, 0.0, length.min(180.0), Some(RATE), (64, 36), true);
    if all.len() < 12 {
        return (0.0, length.min(PART));
    }
    let steps: Vec<f64> = all.windows(2).map(|w| apart(&w[0], &w[1])).collect();
    let mut sorted = steps.clone();
    sorted.sort_by(f64::total_cmp);
    let limit = (sorted[sorted.len() / 2] * 6.0).max(14.0);
    let dark = |f: &[u8]| f.iter().map(|v| *v as f64).sum::<f64>() / (f.len() as f64) < 5.0;
    let (mut best, mut start) = ((0, 0), 0);
    for i in 0..all.len() {
        let cut = i + 1 == all.len() || steps[i] > limit || dark(&all[i]);
        if cut {
            if i + 1 - start > best.1 - best.0 {
                best = (start, i + 1);
            }
            start = i + 1;
        }
    }
    let (a, b) = best;
    if b - a < 6 {
        return (0.0, length.min(PART));
    }
    // Away from the cut on each side, where there may be a fade.
    let (a, b) = (if a > 0 { a + 1 } else { a }, if b < all.len() { b - 1 } else { b });
    let (least, most) = ((10.0 * RATE) as usize, (PART * RATE) as usize);
    let (mut pick, mut score) = ((a, (b - a).min(most)), f64::MAX);
    for len in (least..=most.min(b - a - 1)).step_by(2) {
        for from in a..b - len {
            let s = apart(&all[from], &all[from + len]) * (1.0 + 0.25 * (most - len) as f64 / most as f64);
            if s < score {
                (pick, score) = ((from, len), s);
            }
        }
    }
    (pick.0 as f64 / RATE, pick.1 as f64 / RATE)
}

/// The sharpness that is really there, from three moments of the file at its full size.
pub fn detail(p: &Path, m: &Probe) -> f32 {
    let (w, h) = (m.w as usize / 2 * 2, m.h as usize / 2 * 2);
    let mut all: Vec<f32> = [0.2, 0.5, 0.8].iter().filter_map(|k| {
        let mut c = ffmpeg();
        source(&mut c, p, Some(m.length * k), Some(0.5));
        c.args(["-an", "-frames:v", "1", "-vf", &format!("crop={w}:{h}:0:0,format=gray"), "-f", "rawvideo", "pipe:1"]);
        output(c, 30).filter(|o| o.len() >= w * h).map(|o| look::detail(&o, w, h))
    }).collect();
    all.sort_by(f32::total_cmp);
    all.get(all.len() / 2).copied().unwrap_or(0.0)
}

pub struct Made {
    pub video: PathBuf,
    pub still: PathBuf,
    pub facts: Value,
    pub remark: &'static str,
}

/// Leaves `v.mp4` and `f.jpg` in `into`. `found` is a file that came from a search, from which only the best part is kept.
pub fn prepare(p: &Path, into: &Path, found: bool) -> Res<Made> {
    let m = probe(p)?;
    if m.length < 0.4 {
        return fail("short");
    }
    say(json!({ "stage": "measure", "done": 0 }));
    let (from, len) = if found { stretch(p, m.length) } else { (0.0, m.length.min(LONGEST)) };
    let whole = from == 0.0 && (len - m.length).abs() < 0.05;
    let rate = m.rate();
    let (fps, rate_text) = if rate > 60.5 { (60.0, "60".to_string()) } else { (rate, format!("{}/{}", m.fps.0, m.fps.1)) };
    // Just enough to cover the largest screen dot for dot, and never larger than it was.
    let need = shelf::screens().iter().map(|(w, h)| (*w as f64 / m.w as f64).max(*h as f64 / m.h as f64)).fold(0.0, f64::max);
    let k = if need > 0.0 { need.min(1.0) } else { (3200.0 / m.w as f64).min(1800.0 / m.h as f64).min(1.0) };
    let even = |v: u32| ((v as f64 * k / 2.0 + 1e-6).round() as u32 * 2).max(2);
    let (w, h) = (even(m.w), even(m.h));
    let total = (len * fps + 1e-3) as u32;
    let closed = seam(p, from, len, rate).is_some_and(|s| s <= 2.0);
    let fade = if closed || len < 1.6 { 0 } else { ((len / 4.0).min(1.2) * fps).round() as u32 };
    let count = total - fade;
    let (video, still) = (into.join("v.mp4"), into.join("f.jpg"));
    let mut c = ffmpeg();
    c.args(["-nostats", "-progress", "pipe:1"]);
    let light = m.codec == "h264" && m.pixels == "yuv420p" && m.refs == 1 && m.between == 0 && k == 1.0 && rate <= 60.5;
    if closed && whole && light {
        // It is already as light as it would come out: the same picture, without a new compression.
        source(&mut c, p, None, None);
        c.args(["-map", "0:v:0", "-c", "copy"]);
    } else {
        let bright = if matches!(m.transfer.as_str(), "smpte2084" | "arib-std-b67") { "zscale=t=linear:npl=100,format=gbrpf32le,zscale=p=bt709,tonemap=hable:desat=0,zscale=t=bt709:m=bt709:r=tv," } else { "" };
        let base = format!("fps={rate_text},{bright}scale={w}:{h}:flags=lanczos:out_color_matrix=bt709:out_range=tv,setsar=1,format=yuv420p");
        source(&mut c, p, Some(from), Some(len));
        let chain = if fade > 0 {
            // The end dissolves into the beginning, counted in frames so that not one is left over at the turn.
            let sec = fade as f64 / fps;
            source(&mut c, p, Some(from), Some(sec + 0.4));
            format!("[0:v:0]{base},trim=start_frame={fade},setpts=PTS-STARTPTS,settb=AVTB[x];[1:v:0]{base},trim=end_frame={fade},setpts=PTS-STARTPTS,settb=AVTB[y];[x][y]xfade=transition=fade:duration={sec:.6}:offset={:.6},fps={rate_text}[v]", count.saturating_sub(fade) as f64 / fps)
        } else {
            format!("[0:v:0]{base}[v]")
        };
        // One reference and no B frames: the card holds fewer frames in memory while it plays.
        c.args(["-filter_complex", &chain, "-map", "[v]", "-frames:v", &count.to_string(), "-c:v", "libx264", "-preset", "medium", "-crf", "18", "-refs", "1", "-bf", "0", "-g", "60",
            "-maxrate", "45M", "-bufsize", "60M", "-threads", "6", "-pix_fmt", "yuv420p", "-color_primaries", "bt709", "-color_trc", "bt709", "-colorspace", "bt709"]);
    }
    c.args(["-an", "-sn", "-dn", "-map_metadata", "-1", "-movflags", "+faststart", "-f", "mp4"]).arg(local(&video));
    let mut child = c.stdout(Stdio::piped()).stderr(Stdio::piped()).spawn()?;
    let mut said = -1;
    for line in BufReader::new(child.stdout.take().unwrap()).lines().map_while(Result::ok) {
        if let Some(n) = line.strip_prefix("frame=").and_then(|n| n.trim().parse::<i64>().ok()) {
            let done = (n * 100 / count.max(1) as i64).clamp(0, 99);
            if done != said {
                said = done;
                say(json!({ "stage": "prepare", "done": done }));
            }
        }
    }
    let mut wrong = String::new();
    let _ = child.stderr.take().unwrap().take(4000).read_to_string(&mut wrong);
    if !child.wait()?.success() || fs::metadata(&video).map_or(true, |m| m.len() < 1000) {
        return Err(Fail(if wrong.contains("No space left") { "space" } else { "prepare" }, wrong));
    }
    let mut c = ffmpeg();
    source(&mut c, &video, None, None);
    c.args(["-frames:v", "1", "-q:v", "2", "-f", "image2", "-update", "1"]).arg(local(&still));
    output(c, 30).ok_or(Fail("prepare", String::new()))?;
    let made = probe(&video)?;
    let facts = json!({ "w": made.w, "h": made.h, "fps": (made.rate() * 100.0).round() / 100.0, "length": (made.length * 100.0).round() / 100.0,
        "bytes": fs::metadata(&video)?.len() + fs::metadata(&still)?.len(), "detail": detail(&video, &made).round() as u32,
        "seam": seam(&video, 0.0, made.length, made.rate()).map(|s| (s * 10.0).round() / 10.0), "faded": fade > 0 });
    Ok(Made { video, still, facts, remark: if !found && m.length > LONGEST { "cut" } else { "" } })
}

/// A video without a photograph beside it still needs a face.
pub fn poster(p: &Path, name: &str, width: u32) -> Option<PathBuf> {
    let out = shelf::cache().join(format!("{name}.jpg"));
    if !out.is_file() {
        fs::create_dir_all(shelf::cache()).ok()?;
        let part = shelf::cache().join(format!(".{}-{name}.jpg", std::process::id()));
        let mut c = ffmpeg();
        source(&mut c, p, None, None);
        c.args(["-an", "-threads", "2", "-frames:v", "1", "-vf", &format!("scale={width}:-2"), "-q:v", "3", "-f", "image2", "-update", "1"]).arg(local(&part));
        output(c, 20)?;
        fs::rename(part, &out).ok()?;
    }
    Some(out)
}

/// Four seconds of a video, small, for the pointer to bring to life without opening the video itself.
pub fn moving(p: &Path, out: &Path, width: u32) -> bool {
    let part = out.with_file_name(format!(".{}-p.webp", std::process::id()));
    let mut c = ffmpeg();
    c.args(["-threads", "4"]);
    source(&mut c, p, None, Some(4.0));
    c.args(["-an", "-vf", &format!("fps=15,scale='min({width},iw)':-2"), "-c:v", "libwebp_anim", "-quality", "62", "-compression_level", "1", "-loop", "0", "-f", "webp"]).arg(local(&part));
    output(c, 40);
    fs::metadata(&part).is_ok_and(|m| m.len() > 200) && fs::rename(&part, out).is_ok()
}
pub fn preview(video: &str) -> Res<()> {
    let p = Path::new(video);
    let out = shelf::cache().join(format!("{}.webp", shelf::mark(p)));
    if !out.is_file() {
        quietly();
        fs::create_dir_all(shelf::cache())?;
        if !moving(p, &out, 480) {
            return fail("read");
        }
    }
    say(json!({ "ok": true, "path": out }));
    Ok(())
}

/// What the window keeps to be quick never grows without end: the oldest leaves first.
pub fn sweep_cache() {
    let mut all: Vec<_> = [shelf::cache(), shelf::cache().join("search")].iter().filter_map(|d| fs::read_dir(d).ok()).flatten().flatten().filter_map(|e| {
        let m = e.metadata().ok()?;
        m.is_file().then(|| (m.modified().unwrap_or(std::time::UNIX_EPOCH), m.len(), e.path()))
    }).collect();
    all.sort();
    let mut sum: u64 = all.iter().map(|x| x.1).sum();
    for (when, size, p) in all {
        if sum > 200 << 20 || when.elapsed().is_ok_and(|e| e > Duration::from_secs(30 * 86400)) {
            sum -= size;
            let _ = fs::remove_file(p);
        }
    }
}
