// File operations for the file manager. Nothing is ever overwritten and nothing is ever deleted for good:
// a taken name gets a number, and removing means the trash. Prints one JSON line: {"ok", "error", "made", "undo"}.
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
            Fail::Many(l) => format!("[{}]", l.iter().map(|(a, b, c)| format!("({}, {}, {})", quoted(a), quoted(b), quoted(c))).collect::<Vec<_>>().join(", ")),
        }
    }
    fn short(&self) -> String {
        match self { Fail::System(n, ..) => strerror(*n), _ => self.long() }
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

/// The name itself, or the first "name (2)" that is free.
fn free(folder: &Path, name: &OsStr) -> PathBuf {
    let mut target = folder.join(name);
    let (stem, ext) = split(name);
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
    Fail::Words(format!("{}: a folder cannot go into itself", base(s).to_string_lossy()))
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

/// One file with its dates and permissions. The new one must not exist yet, not even by a race.
fn copy_file(src: &Path, dst: &Path) -> Done<()> {
    if is_link(src) {
        relink(src, dst)?;
        return dress(src, dst);
    }
    if src.metadata().is_ok_and(|m| m.file_type().is_fifo()) {
        return Err(Fail::Words(format!("`{}` is a named pipe", text(src))));
    }
    let mut a = std::fs::File::open(src).map_err(at(src))?;
    let mut b = std::fs::OpenOptions::new().write(true).create_new(true).mode(0o666).open(dst).map_err(at(dst))?;
    let mut moved = 0u64;
    loop {
        // Lets the file system share the blocks when it can.
        let n = unsafe { libc::copy_file_range(a.as_raw_fd(), std::ptr::null_mut(), b.as_raw_fd(), std::ptr::null_mut(), 1 << 30, 0) };
        match check(n as i64) {
            Ok(0) if moved > 0 => break,
            Ok(n) if n > 0 => moved += n as u64,
            // Files of /proc and some mounts answer nothing here, or refuse: read them the plain way.
            r => {
                if let Err(e) = r && moved > 0 {
                    return Err(both(src, dst)(e));
                }
                let mut block = vec![0u8; 1 << 20];
                loop {
                    let n = std::io::Read::read(&mut a, &mut block).map_err(both(src, dst))?;
                    if n == 0 {
                        break;
                    }
                    b.write_all(&block[..n]).map_err(both(src, dst))?;
                }
                break;
            }
        }
    }
    drop(b);
    dress(src, dst)
}

/// A whole folder. One file that fails does not stop the others; all that failed are told at the end.
fn copy_tree(src: &Path, dst: &Path) -> Done<()> {
    let list: Vec<_> = std::fs::read_dir(src).map_err(at(src))?.collect::<Result<_, _>>().map_err(at(src))?;
    std::fs::create_dir_all(parent(dst)).map_err(at(dst))?;
    std::fs::create_dir(dst).map_err(at(dst))?;
    let mut failed = Vec::new();
    for e in list {
        let (from, to) = (e.path(), dst.join(e.file_name()));
        let folder = e.file_type().is_ok_and(|t| t.is_dir());
        match if folder { copy_tree(&from, &to) } else { copy_file(&from, &to) } {
            Ok(()) => {}
            Err(Fail::Many(l)) => failed.extend(l),
            Err(f) => failed.push((text(&from), text(&to), f.long())),
        }
    }
    if let Err(f) = dress(src, dst) {
        failed.push((text(src), text(dst), f.long()));
    }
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
            Err(_) => {}
        }
        if is_link(src) {
            relink(src, &target)?;
            std::fs::remove_file(src).map_err(at(src))?;
        } else if src.is_dir() {
            if real(&target).starts_with(real(src)) {
                return Err(Fail::Words(format!("Cannot move a directory '{}' into itself '{}'.", text(src), text(&target))));
            }
            copy_tree(src, &target)?;
            std::fs::remove_dir_all(src).map_err(at(src))?;
        } else {
            copy_file(src, &target)?;
            std::fs::remove_file(src).map_err(at(src))?;
        }
        return Ok(target);
    }
}

type Outcome = Done<(Vec<PathBuf>, Vec<OsString>)>;

fn undo(op: &str, paths: &[PathBuf]) -> Vec<OsString> {
    std::iter::once(op.into()).chain(paths.iter().map(|p| p.clone().into_os_string())).collect()
}

fn copy(folder: &Path, sources: &[PathBuf]) -> Outcome {
    let mut made = Vec::new();
    for s in sources {
        if inside(folder, s) {
            return Err(refuse(s));
        }
        let target = free(folder, base(s));
        made.push(target.clone());
        if s.is_dir() && !is_link(s) { copy_tree(s, &target)? } else { copy_file(s, &target)? }
    }
    let u = undo("trash", &made);
    Ok((made, u))
}

