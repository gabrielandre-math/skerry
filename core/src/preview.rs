// What the preview of the file manager needs to know about a file, read outside of its window so that a huge or broken
// file never holds it. Prints JSON lines. Pictures go to a folder of the session, which `clean` takes away again.
use crate::files::Fail;
use crate::util::{emit, home, out_of, which};
use serde_json::{Value, json};
use std::collections::HashMap;
use std::io::{Error, Read, Write};
use std::os::unix::fs::DirBuilderExt;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::time::{Duration, Instant};

const MOST: usize = 256 * 1024;
type Done = Result<(), Fail>;

fn at(path: &str) -> impl Fn(Error) -> Fail {
    let p = PathBuf::from(path);
    move |e| Fail::System(e.raw_os_error().unwrap_or(libc::EIO), Some(p.clone()), None)
}

/// Runs a program for a limited time; gives whether it went well, what it printed and what it complained of.
fn tool(args: &[&str], limit: f64, input: Stdio) -> Result<(bool, Vec<u8>, Vec<u8>), Fail> {
    if !which(args[0]) {
        return Err(Fail::System(libc::ENOENT, Some(args[0].into()), None));
    }
    out_of(Command::new(args[0]).args(&args[1..]).stdin(input), Duration::from_secs_f64(limit)).ok_or_else(|| Fail::Words(format!("{} timed out after {limit} seconds", args[0])))
}

/// Size and length of a film or a song.
fn media(path: &str) -> Done {
    let r = tool(&["ffprobe", "-v", "error", "-show_entries", "stream=codec_type,width,height:stream_side_data=rotation:format=duration", "-of", "json", &format!("file:{path}")], 8.0, Stdio::null())?;
    let d: Value = if r.1.is_empty() { json!({}) } else { serde_json::from_slice(&r.1).map_err(|e| Fail::Words(e.to_string()))? };
    let empty = Vec::new();
    let v = d["streams"].as_array().unwrap_or(&empty).iter().find(|s| s["codec_type"] == "video").unwrap_or(&Value::Null);
    let (mut w, mut h) = (v["width"].as_i64().unwrap_or(0), v["height"].as_i64().unwrap_or(0));
    if v["side_data_list"].as_array().unwrap_or(&empty).iter().any(|x| (x["rotation"].as_f64().unwrap_or(0.0) as i64).abs() % 180 == 90) {
        (w, h) = (h, w);
    }
    let long = d["format"]["duration"].as_str().and_then(|s| s.parse::<f64>().ok()).unwrap_or(0.0);
    emit(&json!({ "wide": w, "high": h, "long": long }));
    Ok(())
}

fn whole(n: &str) -> Result<i64, Fail> {
    n.trim().parse().map_err(|_| Fail::Words(format!("invalid literal for int() with base 10: '{n}'")))
}
fn shown(file: &str) {
    emit(&json!({ "ok": Path::new(file).exists(), "file": file }));
}

/// The first picture of a film, or the cover of a song.
fn frame(path: &str, out: &str, most: &str) -> Done {
    let scale = format!("scale='min({},iw)':-2", whole(most)?);
    tool(&["ffmpeg", "-v", "error", "-y", "-threads", "2", "-i", &format!("file:{path}"), "-an", "-frames:v", "1", "-vf", &scale, "-q:v", "3", out], 12.0, Stdio::null())?;
    shown(out);
    Ok(())
}

/// What the window cannot read by itself: too large, or of a kind it does not know.
fn picture(path: &str, out: &str, most: &str) -> Done {
    let f = std::fs::File::open(path).map_err(at(path))?;
    let n = whole(most)?;
    tool(&["magick", "-limit", "thread", "4", "-[0]", "-auto-orient", "-thumbnail", &format!("{n}x{n}>"), &format!("png:{out}")], 25.0, f.into())?;
    shown(out);
    Ok(())
}

