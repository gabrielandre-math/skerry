use crate::util::read;
use std::os::unix::fs::MetadataExt;

/// Ends the user's own processes. The start time must still match, so a reused pid is never hit.
pub fn run(args: &[String]) -> i32 {
    let sig = if args.iter().any(|a| a == "--force") { libc::SIGKILL } else { libc::SIGTERM };
    let (mut done, mut failed) = (0, Vec::new());
    for item in args.iter().filter(|a| *a != "--force") {
        let parts: Vec<&str> = item.split(':').collect();
        let [pid, start] = parts[..] else {
            eprintln!("end: expected pid:start, got {item}");
            return 1;
        };
        let Ok(n) = pid.trim().parse::<i32>() else { continue };
        let fd = unsafe { libc::syscall(libc::SYS_pidfd_open, n, 0) } as i32;
        if fd < 0 {
            continue;
        }
        let stat = read(&format!("/proc/{n}/stat"));
        let same = stat.rsplit_once(')').is_some_and(|(_, t)| t.split_whitespace().nth(19) == Some(start));
        let mine = std::fs::metadata(format!("/proc/{n}")).is_ok_and(|m| m.uid() == unsafe { libc::getuid() });
        let sent = same && mine && unsafe { libc::syscall(libc::SYS_pidfd_send_signal, fd, sig, std::ptr::null::<u8>(), 0) } == 0;
        if sent { done += 1 } else { failed.push(pid) }
        unsafe { libc::close(fd) };
    }
    crate::util::emit(&serde_json::json!({ "done": done, "failed": failed }));
    0
}
