// File operations for the file manager. Nothing is ever overwritten: a taken name gets a number, and what the person asks
// to replace goes to the trash. Only `erase`, `empty` and `wipe` delete for good, and the window asks before each of them.
// Prints one JSON line: {"ok", "error", "code", "about", "made", "undo"}. `undo` is the way back, in the words of this same
// program, and its own way back is the redo. With `live` it also tells how far it is and asks about the names that are taken.
use crate::going as live;
use crate::util::{cpath, strerror};
use serde_json::json;
use std::ffi::{OsStr, OsString};
use std::io::{Error, Write};
use std::os::fd::AsRawFd;
use std::os::unix::ffi::{OsStrExt, OsStringExt};
use std::os::unix::fs::{FileTypeExt, MetadataExt, OpenOptionsExt, PermissionsExt};
use std::path::{Path, PathBuf};

pub enum Fail {
    /// What the system said, about one file or two.
    System(i32, Option<PathBuf>, Option<PathBuf>),
    Words(String),
    /// The files of a folder that could not be copied; the others were.
    Many(Vec<(String, String, String)>),
    /// Something the window has its own words for, and what it is about.
    Known(&'static str, String),
    /// The person gave up.
    Stopped,
}
type Done<T> = Result<T, Fail>;

fn at(p: &Path) -> impl Fn(Error) -> Fail {
    let p = p.to_path_buf();
    move |e| Fail::System(e.raw_os_error().unwrap_or(libc::EIO), Some(p.clone()), None)
}
fn both(a: &Path, b: &Path) -> impl Fn(Error) -> Fail {
    let (a, b) = (a.to_path_buf(), b.to_path_buf());
    move |e| Fail::System(e.raw_os_error().unwrap_or(libc::EIO), Some(a.clone()), Some(b.clone()))
}
fn text(p: &Path) -> String {
    p.to_string_lossy().into_owned()
}

/// A text between quotes the way the window has always received it.
fn quoted(s: &str) -> String {
    let q = if s.contains('\'') && !s.contains('"') { '"' } else { '\'' };
    let mut o = String::from(q);
    for c in s.chars() {
        match c {
            '\\' => o.push_str("\\\\"),
            '\n' => o.push_str("\\n"),
            '\r' => o.push_str("\\r"),
            '\t' => o.push_str("\\t"),
            c if c == q => { o.push('\\'); o.push(c) }
            c if (c as u32) < 32 || c as u32 == 127 => o.push_str(&format!("\\x{:02x}", c as u32)),
            c => o.push(c),
        }
    }
    o.push(q);
    o
}

impl Fail {
    pub fn long(&self) -> String {
        match self {
            Fail::System(n, a, b) => {
                let mut t = format!("[Errno {n}] {}", strerror(*n));
                if let Some(a) = a { t += &format!(": {}", quoted(&text(a))) }
                if let Some(b) = b { t += &format!(" -> {}", quoted(&text(b))) }
                t
            }
            Fail::Words(w) => w.clone(),
            Fail::Known(k, a) => format!("{a}: {k}"),
            Fail::Stopped => "stopped".into(),
            Fail::Many(l) => format!("[{}]", l.iter().map(|(a, b, c)| format!("({}, {}, {})", quoted(a), quoted(b), quoted(c))).collect::<Vec<_>>().join(", ")),
        }
    }
    fn short(&self) -> String {
        match self { Fail::System(n, ..) => strerror(*n), _ => self.long() }
    }
    /// One word for the window to say in the language of the person, and the file it is about.
    fn code(&self) -> (&'static str, String) {
        match self {
            Fail::System(n, a, _) => (match *n {
                libc::EACCES | libc::EPERM => "denied",
                libc::ENOSPC | libc::EDQUOT => "full",
                libc::ENOENT => "missing",
                libc::EROFS => "readonly",
                libc::ENAMETOOLONG => "long",
                libc::EEXIST => "exists",
                libc::EBUSY => "busy",
                _ => "other",
            }, a.as_deref().map(|p| base(p).to_string_lossy().into_owned()).unwrap_or_default()),
            Fail::Known(k, a) => (k, a.clone()),
            Fail::Stopped => ("stopped", String::new()),
            Fail::Many(l) => ("some", l.len().to_string()),
            Fail::Words(_) => ("other", String::new()),
        }
    }
    /// What makes going on with the others useless.
    fn fatal(&self) -> bool {
        matches!(self, Fail::Stopped | Fail::System(libc::ENOSPC | libc::EDQUOT | libc::EROFS, ..))
    }
}

fn taken(p: &Path) -> bool {
    p.symlink_metadata().is_ok()
}
fn is_link(p: &Path) -> bool {
    p.symlink_metadata().is_ok_and(|m| m.file_type().is_symlink())
}

/// The part after the last slash, which is empty when the path ends in one.
fn base(p: &Path) -> &OsStr {
    let b = p.as_os_str().as_bytes();
    OsStr::from_bytes(&b[b.iter().rposition(|c| *c == b'/').map_or(0, |i| i + 1)..])
}
fn parent(p: &Path) -> PathBuf {
    let b = p.as_os_str().as_bytes();
    let head = &b[..b.iter().rposition(|c| *c == b'/').map_or(0, |i| i + 1)];
    let end = head.iter().rposition(|c| *c != b'/').map_or(head.len(), |i| i + 1);
    PathBuf::from(OsStr::from_bytes(&head[..end]))
}

/// "photo", ".tar.gz"; a name that only starts with dots has no ending.
fn split(name: &OsStr) -> (OsString, OsString) {
    let b = name.as_bytes();
    let lead = b.iter().take_while(|c| **c == b'.').count();
    let cut = b.iter().rposition(|c| *c == b'.').filter(|i| *i >= lead && lead < b.len()).unwrap_or(b.len());
    let cut = if b[..cut].ends_with(b".tar") { cut - 4 } else { cut };
    (OsStr::from_bytes(&b[..cut]).into(), OsStr::from_bytes(&b[cut..]).into())
}

/// The name itself, or the first "name (2)" that is free. Another of "name (2)" is "name (3)", as long as "name" is there:
/// without it the number may be part of what it is called.
fn free(folder: &Path, name: &OsStr) -> PathBuf {
    let mut target = folder.join(name);
    let (mut stem, ext) = split(name);
    let b = stem.as_bytes();
    if let Some(i) = b.strip_suffix(b")").and_then(|b| b.windows(2).rposition(|w| w == b" (")).filter(|i| *i > 0 && b.len() - i < 7 && b[i + 2..b.len() - 1].iter().all(u8::is_ascii_digit) && b.len() - i > 3) {
        let whole = OsStr::from_bytes(&b[..i]).to_os_string();
        let mut first = whole.clone();
        first.push(&ext);
        if taken(&folder.join(first)) { stem = whole; }
    }
    let mut n = 2;
    while taken(&target) {
        let mut t = stem.clone();
        t.push(format!(" ({n})"));
        t.push(&ext);
        target = folder.join(t);
        n += 1;
    }
    target
}

/// The real place of a path, as far as it exists.
fn real(p: &Path) -> PathBuf {
    if let Ok(r) = p.canonicalize() {
        return r;
    }
    match (p.parent(), p.file_name()) {
        (Some(up), Some(n)) if !up.as_os_str().is_empty() => real(up).join(n),
        _ => std::env::current_dir().unwrap_or_default().join(p),
    }
}

fn inside(folder: &Path, source: &Path) -> bool {
    source.is_dir() && !is_link(source) && real(folder).starts_with(real(source))
}
fn refuse(s: &Path) -> Fail {
    Fail::Known("inside", base(s).to_string_lossy().into_owned())
}

fn check(r: i64) -> Result<i64, Error> {
    if r < 0 { Err(Error::last_os_error()) } else { Ok(r) }
}

/// Dates, extended attributes and permissions, in that order: the last one may close the file to writing.
fn dress(src: &Path, dst: &Path) -> Done<()> {
    let link = is_link(src) && is_link(dst);
    let m = if link { src.symlink_metadata() } else { src.metadata() }.map_err(at(src))?;
    let (cs, cd) = (cpath(src), cpath(dst));
    let times = [libc::timespec { tv_sec: m.atime(), tv_nsec: m.atime_nsec() }, libc::timespec { tv_sec: m.mtime(), tv_nsec: m.mtime_nsec() }];
    let flag = if link { libc::AT_SYMLINK_NOFOLLOW } else { 0 };
    unsafe {
        check(libc::utimensat(libc::AT_FDCWD, cd.as_ptr(), times.as_ptr(), flag) as i64).map_err(at(dst))?;
        let list = |b: *mut libc::c_char, n| if link { libc::llistxattr(cs.as_ptr(), b, n) } else { libc::listxattr(cs.as_ptr(), b, n) };
        let mut names = vec![0u8; 65536];
        match check(list(names.as_mut_ptr().cast(), names.len()) as i64) {
            Ok(n) => names.truncate(n as usize),
            Err(e) if [libc::ENOTSUP, libc::ENODATA, libc::EINVAL].contains(&e.raw_os_error().unwrap_or(0)) => names.clear(),
            Err(e) => return Err(at(src)(e)),
        }
        for name in names.split(|c| *c == 0).filter(|n| !n.is_empty()) {
            let n = std::ffi::CString::new(name).unwrap_or_default();
            let mut v = vec![0u8; 65536];
            let one = (|| {
                let k = check(if link { libc::lgetxattr(cs.as_ptr(), n.as_ptr(), v.as_mut_ptr().cast(), v.len()) } else { libc::getxattr(cs.as_ptr(), n.as_ptr(), v.as_mut_ptr().cast(), v.len()) } as i64)? as usize;
                check(if link { libc::lsetxattr(cd.as_ptr(), n.as_ptr(), v.as_ptr().cast(), k, 0) } else { libc::setxattr(cd.as_ptr(), n.as_ptr(), v.as_ptr().cast(), k, 0) } as i64)
            })();
            if let Err(e) = one && ![libc::EPERM, libc::ENOTSUP, libc::ENODATA, libc::EINVAL, libc::EACCES].contains(&e.raw_os_error().unwrap_or(0)) {
                return Err(at(src)(e));
            }
        }
        if !link {
            std::fs::set_permissions(dst, std::fs::Permissions::from_mode(m.mode() & 0o7777)).map_err(at(dst))?;
        }
    }
    Ok(())
}

fn relink(src: &Path, dst: &Path) -> Done<()> {
    let to = std::fs::read_link(src).map_err(at(src))?;
    std::os::unix::fs::symlink(&to, dst).map_err(both(&to, dst))
}

/// One file with its dates and permissions. The new one must not exist yet, not even by a race, and a half of it never stays.
fn copy_file(src: &Path, dst: &Path) -> Done<()> {
    let name = base(src).to_string_lossy();
    if is_link(src) {
        relink(src, dst)?;
        live::item(&name);
        return dress(src, dst);
    }
    let kind = src.metadata().map_err(at(src))?;
    if kind.file_type().is_fifo() || kind.file_type().is_socket() || kind.file_type().is_block_device() || kind.file_type().is_char_device() {
        return Err(Fail::Known("special", name.into_owned()));
    }
    let mut a = std::fs::File::open(src).map_err(at(src))?;
    let mut b = std::fs::OpenOptions::new().write(true).create_new(true).mode(0o666).open(dst).map_err(at(dst))?;
    let r = pour(&mut a, &mut b, kind.len(), &name).map_err(|e| e.map_or(Fail::Stopped, |e| both(src, dst)(e)));
    drop(b);
    if let Err(f) = r.and_then(|_| dress(src, dst)) {
        let _ = std::fs::remove_file(dst);
        return Err(f);
    }
    live::item(&name);
    Ok(())
}

/// The bytes of one file into another: shared when the file system can, and otherwise in steps, between which it can be stopped.
fn pour(a: &mut std::fs::File, b: &mut std::fs::File, size: u64, name: &str) -> Result<(), Option<Error>> {
    const FICLONE: libc::c_ulong = 0x40049409;
    if size > 0 && unsafe { libc::ioctl(b.as_raw_fd(), FICLONE, a.as_raw_fd()) } == 0 {
        live::bytes(size, name);
        return Ok(());
    }
    let mut moved = 0u64;
    loop {
        if live::stopped() {
            return Err(None);
        }
        let n = unsafe { libc::copy_file_range(a.as_raw_fd(), std::ptr::null_mut(), b.as_raw_fd(), std::ptr::null_mut(), 8 << 20, 0) };
        match check(n as i64) {
            Ok(0) if moved > 0 => return Ok(()),
            Ok(n) if n > 0 => { moved += n as u64; live::bytes(n as u64, name) }
            Err(e) if moved > 0 => return Err(Some(e)),
            Err(e) if matches!(e.raw_os_error(), Some(libc::ENOSPC | libc::EDQUOT)) => return Err(Some(e)),
            // Files of /proc and some mounts answer nothing here, or refuse: read them the plain way.
            _ => break,
        }
    }
    let mut block = vec![0u8; 1 << 20];
    loop {
        if live::stopped() {
            return Err(None);
        }
        let n = std::io::Read::read(a, &mut block)?;
        if n == 0 {
            return Ok(());
        }
        b.write_all(&block[..n])?;
        live::bytes(n as u64, name);
    }
}

/// A whole folder. One file that fails does not stop the others; all that failed are told at the end. Given up half way, or with
/// the disk full, what was already there goes: it is only ever a copy.
fn copy_tree(src: &Path, dst: &Path) -> Done<()> {
    let list: Vec<_> = std::fs::read_dir(src).map_err(at(src))?.collect::<Result<_, _>>().map_err(at(src))?;
    std::fs::create_dir_all(parent(dst)).map_err(at(dst))?;
    // From here on it is ours: this fails when something is there.
    std::fs::create_dir(dst).map_err(at(dst))?;
    let mut failed = Vec::new();
    for e in list {
        let (from, to) = (e.path(), dst.join(e.file_name()));
        let folder = e.file_type().is_ok_and(|t| t.is_dir());
        match if folder { copy_tree(&from, &to) } else { copy_file(&from, &to) } {
            Ok(()) => {}
            Err(Fail::Many(l)) => failed.extend(l),
            Err(f) if f.fatal() => {
                let _ = std::fs::remove_dir_all(dst);
                return Err(f);
            }
            Err(f) => failed.push((text(&from), text(&to), f.long())),
        }
    }
    if let Err(f) = dress(src, dst) {
        failed.push((text(src), text(dst), f.long()));
    }
    live::item(&base(src).to_string_lossy());
    if failed.is_empty() { Ok(()) } else { Err(Fail::Many(failed)) }
}

/// Rename that refuses to land on something that appeared meanwhile.
fn slide(src: &Path, dst: &Path) -> Result<(), Error> {
    let (a, b) = (cpath(src), cpath(dst));
    match check(unsafe { libc::renameat2(libc::AT_FDCWD, a.as_ptr(), libc::AT_FDCWD, b.as_ptr(), libc::RENAME_NOREPLACE) } as i64) {
        // An old file system without that promise.
        Err(e) if [libc::EINVAL, libc::ENOSYS].contains(&e.raw_os_error().unwrap_or(0)) && !taken(dst) => std::fs::rename(src, dst),
        r => r.map(|_| ()),
    }
}

/// Into another disk it is a copy, and the original only leaves after the copy is whole.
fn carry(src: &Path, folder: &Path, name: &OsStr) -> Done<PathBuf> {
    loop {
        let target = free(folder, name);
        match slide(src, &target) {
            Ok(()) => return Ok(target),
            Err(e) if e.raw_os_error() == Some(libc::EEXIST) && taken(&target) => continue,
            Err(e) if e.raw_os_error() != Some(libc::EXDEV) => {
                if solid(src) && real(&target).starts_with(real(src)) { return Err(refuse(src)); }
                return Err(both(src, &target)(e));
            }
            Err(_) => {}
        }
        // What cannot leave its folder is told before anything is copied.
        if check(unsafe { libc::access(cpath(&parent(src)).as_ptr(), libc::W_OK | libc::X_OK) } as i64).is_err() {
            return Err(Fail::System(libc::EACCES, Some(src.into()), None));
        }
        if is_link(src) {
            relink(src, &target)?;
            std::fs::remove_file(src).map_err(at(src))?;
        } else if src.is_dir() {
            if let Err(f) = copy_tree(src, &target) {
                if matches!(f, Fail::Many(_)) { let _ = std::fs::remove_dir_all(&target); }
                return Err(f);
            }
            std::fs::remove_dir_all(src).map_err(at(src))?;
        } else {
            copy_file(src, &target)?;
            std::fs::remove_file(src).map_err(at(src))?;
        }
        return Ok(target);
    }
}
/// A folder that is not a link to one.
fn solid(p: &Path) -> bool {
    p.symlink_metadata().is_ok_and(|m| m.is_dir())
}

/// What was done so far. It is told even when the rest failed, so that it can be undone.
#[derive(Default)]
struct Out {
    made: Vec<PathBuf>,
    /// How to undo each thing, in the order they were done.
    steps: Vec<Vec<OsString>>,
    failed: Vec<Fail>,
    skipped: u64,
}
impl Out {
    fn step<I: IntoIterator<Item = PathBuf>>(&mut self, op: &str, paths: I) {
        let paths = paths.into_iter().map(PathBuf::into_os_string);
        match self.steps.last_mut() {
            Some(l) if l[0] == op && ["trash", "restore", "back"].contains(&op) => l.extend(paths),
            _ => self.steps.push(std::iter::once(op.into()).chain(paths).collect()),
        }
    }
    /// The one command that takes all of it back.
    fn undo(&self) -> Vec<String> {
        let words = |s: &Vec<OsString>| s.iter().map(|w| w.to_string_lossy().into_owned()).collect::<Vec<_>>();
        match self.steps.len() {
            0 => Vec::new(),
            1 => words(&self.steps[0]),
            _ => vec!["steps".into(), json!(self.steps.iter().rev().map(words).collect::<Vec<_>>()).to_string()],
        }
    }
    /// One that fails does not stop the others, unless they would fail for the same reason.
    fn note(&mut self, r: Done<()>) -> Done<()> {
        match r {
            Err(f) if f.fatal() => Err(f),
            Err(f) => { self.failed.push(f); Ok(()) }
            Ok(()) => Ok(()),
        }
    }
}

#[derive(Clone, Copy, PartialEq)]
enum Pick { Replace, Both, Skip }
/// A copy or a move of several things, and what was answered for all the names that are taken.
struct Hand { moves: bool, all: Option<Pick>, left: u64 }

fn choose(h: &mut Hand, src: &Path, want: &Path) -> Done<Pick> {
    // Replacing what the thing itself lies in would take it along.
    let holds = real(src).starts_with(real(want));
    if let Some(p) = h.all && !(holds && p == Pick::Replace) {
        return Ok(p);
    }
    if !live::live() {
        return Ok(Pick::Both);
    }
    let face = |p: &Path| {
        let m = p.metadata().or_else(|_| p.symlink_metadata()).ok();
        json!({ "path": text(p), "dir": m.as_ref().is_some_and(|m| m.is_dir()), "size": m.as_ref().map_or(0, |m| m.len()), "time": m.map_or(0, |m| m.mtime() * 1000) })
    };
    let said = live::ask(json!({ "name": base(want).to_string_lossy(), "from": face(src), "to": face(want), "left": h.left, "merge": solid(src) && solid(want), "replace": !holds, "moves": h.moves })).ok_or(Fail::Stopped)?;
    let mut words = said.split_whitespace();
    let p = match words.next() { Some("replace") if !holds => Pick::Replace, Some("skip") => Pick::Skip, _ => Pick::Both };
    if words.next() == Some("all") {
        h.all = Some(p);
    }
    Ok(p)
}

/// One thing into a folder, under this name.
fn place(h: &mut Hand, src: &Path, folder: &Path, name: &OsStr, out: &mut Out) -> Done<()> {
    if live::stopped() {
        return Err(Fail::Stopped);
    }
    let want = folder.join(name);
    let mut target = want.clone();
    if taken(&want) {
        let id = |p: &Path| p.symlink_metadata().map(|m| (m.dev(), m.ino())).ok();
        if id(src) == id(&want) {
            if h.moves { return Ok(()); }
            target = free(folder, name);
        } else {
            match choose(h, src, &want)? {
                Pick::Both => target = free(folder, name),
                Pick::Skip => { out.skipped += 1; return Ok(()); }
                Pick::Replace if solid(src) && solid(&want) => {
                    let list: Vec<_> = std::fs::read_dir(src).map_err(at(src))?.collect::<Result<_, _>>().map_err(at(src))?;
                    for e in list {
                        let r = place(h, &e.path(), &want, &e.file_name(), out);
                        out.note(r)?;
                    }
                    // Only an empty one goes; taking it all back makes it again.
                    if h.moves { let _ = std::fs::remove_dir(src); }
                    return Ok(());
                }
                Pick::Replace => return instead(h, src, &want, out),
            }
        }
    }
    settle(h, src, folder, target, out)
}
/// The one that is there goes to the trash first, and comes back when the new one does not make it. On a disk without a trash
/// it waits beside, and only goes once the new one is whole.
fn instead(h: &Hand, src: &Path, want: &Path, out: &mut Out) -> Done<()> {
    let folder = parent(want);
    let (bin, aside) = match bin_one(want) {
        Ok(b) => (b, None),
        Err(Fail::Known("notrash", _)) => {
            let a = hidden(&folder, "");
            slide(want, &a).map_err(both(want, &a))?;
            (None, Some(a))
        }
        Err(f) => return Err(f),
    };
    let mark = out.steps.len();
    if let Some(b) = &bin { out.steps.push(vec!["restore".into(), b.clone().into_os_string()]); }
    let r = settle(h, src, &folder, want.into(), out);
    match (&r, aside) {
        (Ok(()), Some(a)) => burn(&a)?,
        (Ok(()), None) => {}
        (Err(_), Some(a)) => { let _ = slide(&a, want); }
        (Err(_), None) => if let Some(b) = bin {
            out.steps.truncate(mark);
            let _ = unbin(&b);
        },
    }
    r
}
fn settle(h: &Hand, src: &Path, folder: &Path, target: PathBuf, out: &mut Out) -> Done<()> {
    if h.moves {
        let t = carry(src, folder, base(&target))?;
        live::item(&base(src).to_string_lossy());
        out.made.push(t.clone());
        out.step("back", [t, src.into()]);
        return Ok(());
    }
    match if solid(src) { copy_tree(src, &target) } else { copy_file(src, &target) } {
        Ok(()) => {}
        // Most of it is there.
        Err(f @ Fail::Many(_)) => out.failed.push(f),
        Err(f) => return Err(f),
    }
    out.made.push(target.clone());
    out.step("trash", [target]);
    Ok(())
}

/// Files, folders and bytes under a path, told to the window as what there is to do.
fn measure(p: &Path) {
    let Ok(m) = p.symlink_metadata() else { return };
    live::expect(1, if m.is_file() { m.len() } else { 0 });
    if m.is_dir() && let Ok(list) = std::fs::read_dir(p) {
        for e in list.map_while(Result::ok) {
            if live::stopped() { return; }
            measure(&e.path());
        }
        live::tell("");
    }
}

fn bring(folder: &Path, sources: &[PathBuf], moves: bool, out: &mut Out) -> Done<()> {
    if !folder.is_dir() {
        return Err(Fail::System(libc::ENOENT, Some(folder.into()), None));
    }
    let clash = |s: &PathBuf| taken(&folder.join(base(s))) && real(&parent(s)) != real(folder);
    let mut h = Hand { moves, all: None, left: if live::live() { sources.iter().filter(|s| clash(s)).count() as u64 } else { 0 } };
    if live::live() {
        let here = folder.metadata().map(|m| m.dev()).ok();
        for s in sources {
            // What only changes its place on the same disk is one step, whatever its size.
            if moves && s.symlink_metadata().map(|m| m.dev()).ok() == here { live::expect(1, 0) } else { measure(s) }
        }
    }
    for s in sources {
        if clash(s) { h.left = h.left.saturating_sub(1); }
        let r = if inside(folder, s) { Err(refuse(s)) } else if moves && real(&parent(s)) == real(folder) { Ok(()) } else if binned(s) { from_bin(&mut h, s, folder, out) } else { place(&mut h, s, folder, base(s), out) };
        out.note(r)?;
    }
    Ok(())
}

/// Out of the trash to another place: under the name it had, and without its note behind. It is taken back to the trash.
fn from_bin(h: &mut Hand, src: &Path, folder: &Path, out: &mut Out) -> Done<()> {
    let bin = parent(&parent(src));
    let mut name = base(src).to_owned();
    name.push(".trashinfo");
    let note = bin.join("info").join(name);
    let was = whence(&bin, &note).unwrap_or_else(|| src.into());
    let (steps, n) = (out.steps.len(), out.made.len());
    place(h, src, folder, base(&was), out)?;
    if h.moves && out.made.len() > n {
        let _ = std::fs::remove_file(note);
        let made = out.made[n..].to_vec();
        out.steps.truncate(steps);
        out.step("trash", made);
    }
    Ok(())
}

/// Each thing back to where it was. Its folder is made again when it is no longer there.
fn back(pairs: &[PathBuf], out: &mut Out) -> Done<()> {
    for p in pairs.chunks_exact(2) {
        let home = parent(&p[1]);
        std::fs::create_dir_all(&home).map_err(at(&home))?;
        let t = carry(&p[0], &home, base(&p[1]))?;
        live::item(&base(&t).to_string_lossy());
        out.made.push(t.clone());
        out.step("back", [t, p[0].clone()]);
    }
    Ok(())
}

fn proper(name: &OsStr) -> Done<()> {
    let word = name.to_string_lossy();
    if word.trim().is_empty() || word.contains('/') || word == "." || word == ".." { Err(Fail::Known("name", word.into_owned())) } else { Ok(()) }
}

/// Puts things in folders by name: `folder =Pictures a b =Music c`. The way back takes the folders it made away when they end up empty.
fn group(folder: &Path, rest: &[PathBuf], out: &mut Out) -> Done<()> {
    let (mut way, mut fresh, mut into) = (Vec::new(), Vec::new(), None);
    for p in rest {
        if let Some(name) = p.to_str().and_then(|s| s.strip_prefix('=')) {
            if name.is_empty() || name.contains('/') || name.starts_with('.') { return Err(Fail::Known("name", name.into())); }
            let d = folder.join(name);
            if !d.is_dir() { std::fs::create_dir(&d).map_err(at(&d))?; fresh.push(PathBuf::from(format!("={}", text(&d)))); }
            into = Some(d);
            continue;
        }
        let Some(d) = &into else { return Err(refuse(p)) };
        if inside(d, p) || real(p) == real(d) { continue; }
        let target = carry(p, d, base(p))?;
        out.made.push(target.clone());
        way.extend([target, p.clone()]);
    }
    if !way.is_empty() { way.extend(fresh); out.step("loose", way); }
    Ok(())
}
fn loose(all: &[PathBuf], out: &mut Out) -> Done<()> {
    let (own, pairs): (Vec<PathBuf>, Vec<PathBuf>) = all.iter().cloned().partition(|p| p.to_str().is_some_and(|s| s.starts_with('=')));
    back(&pairs, out)?;
    // Only an empty folder goes.
    for d in own { let _ = std::fs::remove_dir(&d.to_string_lossy()[1..]); }
    Ok(())
}
/// A new folder with these things inside.
fn gather(folder: &Path, name: &OsStr, sources: &[PathBuf], out: &mut Out) -> Done<()> {
    proper(name)?;
    let d = free(folder, name);
    std::fs::create_dir(&d).map_err(at(&d))?;
    let mut way = Vec::new();
    for s in sources {
        match if inside(&d, s) { Err(refuse(s)) } else { carry(s, &d, base(s)) } {
            Ok(t) => way.extend([t, s.clone()]),
            Err(f) => out.failed.push(f),
        }
    }
    if way.is_empty() { let _ = std::fs::remove_dir(&d); return Ok(()); }
    way.push(PathBuf::from(format!("={}", text(&d))));
    out.made.push(d);
    out.step("loose", way);
    Ok(())
}

fn rename(path: &Path, name: &OsStr, out: &mut Out) -> Done<()> {
    proper(name)?;
    let target = parent(path).join(name);
    out.made.push(target.clone());
    if target == path {
        return Ok(());
    }
    let there = || Fail::Known("exists", name.to_string_lossy().into_owned());
    let id = |p: &Path| p.symlink_metadata().map(|m| (m.dev(), m.ino())).ok();
    // On a disk that does not tell capitals apart, changing only them finds itself.
    if taken(&target) && id(&target) == id(path) && path.symlink_metadata().is_ok_and(|m| m.nlink() == 1 || m.is_dir()) {
        std::fs::rename(path, &target).map_err(both(path, &target))?;
    } else {
        if taken(&target) { out.made.clear(); return Err(there()); }
        slide(path, &target).map_err(|e| if e.raw_os_error() == Some(libc::EEXIST) { there() } else { both(path, &target)(e) })?;
    }
    out.step("back", [target, path.into()]);
    Ok(())
}
/// Many names at once: `path name path name`. All of them change or none does, also when one takes the name another leaves.
fn names(pairs: &[PathBuf], out: &mut Out) -> Done<()> {
    let list: Vec<(PathBuf, PathBuf)> = pairs.chunks_exact(2).map(|p| (p[0].clone(), parent(&p[0]).join(&p[1]))).filter(|(a, b)| a != b).collect();
    for p in pairs.chunks_exact(2) { proper(p[1].as_os_str())?; }
    let (from, mut to) = (list.iter().map(|p| &p.0).collect::<std::collections::HashSet<_>>(), std::collections::HashSet::new());
    for (_, b) in &list {
        let word = || base(b).to_string_lossy().into_owned();
        if !to.insert(b) { return Err(Fail::Known("twice", word())); }
        if taken(b) && !from.contains(b) { return Err(Fail::Known("exists", word())); }
    }
    let aside = |i: usize, p: &Path| parent(p).join(format!(".skerry-{}-{i}", std::process::id()));
    let mut way: Vec<(PathBuf, PathBuf)> = Vec::new();
    let steps = list.iter().enumerate().map(|(i, (a, _))| (a.clone(), aside(i, a))).chain(list.iter().enumerate().map(|(i, (a, b))| (aside(i, a), b.clone())));
    for (a, b) in steps {
        if let Err(e) = slide(&a, &b) {
            for (x, y) in way.iter().rev() { let _ = slide(y, x); }
            return Err(both(&a, &b)(e));
        }
        way.push((a, b));
    }
    out.made.extend(list.iter().map(|p| p.1.clone()));
    if !list.is_empty() { out.step("names", list.iter().flat_map(|(a, b)| [b.clone(), PathBuf::from(base(a))])); }
    Ok(())
}
/// Links to things: under the same name in another folder, and with a word after it beside the thing itself.
fn link(folder: &Path, word: &str, sources: &[PathBuf], out: &mut Out) -> Done<()> {
    for s in sources {
        let (stem, ext) = split(base(s));
        let mut name = stem;
        if taken(&folder.join(base(s))) { name.push(format!(" ({word})")); }
        name.push(ext);
        let t = free(folder, &name);
        std::os::unix::fs::symlink(real(&parent(s)).join(base(s)), &t).map_err(at(&t))?;
        out.made.push(t.clone());
        out.step("trash", [t]);
    }
    Ok(())
}
fn mode(bits: &str, p: &Path, out: &mut Out) -> Done<()> {
    let Some(m) = u32::from_str_radix(bits, 8).ok().filter(|m| *m <= 0o7777) else { return Err(Fail::Known("name", bits.into())) };
    let was = p.metadata().map_err(at(p))?.mode() & 0o7777;
    std::fs::set_permissions(p, std::fs::Permissions::from_mode(m)).map_err(at(p))?;
    out.made.push(p.into());
    out.step("mode", [PathBuf::from(format!("{was:o}")), p.into()]);
    Ok(())
}

// ---- the trash
#[cfg(test)]
thread_local! { static OWN: std::cell::RefCell<Option<PathBuf>> = const { std::cell::RefCell::new(None) }; }
/// The trash of this home, where "files" and "info" are.
pub fn bin() -> PathBuf {
    #[cfg(test)]
    return OWN.with(|o| o.borrow().clone()).unwrap_or_else(|| PathBuf::from("/nonexistent/Trash"));
    #[cfg(not(test))]
    std::env::var_os("XDG_DATA_HOME").filter(|d| !d.is_empty()).map_or_else(|| Path::new(&crate::util::home()).join(".local/share"), PathBuf::from).join("Trash")
}
/// Every trash there is: the one of this home and those of the other disks.
pub fn bins() -> Vec<PathBuf> {
    let mut all = vec![bin()];
    // A made-up home, where pictures are taken, must never reach the disks of whoever takes them.
    if Path::new(&crate::util::home()).join(".local/state/skerry/home-only").exists() || cfg!(test) { return all; }
    let me = unsafe { libc::getuid() };
    for l in crate::util::read("/proc/self/mounts").lines() {
        let mut f = l.split(' ');
        let (Some(dev), Some(top)) = (f.next(), f.next()) else { continue };
        if !dev.starts_with("/dev/") { continue; }
        let top = PathBuf::from(octal(top));
        for b in [top.join(format!(".Trash-{me}")), top.join(format!(".Trash/{me}"))] {
            if solid(&b.join("files")) && !all.contains(&b) { all.push(b); }
        }
    }
    all
}
/// The spaces and tabs of /proc/mounts are written as numbers.
pub fn octal(s: &str) -> OsString {
    let (b, mut o, mut i) = (s.as_bytes(), Vec::new(), 0);
    while i < b.len() {
        match b.get(i + 1..i + 4).filter(|_| b[i] == b'\\').and_then(|d| std::str::from_utf8(d).ok()).and_then(|d| u8::from_str_radix(d, 8).ok()) {
            Some(c) => { o.push(c); i += 4 }
            None => { o.push(b[i]); i += 1 }
        }
    }
    OsString::from_vec(o)
}
/// A path the way the notes of the trash have it.
fn quote_path(p: &Path) -> String {
    p.as_os_str().as_bytes().iter().map(|c| if c.is_ascii_alphanumeric() || b"-._~/".contains(c) { (*c as char).to_string() } else { format!("%{c:02X}") }).collect()
}
fn stamp() -> String {
    unsafe {
        let now = libc::time(std::ptr::null_mut());
        let mut t: libc::tm = std::mem::zeroed();
        libc::localtime_r(&now, &mut t);
        format!("{:04}-{:02}-{:02}T{:02}:{:02}:{:02}", t.tm_year + 1900, t.tm_mon + 1, t.tm_mday, t.tm_hour, t.tm_min, t.tm_sec)
    }
}
/// One thing into the trash. Gives back where it lies now, which is not always known when it is on another disk.
fn bin_one(p: &Path) -> Done<Option<PathBuf>> {
    let whole = real(&parent(&std::path::absolute(p).map_err(at(p))?)).join(base(p));
    if !taken(&whole) { return Err(Fail::System(libc::ENOENT, Some(p.into()), None)); }
    let (bin, name) = (bin(), base(p));
    if real(&bin).starts_with(&whole) || whole.starts_with(real(&bin)) { return Err(Fail::Known("denied", name.to_string_lossy().into_owned())); }
    let (files, info) = (bin.join("files"), bin.join("info"));
    for d in [&files, &info] {
        use std::os::unix::fs::DirBuilderExt;
        std::fs::DirBuilder::new().recursive(true).mode(0o700).create(d).map_err(at(d))?;
    }
    let (stem, ext) = split(name);
    for n in 1.. {
        let mut own = stem.clone();
        if n > 1 { own.push(format!(".{n}")); }
        own.push(&ext);
        // The note has a longer name than the thing.
        if own.len() > 240 { own = format!("{}-{n}", crate::util::md5(name.as_bytes())).into(); }
        let mut note = own.clone();
        note.push(".trashinfo");
        let (note, to) = (info.join(note), files.join(&own));
        let mut f = match std::fs::OpenOptions::new().write(true).create_new(true).mode(0o600).open(&note) {
            Ok(f) => f,
            Err(e) if e.kind() == std::io::ErrorKind::AlreadyExists => continue,
            Err(e) => return Err(at(&note)(e)),
        };
        let wrote = f.write_all(format!("[Trash Info]\nPath={}\nDeletionDate={}\n", quote_path(&whole), stamp()).as_bytes()).map_err(at(&note));
        match wrote.and_then(|_| slide(&whole, &to).map_err(at(p))) {
            Ok(()) => return Ok(Some(to)),
            Err(f) => {
                let _ = std::fs::remove_file(&note);
                match f {
                    Fail::System(libc::EEXIST, ..) => continue,
                    Fail::System(libc::EXDEV, ..) => return bin_away(&whole),
                    f => return Err(f),
                }
            }
        }
    }
    unreachable!()
}
/// On another disk the trash is the one of that disk, which the system keeps.
fn bin_away(p: &Path) -> Done<Option<PathBuf>> {
    let r = std::process::Command::new("gio").args(["trash", "--"]).arg(p).stdin(std::process::Stdio::null()).output().map_err(at(Path::new("gio")))?;
    if !r.status.success() {
        let held = check(unsafe { libc::access(cpath(&parent(p)).as_ptr(), libc::W_OK | libc::X_OK) } as i64).is_err();
        return Err(Fail::Known(if held { "denied" } else { "notrash" }, base(p).to_string_lossy().into_owned()));
    }
    // The newest note that tells this path.
    let mut best: Option<(std::time::SystemTime, PathBuf)> = None;
    for b in bins() {
        for e in std::fs::read_dir(b.join("info")).into_iter().flatten().map_while(Result::ok) {
            let Some(t) = e.metadata().ok().and_then(|m| m.modified().ok()).filter(|t| t.elapsed().is_ok_and(|d| d.as_secs() < 60) && best.as_ref().is_none_or(|b| *t > b.0)) else { continue };
            if whence(&b, &e.path()).is_some_and(|w| w == p) {
                best = Some((t, b.join("files").join(e.path().file_stem().unwrap_or_default())));
            }
        }
    }
    Ok(best.map(|b| b.1).filter(|f| taken(f)))
}
/// Where the thing of this note came from. In the trash of another disk it is told from the top of that disk.
pub fn whence(bin: &Path, note: &Path) -> Option<PathBuf> {
    let text = std::fs::read(note).ok()?;
    let line = text.split(|c| *c == b'\n').find_map(|l| l.strip_prefix(b"Path="))?;
    let top = parent(bin);
    Some(if base(&top) == ".Trash" { parent(&top) } else { top }.join(unquote(line.trim_ascii())))
}
fn trash(paths: &[PathBuf], out: &mut Out) -> Done<()> {
    live::expect(paths.len() as u64, 0);
    for p in paths {
        if live::stopped() { return Err(Fail::Stopped); }
        let r = bin_one(p).map(|to| if let Some(to) = to { out.step("restore", [to]) });
        live::item(&base(p).to_string_lossy());
        out.note(r)?;
    }
    Ok(())
}

/// Whether something lies right inside the files of a trash, of this home or of another disk.
fn binned(p: &Path) -> bool {
    let Ok(files) = parent(p).canonicalize() else { return false };
    let bin = parent(&files);
    let name = base(&bin).to_string_lossy().into_owned();
    base(&files) == "files" && (name == "Trash" || name.starts_with(".Trash-") || base(&parent(&bin)) == ".Trash") && bin.join("info").is_dir() && !matches!(base(p).to_str(), None | Some("" | "." | ".."))
}
/// Away for good. A folder that was closed to writing is opened first: it is already decided.
fn burn(p: &Path) -> Done<()> {
    let kind = std::fs::symlink_metadata(p).map_err(at(p))?;
    if !kind.is_dir() { return std::fs::remove_file(p).map_err(at(p)); }
    if std::fs::remove_dir_all(p).is_ok() { return Ok(()); }
    fn open(p: &Path) {
        let _ = std::fs::set_permissions(p, std::fs::Permissions::from_mode(0o700));
        for e in std::fs::read_dir(p).into_iter().flatten().map_while(Result::ok) { if e.file_type().is_ok_and(|t| t.is_dir()) { open(&e.path()) } }
    }
    open(p);
    std::fs::remove_dir_all(p).map_err(at(p))
}
/// Takes entries of the trash away for good. Nothing outside a trash is ever touched, and a link goes without what it points to.
fn erase(paths: &[PathBuf], out: &mut Out) -> Done<()> {
    if let Some(p) = paths.iter().find(|p| !binned(p)) { return Err(Fail::Words(format!("{}: not in the trash", text(p)))); }
    live::expect(paths.len() as u64, 0);
    for p in paths {
        if live::stopped() { return Err(Fail::Stopped); }
        let r = burn(p).map(|_| {
            let mut name = base(p).to_owned();
            name.push(".trashinfo");
            let _ = std::fs::remove_file(parent(&parent(p)).join("info").join(name));
        });
        live::item(&base(p).to_string_lossy());
        out.note(r)?;
    }
    Ok(())
}
/// Everything that is in every trash, and the notes that were left without their thing.
fn empty(out: &mut Out) -> Done<()> {
    for b in bins() {
        let list: Vec<PathBuf> = std::fs::read_dir(b.join("files")).into_iter().flatten().map_while(Result::ok).map(|e| e.path()).collect();
        erase(&list, out)?;
        for e in std::fs::read_dir(b.join("info")).into_iter().flatten().map_while(Result::ok) {
            if !taken(&b.join("files").join(e.path().file_stem().unwrap_or_default())) { let _ = std::fs::remove_file(e.path()); }
        }
        let _ = std::fs::remove_file(b.join("directorysizes"));
    }
    Ok(())
}
/// What is never deleted for good: the home, what holds it, what lies right under the root, and a folder with another disk
/// mounted inside. It only looks. Folders are what tells a disk: on a layered one the files have numbers of their own.
fn sacred(p: &Path, home: &Path) -> bool {
    fn crosses(p: &Path, dev: u64) -> bool {
        p.symlink_metadata().is_ok_and(|m| m.is_dir() && (m.dev() != dev || std::fs::read_dir(p).into_iter().flatten().map_while(Result::ok).any(|e| e.file_type().is_ok_and(|t| t.is_dir()) && crosses(&e.path(), dev))))
    }
    let whole = real(&parent(p)).join(base(p));
    let Ok(own) = whole.symlink_metadata() else { return true };
    real(home).starts_with(&whole) || whole.components().count() < 3 || own.is_dir() && parent(&whole).metadata().is_ok_and(|m| m.dev() != own.dev()) || crosses(&whole, own.dev())
}
/// Away for good without going through the trash: for a disk that has none, and for who asks for it.
fn wipe(paths: &[PathBuf], out: &mut Out) -> Done<()> {
    let home = PathBuf::from(crate::util::home());
    if let Some(p) = paths.iter().find(|p| sacred(p, &home)) {
        return Err(Fail::Known("denied", base(p).to_string_lossy().into_owned()));
    }
    live::expect(paths.len() as u64, 0);
    for p in paths {
        if live::stopped() { return Err(Fail::Stopped); }
        live::item(&base(p).to_string_lossy());
        let r = burn(p);
        out.note(r)?;
    }
    Ok(())
}

pub fn unquote(s: &[u8]) -> OsString {
    let (mut o, mut i) = (Vec::new(), 0);
    while i < s.len() {
        let code = s.get(i + 1..i + 3).and_then(|h| std::str::from_utf8(h).ok()).filter(|h| h.bytes().all(|c| c.is_ascii_hexdigit())).and_then(|h| u8::from_str_radix(h, 16).ok());
        match code {
            Some(c) if s[i] == b'%' => { o.push(c); i += 3 }
            _ => { o.push(s[i]); i += 1 }
        }
    }
    OsString::from_vec(o)
}

fn unbin(p: &Path) -> Done<PathBuf> {
    let bin = parent(&parent(p));
    let mut name = base(p).to_owned();
    name.push(".trashinfo");
    let note = bin.join("info").join(name);
    let to = whence(&bin, &note).ok_or_else(|| Fail::Known("nonote", base(p).to_string_lossy().into_owned()))?;
    std::fs::create_dir_all(parent(&to)).map_err(at(&parent(&to)))?;
    let target = carry(p, &parent(&to), base(&to))?;
    let _ = std::fs::remove_file(&note);
    Ok(target)
}
/// Takes entries of the trash's files folder back to where they came from.
fn restore(paths: &[PathBuf], out: &mut Out) -> Done<()> {
    live::expect(paths.len() as u64, 0);
    for p in paths {
        if live::stopped() { return Err(Fail::Stopped); }
        let r = unbin(p).map(|target| {
            out.made.push(target.clone());
            out.step("trash", [target]);
        });
        live::item(&base(p).to_string_lossy());
        out.note(r)?;
    }
    Ok(())
}

// ---- compressed files
/// Runs the archiver and tells how much of what it has to read was read. It is stopped with the window.
fn press(cmd: &mut std::process::Command, name: &str) -> Done<()> {
    use std::process::Stdio;
    let mut child = cmd.env("LC_ALL", "C.UTF-8").stdin(Stdio::null()).stderr(Stdio::piped()).spawn().map_err(at(Path::new("bsdtar")))?;
    let mut err = child.stderr.take();
    let said = std::thread::spawn(move || { let mut b = Vec::new(); if let Some(e) = &mut err { let _ = std::io::Read::read_to_end(e, &mut b); } b });
    let io = format!("/proc/{}/io", child.id());
    let end = loop {
        match child.try_wait() {
            Ok(Some(s)) => break s,
            Ok(None) if live::stopped() => { let _ = child.kill(); let _ = child.wait(); return Err(Fail::Stopped); }
            Ok(None) => {
                if let Some(n) = crate::util::read(&io).lines().next().and_then(|l| l.strip_prefix("rchar: ")).and_then(|n| n.parse().ok()) { live::reached(n, name); }
                std::thread::sleep(std::time::Duration::from_millis(if live::live() { 60 } else { 15 }));
            }
            Err(e) => return Err(at(Path::new("bsdtar"))(e)),
        }
    };
    if end.success() { return Ok(()); }
    let words = String::from_utf8_lossy(&said.join().unwrap_or_default()).into_owned();
    let low = words.to_lowercase();
    Err(if low.contains("passphrase") || low.contains("encrypt") { Fail::Known("locked", name.into()) }
        else if low.contains("no space") { Fail::System(libc::ENOSPC, None, None) }
        else if low.contains("permission denied") { Fail::System(libc::EACCES, None, None) }
        else if low.contains("unrecognized") || low.contains("truncated") || low.contains("damaged") { Fail::Known("broken", name.into()) }
        else { Fail::Words(words.lines().next().unwrap_or("bsdtar").to_string()) })
}
/// Something of ours that is not ready yet, out of sight until it is.
fn hidden(folder: &Path, ext: &str) -> PathBuf {
    free(folder, OsStr::new(&format!(".skerry-{}{ext}", std::process::id())))
}
/// The name says the kind: .zip, .7z, .tar.gz, .tar.zst, .tar.xz.
fn pack(target: &Path, sources: &[PathBuf], out: &mut Out) -> Done<()> {
    let (folder, name) = (parent(target), base(target));
    proper(name)?;
    for s in sources { measure(s); }
    let half = hidden(&folder, &split(name).1.to_string_lossy());
    let mut cmd = std::process::Command::new("bsdtar");
    cmd.arg("-a").arg("-cf").arg(&half);
    for s in sources {
        let mut n = base(s).to_owned();
        // A name that starts like an option, or like another archive.
        if n.as_bytes().first().is_some_and(|c| b"-@".contains(c)) { n = Path::new(".").join(&n).into_os_string(); }
        cmd.arg("-C").arg(std::path::absolute(parent(s)).map_err(at(s))?).arg(n);
    }
    if let Err(f) = press(&mut cmd, &name.to_string_lossy()) { let _ = std::fs::remove_file(&half); return Err(f); }
    let t = carry(&half, &folder, name)?;
    out.made.push(t.clone());
    out.step("trash", [t]);
    Ok(())
}
/// Everything of an archive beside it: alone when it is only one thing, and in a folder with its name when it is many.
fn unpack(folder: &Path, sources: &[PathBuf], out: &mut Out) -> Done<()> {
    for s in sources { live::expect(1, s.metadata().map_or(0, |m| m.len())); }
    for s in sources {
        let name = base(s).to_string_lossy().into_owned();
        let stem = split(base(s)).0;
        let low = name.to_lowercase();
        let one = [".gz", ".xz", ".zst", ".bz2", ".lz4", ".z"].iter().any(|e| low.ends_with(e)) && !low.contains(".tar.");
        let half = hidden(folder, "");
        let r = if one {
            std::fs::File::create_new(&half).map_err(at(&half)).and_then(|f| press(std::process::Command::new("bsdcat").arg("--").arg(s).stdout(f), &name))
        } else {
            std::fs::create_dir(&half).map_err(at(&half)).and_then(|_| press(std::process::Command::new("bsdtar").arg("-xf").arg(s).arg("-C").arg(&half), &name))
        };
        let r = r.and_then(|_| {
            let alone = if one { None } else {
                let l: Vec<_> = std::fs::read_dir(&half).map_err(at(&half))?.map_while(Result::ok).take(2).collect();
                if l.is_empty() { return Err(Fail::Known("broken", name.clone())); }
                if l.len() == 1 { Some(l[0].path()) } else { None }
            };
            let t = match &alone { Some(p) => carry(p, folder, base(p)), None => carry(&half, folder, &stem) }?;
            out.made.push(t.clone());
            out.step("trash", [t]);
            Ok(())
        });
        if taken(&half) { let _ = burn(&half); }
        live::item(&name);
        out.note(r)?;
    }
    Ok(())
}

fn act(op: &str, paths: &[PathBuf], out: &mut Out) -> Done<()> {
    let fresh = |out: &mut Out, t: PathBuf| { out.made.push(t.clone()); out.step("trash", [t]); };
    match (op, paths.len()) {
        ("copy", 1..) => bring(&paths[0], &paths[1..], false, out),
        // What is pulled from one place to the other: it goes, or stays and is copied when it comes from another disk.
        ("take", 2..) => {
            let disk = |p: &Path| p.symlink_metadata().map(|m| m.dev()).ok();
            bring(&paths[0], &paths[1..], disk(&paths[1]) == disk(&real(&paths[0])), out)
        }
        ("move", 1..) => bring(&paths[0], &paths[1..], true, out),
        ("back", _) => back(paths, out),
        ("group", 2..) => group(&paths[0], &paths[1..], out),
        ("gather", 3..) => gather(&paths[0], paths[1].as_os_str(), &paths[2..], out),
        ("loose", 2..) => loose(paths, out),
        ("rename", 2) => rename(&paths[0], paths[1].as_os_str(), out),
        ("names", 2..) => names(paths, out),
        ("link", 3..) => link(&paths[0], &paths[1].to_string_lossy(), &paths[2..], out),
        ("mode", 2) => mode(&paths[0].to_string_lossy(), &paths[1], out),
        ("folder", 2) => {
            proper(paths[1].as_os_str())?;
            let t = free(&paths[0], paths[1].as_os_str());
            std::fs::create_dir(&t).map_err(at(&t))?;
            fresh(out, t);
            Ok(())
        }
        ("file", 2) => {
            proper(paths[1].as_os_str())?;
            let t = free(&paths[0], paths[1].as_os_str());
            std::fs::File::create_new(&t).map_err(at(&t))?;
            fresh(out, t);
            Ok(())
        }
        // A new file out of a model.
        ("file", 3) => {
            let t = free(&paths[0], paths[1].as_os_str());
            copy_file(&paths[2], &t)?;
            let now = libc::timespec { tv_sec: 0, tv_nsec: libc::UTIME_NOW };
            unsafe { libc::utimensat(libc::AT_FDCWD, cpath(&t).as_ptr(), [now, now].as_ptr(), 0) };
            fresh(out, t);
            Ok(())
        }
        ("pack", 2..) => pack(&paths[0], &paths[1..], out),
        ("unpack", 2..) => unpack(&paths[0], &paths[1..], out),
        ("trash", _) => trash(paths, out),
        ("restore", _) => restore(paths, out),
        ("erase", _) => erase(paths, out),
        ("empty", 0) => empty(out),
        ("wipe", _) => wipe(paths, out),
        // Several of these, one after the other: the way back of something that took more than one.
        ("steps", 1) => {
            let list: Vec<Vec<String>> = serde_json::from_str(&paths[0].to_string_lossy()).map_err(|e| Fail::Words(e.to_string()))?;
            for s in list {
                let Some((op, rest)) = s.split_first() else { continue };
                if op != "steps" { act(op, &rest.iter().map(PathBuf::from).collect::<Vec<_>>(), out)?; }
            }
            Ok(())
        }
        _ => Err(Fail::Words(String::new())),
    }
}

pub fn run(args: &[OsString]) -> i32 {
    let mut args = args.to_vec();
    if args.first().is_some_and(|a| a == "live") {
        args.remove(0);
        live::begin();
        // A list of files may be longer than a command line.
        if args.is_empty() {
            args = live::heard().and_then(|l| serde_json::from_str::<Vec<String>>(&l).ok()).unwrap_or_default().into_iter().map(OsString::from).collect();
        }
    }
    let op = args.first().map(|a| a.to_string_lossy().into_owned()).unwrap_or_default();
    let paths: Vec<PathBuf> = args.iter().skip(1).map(PathBuf::from).collect();
    let mut out = Out::default();
    let mut end = act(&op, &paths, &mut out);
    if matches!(&end, Err(Fail::Words(w)) if w.is_empty()) {
        eprintln!("files [live]: copy|move <folder> ... | back <now> <before> ... | rename <path> <name> | names <path> <name> ... | folder <folder> <name> | file <folder> <name> [template] | gather <folder> <name> ... | link <folder> <word> ... | mode <bits> <path> | pack <file> ... | unpack <folder> ... | trash ... | restore ... | erase ... | empty | wipe ...");
        return 1;
    }
    if end.is_ok() && !out.failed.is_empty() {
        let n = out.failed.len();
        end = Err(if n == 1 { out.failed.remove(0) } else { Fail::Many(out.failed.iter().map(|f| (String::new(), String::new(), f.long())).collect()) });
    }
    let mut line = json!({ "ok": end.is_ok(), "made": out.made.iter().map(|p| text(p)).collect::<Vec<_>>(), "undo": out.undo(), "skipped": out.skipped });
    if let Err(f) = end {
        let (code, about) = f.code();
        line["error"] = f.short().into();
        line["code"] = code.into();
        line["about"] = about.into();
    }
    crate::util::emit(&line);
    0
}

#[cfg(test)]
mod proof {
    use super::*;
    /// A folder of its own for each proof, with a trash inside. Nothing outside of it is ever named here.
    struct Top(PathBuf);
    impl Drop for Top { fn drop(&mut self) { let _ = burn(&self.0); } }
    fn top(name: &str) -> Top {
        let base = std::env::var_os("FILES_PROOF").map_or_else(|| std::env::current_exe().unwrap().parent().unwrap().to_path_buf(), PathBuf::from);
        let t = base.join(format!("proof-{name}-{}", std::process::id()));
        std::fs::create_dir(&t).unwrap();
        OWN.with(|o| *o.borrow_mut() = Some(t.join("Trash")));
        Top(t)
    }
    fn go(args: &[&str]) -> (Done<()>, Out) {
        let mut out = Out::default();
        let r = act(args[0], &args[1..].iter().map(PathBuf::from).collect::<Vec<_>>(), &mut out);
        (r, out)
    }
    fn undo(o: &Out) -> Out {
        let u = o.undo();
        let (r, o) = go(&u.iter().map(String::as_str).collect::<Vec<_>>());
        assert!(r.is_ok() && o.failed.is_empty(), "{}", r.err().map_or(String::new(), |f| f.long()));
        o
    }
    fn put(p: &Path, t: &str) { std::fs::create_dir_all(parent(p)).unwrap(); std::fs::write(p, t).unwrap(); }
    fn read(p: PathBuf) -> String { std::fs::read_to_string(p).unwrap_or_else(|_| "-".into()) }
    fn bits(p: &Path, m: u32) { std::fs::set_permissions(p, std::fs::Permissions::from_mode(m)).unwrap(); }
    macro_rules! s { ($p:expr) => { $p.to_str().unwrap() } }