fn page(path: &str, n: &str, out: &str, most: &str) -> Done {
    let n = whole(n)?;
    let info = tool(&["pdfinfo", "--", path], 8.0, Stdio::null())?;
    let said = String::from_utf8_lossy(&info.1);
    let total: i64 = said.lines().find_map(|l| l.strip_prefix("Pages:")?.trim_start().split(|c: char| !c.is_ascii_digit()).next()?.parse().ok()).unwrap_or(0);
    let file = format!("{out}.png");
    if total != 0 && !Path::new(&file).exists() {
        let (one, new) = (n.to_string(), format!("{out}.new"));
        tool(&["pdftoppm", "-f", &one, "-l", &one, "-scale-to", &whole(most)?.to_string(), "-png", "-singlefile", "--", path, &new], 20.0, Stdio::null())?;
        let new = format!("{new}.png");
        if Path::new(&new).exists() {
            std::fs::rename(&new, &file).map_err(at(&new))?;
        }
    }
    let locked = String::from_utf8_lossy(&info.2).to_lowercase().contains("password");
    emit(&json!({ "ok": Path::new(&file).exists(), "file": file, "page": n, "total": total, "locked": locked }));
    Ok(())
}

/// The theme's colours by name.
fn colours() -> HashMap<String, String> {
    let all = std::fs::read(format!("{}/.local/state/omarchy/current/theme/colors.toml", home())).unwrap_or_default();
    String::from_utf8_lossy(&all).lines().filter_map(|l| {
        let (name, rest) = l.split_once('=')?;
        let name = name.trim();
        let c = rest.trim_start().strip_prefix('"')?.get(..8)?;
        let good = !name.is_empty() && name.chars().all(|c| c.is_alphanumeric() || c == '_') && c.starts_with('#') && c.ends_with('"') && c[1..7].bytes().all(|b| b.is_ascii_hexdigit());
        good.then(|| (name.to_string(), c[..7].to_string()))
    }).collect()
}

/// Text ready for the window: tabs as spaces, and neither tags nor lost spaces.
fn plain(part: &str, out: &mut String) {
    let (mut t, mut column) = (String::new(), 0);
    for c in part.chars() {
        match c {
            '\t' => {
                let n = 4 - column % 4;
                t.extend(std::iter::repeat_n(' ', n));
                column += n;
            }
            '&' => { t.push_str("&amp;"); column += 1 }
            '<' => { t.push_str("&lt;"); column += 1 }
            '>' => { t.push_str("&gt;"); column += 1 }
            '\n' | '\r' => { t.push(c); column = 0 }
            c => { t.push(c); column += 1 }
        }
    }
    let t = t.replace("  ", "&nbsp; ");
    match t.strip_prefix(' ') {
        Some(rest) => { out.push_str("&nbsp;"); out.push_str(rest) }
        None => out.push_str(&t),
    }
}

/// One line of `bat` in the sixteen colours of a terminal, as the window writes it.
fn paint(line: &str, tint: &HashMap<String, String>) -> String {
    const INK: [&str; 8] = ["black", "red", "green", "yellow", "blue", "magenta", "cyan", "muted"];
    let (mut out, mut open, mut rest) = (String::new(), false, line);
    loop {
        let code = rest.match_indices("\x1b[").find_map(|(i, _)| {
            let tail = &rest[i + 2..];
            let n = tail.bytes().take_while(|c| c.is_ascii_digit() || *c == b';').count();
            tail[n..].starts_with('m').then_some((i, n))
        });
        let Some((i, n)) = code else { break };
        plain(&rest[..i], &mut out);
        if std::mem::take(&mut open) {
            out.push_str("</font>");
        }
        for c in rest[i + 2..i + 2 + n].split(';') {
            let name = match c.parse::<u32>().unwrap_or(0) {
                c @ 30..=37 => INK[c as usize - 30].to_string(),
                90 => "muted".into(),
                97 => "foreground".into(),
                c @ 91..=96 => format!("bright_{}", INK[c as usize - 90]),
                _ => continue,
            };
            if let Some(c) = tint.get(&name) {
                out += &format!("<font color=\"{c}\">");
                open = true;
                break;
            }
        }
        rest = &rest[i + n + 3..];
    }
    plain(rest, &mut out);
    if open {
        out.push_str("</font>");
    }
    out
}