fn shift(folder: &Path, sources: &[PathBuf]) -> Outcome {
    let (mut made, mut way) = (Vec::new(), Vec::new());
    for s in sources {
        if inside(folder, s) {
            return Err(refuse(s));
        }
        if real(&parent(s)) == real(folder) {
            continue;
        }
        let target = carry(s, folder, base(s))?;
        made.push(target.clone());
        way.extend([target, s.clone()]);
    }
    let u = if way.is_empty() { Vec::new() } else { undo("back", &way) };
    Ok((made, u))
}

fn back(pairs: &[PathBuf]) -> Outcome {
    let mut made = Vec::new();
    for p in pairs.chunks_exact(2) {
        made.push(carry(&p[0], &parent(&p[1]), base(&p[1]))?);
    }
    Ok((made, Vec::new()))
}

fn rename(path: &Path, name: &OsStr) -> Outcome {
    let word = name.to_string_lossy();
    if word.trim().is_empty() || word.contains('/') || word == "." || word == ".." {
        return Err(Fail::Words("that name cannot be used".into()));
    }
    let target = parent(path).join(name);
    if target == path {
        return Ok((vec![path.into()], Vec::new()));
    }
    let there = || Fail::Words(format!("{word} already exists"));
    if taken(&target) {
        return Err(there());
    }
    slide(path, &target).map_err(|e| if e.raw_os_error() == Some(libc::EEXIST) { there() } else { both(path, &target)(e) })?;
    Ok((vec![target.clone()], undo("back", &[target, path.into()])))
}

fn trash(paths: &[PathBuf]) -> Outcome {
    for p in paths {
        let r = std::process::Command::new("gio").args(["trash", "--"]).arg(p).stdin(std::process::Stdio::null()).output().map_err(at(Path::new("gio")))?;
        if !r.status.success() {
            let said = String::from_utf8_lossy(&r.stderr).trim().to_string();
            return Err(Fail::Words(if said.is_empty() { format!("{}: could not go to the trash", text(p)) } else { said }));
        }
    }
    Ok((Vec::new(), Vec::new()))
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

/// Takes entries of the trash's files folder back to where they came from.
fn restore(paths: &[PathBuf]) -> Outcome {
    let mut made = Vec::new();
    for p in paths {
        let home = parent(&parent(p));
        let mut name = base(p).to_owned();
        name.push(".trashinfo");
        let info = home.join("info").join(name);
        let note = std::fs::read(&info).map_err(at(&info))?;
        let Some(line) = note.split(|c| *c == b'\n').find_map(|l| l.strip_prefix(b"Path=")) else { return Err(Fail::Words(String::new())) };
        // In the trash of another disk the path is told from the top of that disk.
        let whence = parent(&home).join(unquote(line.trim_ascii()));
        std::fs::create_dir_all(parent(&whence)).map_err(at(&parent(&whence)))?;
        let target = carry(p, &parent(&whence), base(&whence))?;
        std::fs::remove_file(&info).map_err(at(&info))?;
        made.push(target);
    }
    let u = undo("trash", &made);
    Ok((made, u))
}

pub fn run(args: &[OsString]) -> i32 {
    let paths: Vec<PathBuf> = args.iter().skip(1).map(PathBuf::from).collect();
    let op = args.first().map(|a| a.to_string_lossy().into_owned()).unwrap_or_default();
    let result = match (op.as_str(), paths.len()) {
        ("copy", 1..) => copy(&paths[0], &paths[1..]),
        ("move", 1..) => shift(&paths[0], &paths[1..]),
        ("back", _) => back(&paths),
        ("rename", 2) => rename(&paths[0], paths[1].as_os_str()),
        ("folder", 2) => {
            let t = free(&paths[0], paths[1].as_os_str());
            std::fs::create_dir(&t).map_err(at(&t)).map(|_| (vec![t.clone()], undo("trash", &[t])))
        }
        ("file", 2) => {
            let t = free(&paths[0], paths[1].as_os_str());
            std::fs::File::create_new(&t).map_err(at(&t)).map(|_| (vec![t.clone()], undo("trash", &[t])))
        }
        ("trash", _) => trash(&paths),
        ("restore", _) => restore(&paths),
        _ => {
            eprintln!("files: copy <folder> ... | move <folder> ... | back <now> <before> ... | rename <path> <name> | folder|file <folder> <name> | trash ... | restore ...");
            return 1;
        }
    };
    let line = match result {
        Ok((made, undo)) => json!({ "ok": true, "made": made.iter().map(|p| text(p)).collect::<Vec<_>>(), "undo": undo.iter().map(|p| p.to_string_lossy()).collect::<Vec<_>>() }),
        Err(f) => json!({ "ok": false, "error": f.short(), "made": [], "undo": [] }),
    };
    crate::util::emit(&line);
    0
}