    #[test]
    fn groups_and_comes_back() {
        let t = top("group");
        std::fs::create_dir_all(t.0.join("Music")).unwrap();
        for n in ["a.png", "b.png", "c.mp3"] { put(&t.0.join(n), n); }
        let (r, o) = go(&["group", s!(t.0), "=Pictures", s!(t.0.join("a.png")), s!(t.0.join("b.png")), "=Music", s!(t.0.join("c.mp3"))]);
        assert!(r.is_ok() && o.made.len() == 3 && t.0.join("Pictures/a.png").exists() && t.0.join("Music/c.mp3").exists() && o.undo()[0] == "loose");
        let back = undo(&o);
        assert!(t.0.join("a.png").exists() && !t.0.join("Pictures").exists() && t.0.join("Music").is_dir());
        undo(&back);
        assert!(t.0.join("Pictures/b.png").exists() && !t.0.join("b.png").exists());
    }
    #[test]
    fn only_what_is_in_a_trash_goes_for_good() {
        let t = top("erase");
        let (files, info, out) = (t.0.join("Trash/files"), t.0.join("Trash/info"), t.0.join("kept"));
        for d in [&files, &info, &out] { std::fs::create_dir_all(d).unwrap(); }
        put(&out.join("mine.txt"), "x");
        put(&files.join("old/a"), "x");
        put(&info.join("old.trashinfo"), "[Trash Info]");
        std::os::unix::fs::symlink(&out, files.join("link")).unwrap();
        for p in [out.join("mine.txt"), files.join(".."), files.join("old/a")] { assert!(!binned(&p) && go(&["erase", s!(p)]).0.is_err()); }
        // Closed to writing, as the folders some programs leave.
        bits(&files.join("old"), 0o500);
        assert!(go(&["erase", s!(files.join("old")), s!(files.join("link"))]).0.is_ok());
        assert!(!files.join("old").exists() && !info.join("old.trashinfo").exists() && out.join("mine.txt").exists());
    }
    #[test]
    fn the_trash_gives_back() {
        let t = top("trash");
        let odd = t.0.join("dir/100% boa, é.tar.gz");
        put(&odd, "one");
        let (r, o) = go(&["trash", s!(odd)]);
        assert!(r.is_ok() && !odd.exists() && o.undo()[0] == "restore");
        put(&odd, "two");
        let (_, p) = go(&["trash", s!(odd)]);
        assert!(t.0.join("Trash/files/100% boa, é.2.tar.gz").exists(), "two of one name");
        assert_eq!(whence(&t.0.join("Trash"), &t.0.join("Trash/info/100% boa, é.2.tar.gz.trashinfo")), Some(real(&odd)));
        std::fs::remove_dir(t.0.join("dir")).unwrap();
        let again = undo(&p);
        assert_eq!(read(odd.clone()), "two");
        undo(&o);
        assert_eq!(read(t.0.join("dir/100% boa, é (2).tar.gz")), "one");
        undo(&again);
        assert!(!odd.exists());
        // Dragged out of the trash to another folder: the name it had, and nothing left behind.
        put(&t.0.join("out.txt"), "three"); put(&t.0.join("to/x"), "");
        let _ = go(&["trash", s!(t.0.join("out.txt"))]);
        put(&t.0.join("out.txt"), "four");
        let _ = go(&["trash", s!(t.0.join("out.txt"))]);
        let (r, o) = go(&["move", s!(t.0.join("to")), s!(t.0.join("Trash/files/out.2.txt"))]);
        assert!(r.is_ok() && read(t.0.join("to/out.txt")) == "four" && !t.0.join("Trash/info/out.2.txt.trashinfo").exists());
        undo(&o);
        assert!(!t.0.join("to/out.txt").exists() && t.0.join("Trash/info/out.2.txt.trashinfo").exists());
        // The trash cannot go into itself.
        assert!(go(&["trash", s!(t.0.join("Trash"))]).1.failed.len() == 1 && t.0.join("Trash/files").is_dir());
        assert!(bins() == [t.0.join("Trash")] && go(&["empty"]).0.is_ok());
        assert!(std::fs::read_dir(t.0.join("Trash/files")).unwrap().count() == 0 && std::fs::read_dir(t.0.join("Trash/info")).unwrap().count() == 0);
    }
    #[test]
    fn taken_names_are_never_lost() {
        let t = top("clash");
        put(&t.0.join("a/n.txt"), "new"); put(&t.0.join("b/n.txt"), "old"); put(&t.0.join("a/d/in.txt"), "new"); put(&t.0.join("b/d/in.txt"), "old"); put(&t.0.join("a/d/more.txt"), "more");
        let (r, o) = go(&["copy", s!(t.0.join("b")), s!(t.0.join("a/n.txt"))]);
        assert!(r.is_ok() && read(t.0.join("b/n (2).txt")) == "new" && read(t.0.join("b/n.txt")) == "old");
        undo(&o);
        assert!(!t.0.join("b/n (2).txt").exists());
        // Replaced, and a folder joined to the one that is there.
        for moves in [false, true] {
            let mut h = Hand { moves, all: Some(Pick::Replace), left: 0 };
            let mut o = Out::default();
            for n in ["n.txt", "d"] { assert!(place(&mut h, &t.0.join("a").join(n), &t.0.join("b"), OsStr::new(n), &mut o).is_ok()); }
            assert!(read(t.0.join("b/n.txt")) == "new" && read(t.0.join("b/d/in.txt")) == "new" && read(t.0.join("b/d/more.txt")) == "more" && t.0.join("a/d").exists() != moves);
            let redo = undo(&o);
            assert!(read(t.0.join("b/n.txt")) == "old" && read(t.0.join("b/d/in.txt")) == "old" && !t.0.join("b/d/more.txt").exists() && read(t.0.join("a/d/in.txt")) == "new");
            let again = undo(&redo);
            assert!(read(t.0.join("b/n.txt")) == "new");
            undo(&again);
            assert!(read(t.0.join("b/n.txt")) == "old" && read(t.0.join("a/n.txt")) == "new");
        }
        let mut o = Out::default();
        assert!(place(&mut Hand { moves: true, all: Some(Pick::Skip), left: 0 }, &t.0.join("a/n.txt"), &t.0.join("b"), OsStr::new("n.txt"), &mut o).is_ok() && o.skipped == 1 && t.0.join("a/n.txt").exists());
        assert!(matches!(go(&["copy", s!(t.0.join("a/d")), s!(t.0.join("a"))]).1.failed[0], Fail::Known("inside", _)));
        // Beside itself it is a second one.
        assert!(go(&["copy", s!(t.0.join("a")), s!(t.0.join("a/n.txt"))]).0.is_ok() && read(t.0.join("a/n (2).txt")) == "new");
        assert!(go(&["copy", s!(t.0.join("a")), s!(t.0.join("a/n (2).txt"))]).0.is_ok() && t.0.join("a/n (3).txt").exists() && !t.0.join("a/n (2) (2).txt").exists());
        std::fs::write(t.0.join("a/trip (2024).txt"), "x").unwrap();
        assert!(go(&["copy", s!(t.0.join("a")), s!(t.0.join("a/trip (2024).txt"))]).0.is_ok() && t.0.join("a/trip (2024) (2).txt").exists());
        for p in ["a/n (3).txt", "a/trip (2024).txt", "a/trip (2024) (2).txt"] { std::fs::remove_file(t.0.join(p)).unwrap(); }
    }
    #[test]
    fn another_disk_and_a_closed_folder() {
        let t = top("disk");
        let far = std::env::temp_dir().join(format!("skerry-far-{}", std::process::id()));
        std::fs::create_dir(&far).unwrap();
        let apart = far.metadata().unwrap().dev() != t.0.metadata().unwrap().dev();
        assert!(apart, "the two folders are on one disk");
        put(&t.0.join("d/a.txt"), "a"); put(&t.0.join("d/e/b.txt"), "b");
        std::os::unix::fs::symlink("a.txt", t.0.join("d/link")).unwrap();
        let (r, o) = go(&["move", s!(far), s!(t.0.join("d"))]);
        assert!(r.is_ok() && !t.0.join("d").exists() && read(far.join("d/e/b.txt")) == "b" && is_link(&far.join("d/link")));
        undo(&o);
        assert!(read(t.0.join("d/a.txt")) == "a" && !far.join("d").exists());
        // Pulled from another disk it is copied; on the same one it moves.
        let (r, o) = go(&["take", s!(far), s!(t.0.join("d"))]);
        assert!(r.is_ok() && t.0.join("d/a.txt").exists() && far.join("d/a.txt").exists() && o.undo()[0] == "trash");
        std::fs::create_dir(far.join("in")).unwrap();
        assert!(go(&["take", s!(far.join("in")), s!(far.join("d"))]).0.is_ok() && far.join("in/d/a.txt").exists() && !far.join("d").exists());
        std::fs::remove_dir_all(far.join("in")).unwrap();
        // What cannot leave its folder stays whole, and no copy of it is left behind.
        bits(&t.0.join("d"), 0o500);
        let (_, o) = go(&["move", s!(far), s!(t.0.join("d/a.txt")), s!(t.0.join("d/e"))]);
        assert!(o.failed.len() == 2 && o.failed.iter().all(|f| f.code().0 == "denied") && std::fs::read_dir(&far).unwrap().count() == 0 && t.0.join("d/a.txt").exists());
        bits(&t.0.join("d"), 0o700);
        // One file of many that cannot be read: a move leaves everything where it was, and a copy brings the others.
        bits(&t.0.join("d/a.txt"), 0);
        assert!(go(&["move", s!(far), s!(t.0.join("d"))]).1.failed.len() == 1 && !far.join("d").exists() && t.0.join("d/e/b.txt").exists());
        let (r, o) = go(&["copy", s!(far), s!(t.0.join("d"))]);
        assert!(r.is_ok() && o.failed.len() == 1 && far.join("d/e/b.txt").exists() && !far.join("d/a.txt").exists() && o.undo()[0] == "trash");
        bits(&far.join("d"), 0o500);
        assert!(go(&["copy", s!(far.join("d")), s!(t.0.join("d/e/b.txt"))]).1.failed[0].code().0 == "denied");
        assert!(burn(&far).is_ok());
    }
    #[test]
    fn many_names_at_once() {
        let t = top("names");
        for n in ["a", "b", "c"] { put(&t.0.join(n), n); }
        let p = |n: &str| t.0.join(n).to_str().unwrap().to_string();
        // One takes the name the other leaves.
        let (r, o) = go(&["names", &p("a"), "b", &p("b"), "a"]);
        assert!(r.is_ok() && read(t.0.join("a")) == "b" && read(t.0.join("b")) == "a");
        undo(&o);
        assert!(read(t.0.join("a")) == "a");
        for bad in [["x", "x"], ["c", "y"], ["x/y", "z"]] {
            assert!(go(&["names", &p("a"), bad[0], &p("b"), bad[1]]).0.is_err() && read(t.0.join("a")) == "a" && read(t.0.join("b")) == "b");
        }
        assert!(go(&["rename", &p("a"), "b"]).0.is_err() && go(&["rename", &p("a"), "."]).0.is_err());
        let (r, o) = go(&["gather", s!(t.0), "New", &p("a"), &p("b")]);
        assert!(r.is_ok() && t.0.join("New/a").exists());
        undo(&o);
        assert!(t.0.join("a").exists() && !t.0.join("New").exists());
        let (_, o) = go(&["link", s!(t.0), "shortcut", &p("a")]);
        assert!(read(t.0.join("a (shortcut)")) == "a");
        undo(&o);
        assert!(t.0.join("a").exists() && !taken(&t.0.join("a (shortcut)")));
        let (_, o) = go(&["mode", "600", &p("a")]);
        assert!(t.0.join("a").metadata().unwrap().mode() & 0o777 == 0o600);
        undo(&o);
        assert!(t.0.join("a").metadata().unwrap().mode() & 0o777 != 0o600);
    }
    #[test]
    fn packs_and_unpacks() {
        let t = top("pack");
        put(&t.0.join("x/é.txt"), "one"); put(&t.0.join("@y"), "two");
        for e in ["zip", "tar.gz", "tar.zst", "7z"] {
            let z = t.0.join(format!("z.{e}"));
            let (r, o) = go(&["pack", s!(z), s!(t.0.join("x")), s!(t.0.join("@y"))]);
            assert!(r.is_ok() && z.exists(), "{e} {}", r.err().map_or(String::new(), |f| f.long()));
            let (r, p) = go(&["unpack", s!(t.0), s!(z)]);
            assert!(r.is_ok() && p.failed.is_empty() && read(t.0.join("z/x/é.txt")) == "one" && read(t.0.join("z/@y")) == "two", "{e}");
            undo(&p); undo(&o);
            assert!(!z.exists() && !t.0.join("z").exists());
        }
        assert!(go(&["pack", s!(t.0.join("one.zip")), s!(t.0.join("x"))]).0.is_ok());
        // Only one thing inside: it comes by itself, beside the one that is there.
        assert!(go(&["unpack", s!(t.0), s!(t.0.join("one.zip"))]).0.is_ok() && read(t.0.join("x (2)/é.txt")) == "one");
        put(&t.0.join("bad.zip"), "nothing");
        assert!(go(&["unpack", s!(t.0), s!(t.0.join("bad.zip"))]).1.failed.len() == 1);
        assert!(!std::fs::read_dir(&t.0).unwrap().any(|e| e.unwrap().file_name().to_string_lossy().starts_with(".skerry")));
    }
    /// Only the decision is asked here; nothing is given to what deletes unless it is a file of this proof.
    #[test]
    fn what_is_never_deleted_for_good() {
        let t = top("sacred");
        let home = t.0.join("people/me");
        put(&home.join("docs/a"), "a");
        for p in [home.clone(), t.0.join("people"), t.0.clone(), home.join("missing")] { assert!(sacred(&p, &home), "{}", text(&p)); }
        for p in ["/", "/usr", "/proc", "/tmp"] { assert!(sacred(Path::new(p), &home), "{p}"); }
        assert!(!sacred(&home.join("docs"), &home) && !sacred(&home.join("docs/a"), &home));
    }
}