/// The text of the file, or nothing when it is not one. A letter cut by the end of what was read is not a wrong letter.
fn decode(raw: &[u8], cut: bool) -> Option<String> {
    let near = |i: usize| cut && i > raw.len().saturating_sub(5);
    if let Some(big) = [&b"\xff\xfe"[..], b"\xfe\xff"].iter().position(|b| raw.starts_with(b)) {
        let unit = |c: &[u8]| if big == 1 { u16::from_be_bytes([c[0], c[1]]) } else { u16::from_le_bytes([c[0], c[1]]) };
        let (mut body, mut place, mut wrong) = (String::new(), 2, (raw.len() % 2 == 1).then(|| raw.len() - 1));
        for c in char::decode_utf16(raw[2..].chunks_exact(2).map(unit)) {
            match c {
                Ok(c) => { body.push(c); place += c.len_utf16() * 2 }
                Err(_) => { wrong = Some(place); break }
            }
        }
        if wrong.is_none_or(near) {
            return Some(body);
        }
    } else {
        if raw[..raw.len().min(8192)].contains(&0) {
            return None;
        }
        let skip = if raw.starts_with(b"\xef\xbb\xbf") { 3 } else { 0 };
        match std::str::from_utf8(&raw[skip..]) {
            Ok(t) => return Some(t.into()),
            Err(e) if near(skip + e.valid_up_to()) => return Some(String::from_utf8_lossy(&raw[skip..skip + e.valid_up_to()]).into_owned()),
            Err(_) => {}
        }
    }
    let odd = raw.iter().take(8192).filter(|c| **c < 32 && !b"\t\n\r\x0c\x1b".contains(c)).count();
    (odd <= 8).then(|| raw.iter().map(|c| *c as char).collect())
}

/// The file in the theme's colours, by `bat`, when that is quick.
fn painted(path: &str, lines: &[String]) -> Option<Vec<String>> {
    let tint = colours();
    if tint.is_empty() || !which("bat") {
        return None;
    }
    let name = path.rsplit('/').next().unwrap_or("");
    let mut c = Command::new("bat").args(["--color=always", "--style=plain", "--paging=never", "--wrap=never", "--tabs=0", "--theme=ansi", "--file-name", name, "-"]).stdin(Stdio::piped()).stdout(Stdio::piped()).stderr(Stdio::null()).spawn().ok()?;
    let (mut input, mut output, text) = (c.stdin.take()?, c.stdout.take()?, lines.join("\n"));
    std::thread::spawn(move || { let _ = input.write_all(text.as_bytes()); });
    let (tell, hear) = std::sync::mpsc::channel();
    std::thread::spawn(move || {
        let mut b = Vec::new();
        let _ = output.read_to_end(&mut b);
        let _ = tell.send(b);
    });
    let Ok(said) = hear.recv_timeout(Duration::from_millis(1500)) else {
        let _ = c.kill();
        let _ = c.wait();
        return None;
    };
    let good = c.wait().ok()?.success();
    let said = String::from_utf8_lossy(&said);
    let got: Vec<&str> = said.split('\n').collect();
    (good && got.len() >= lines.len()).then(|| got[..lines.len()].iter().map(|l| paint(l, &tint)).collect())
}

fn text(path: &str) -> Done {
    let m = std::fs::metadata(path).map_err(at(path))?;
    if !m.is_file() {
        emit(&json!({ "text": false }));
        return Ok(());
    }
    let mut raw = Vec::with_capacity(MOST);
    std::fs::File::open(path).map_err(at(path))?.take(MOST as u64).read_to_end(&mut raw).map_err(at(path))?;
    let long = m.len() > MOST as u64;
    if raw.is_empty() {
        emit(&json!({ "text": true, "lines": [], "more": false }));
        return Ok(());
    }
    let Some(body) = decode(&raw, long) else {
        emit(&json!({ "text": false }));
        return Ok(());
    };
    let whole = body.replace("\r\n", "\n").replace('\r', "\n");
    let mut all: Vec<&str> = whole.split('\n').collect();
    if all.last().is_some_and(|l| l.is_empty()) {
        all.pop();
    }
    let more = long || all.len() > 5000;
    // Nobody reads past this in one line, and a page of a thousand letters would hold the window.
    let lines: Vec<String> = all.iter().take(5000).map(|l| l.char_indices().nth(1600).map_or_else(|| l.to_string(), |(i, _)| format!("{} …", &l[..i]))).collect();
    let ready = if body.chars().count() < 120_000 { painted(path, &lines) } else { None };
    let ready = ready.unwrap_or_else(|| lines.iter().map(|l| paint(&l.replace('\x1b', ""), &HashMap::new())).collect());
    emit(&json!({ "text": true, "lines": ready, "more": more }));
    Ok(())
}

/// Counts what is inside, telling how far it is: a home has a million files.
fn folder(path: &str) -> Done {
    let (mut items, mut size, mut direct, mut last, mut queue, mut top) = (0u64, 0u64, 0u64, Instant::now(), vec![PathBuf::from(path)], true);
    while let Some(d) = queue.pop() {
        match std::fs::read_dir(d) {
            Err(_) if top => {
                emit(&json!({ "items": 0, "size": 0, "direct": 0, "done": true, "locked": true }));
                return Ok(());
            }
            Err(_) => {}
            Ok(list) => for e in list.map_while(Result::ok) {
                items += 1;
                direct += top as u64;
                if e.file_type().is_ok_and(|t| t.is_dir()) {
                    queue.push(e.path());
                } else if let Ok(m) = e.metadata() {
                    size += m.len();
                }
                if last.elapsed() > Duration::from_millis(250) {
                    last = Instant::now();
                    if !emit(&json!({ "items": items, "size": size, "direct": direct, "done": false })) {
                        return Ok(());
                    }
                }
            },
        }
        top = false;
    }
    emit(&json!({ "items": items, "size": size, "direct": direct, "done": true }));
    Ok(())
}

/// The pictures of this window, and those of any that ended without a goodbye.
fn clean(run: &str, own: &str) {
    for e in std::fs::read_dir(run).into_iter().flatten().flatten() {
        let name = e.file_name().to_string_lossy().into_owned();
        let Some(pid) = name.strip_prefix("preview-").and_then(|n| n.rsplit('-').next()) else { continue };
        if format!("{run}/{name}") == own || !Path::new(&format!("/proc/{pid}")).exists() {
            let _ = std::fs::remove_dir_all(e.path());
        }
    }
}

pub fn run(args: &[String]) -> i32 {
    let run = format!("{}/skerry", std::env::var("XDG_RUNTIME_DIR").unwrap_or_else(|_| "/tmp".into()));
    let a: Vec<&str> = args.iter().map(String::as_str).collect();
    let folders = a.iter().skip(1).filter(|p| p.starts_with(&format!("{run}/preview-"))).try_for_each(|p| {
        let d = p.rsplit_once('/').map_or("", |(d, _)| d);
        std::fs::DirBuilder::new().recursive(true).mode(0o700).create(d).map_err(at(d))
    });
    let done = folders.and_then(|_| match a[..] {
        ["media", p] => media(p),
        ["frame", p, out, most] => frame(p, out, most),
        ["image", p, out, most] => picture(p, out, most),
        ["page", p, n, out, most] => page(p, n, out, most),
        ["text", p] => text(p),
        ["folder", p] => folder(p),
        ["clean"] => { clean(&run, ""); Ok(()) }
        ["clean", own] => { clean(&run, own); Ok(()) }
        _ => {
            eprintln!("preview: media|text|folder <file> | frame|image <file> <output> <side> | page <file> <n> <output> <side> | clean [folder]");
            std::process::exit(1);
        }
    });
    if let Err(f) = done {
        let locked = matches!(f, Fail::System(libc::EACCES | libc::EPERM, ..));
        emit(&json!({ "ok": false, "text": false, "locked": locked, "error": f.long() }));
    }
    0
}
