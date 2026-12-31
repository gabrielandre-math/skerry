// One small program behind the islands. Each subcommand does one job and leaves, except `load` and `guard`.
mod accent;
mod assistant;
mod finder;
mod shapes;
mod load;
mod connector;
mod colors;
mod end;
mod team;
mod figure;
mod gtk;
mod guard;
mod history;
mod command;
mod machine;
mod level;
mod nvml;
mod files;
mod preview;
mod repair;
mod sentinel;
mod sound;
mod util;

fn main() {
    let args: Vec<std::ffi::OsString> = std::env::args_os().skip(1).collect();
    let words: Vec<String> = args.iter().map(|a| a.to_string_lossy().into_owned()).collect();
    // Under the name `skerry` it is the command the person types.
    if std::env::args_os().next().is_some_and(|n| std::path::Path::new(&n).file_name().is_some_and(|n| n == "skerry")) {
        std::process::exit(command::run(&words));
    }
    let rest = words.get(1..).unwrap_or(&[]);
    let code = match words.first().map(String::as_str) {
        Some("load") => load::run(),
        Some("end") => end::run(rest),
        Some("files") => files::run(&args[1..]),
        Some("colors") => colors::run(rest),
        Some("accent") => accent::run(rest),
        Some("shapes") => shapes::run(rest),
        Some("preview") => preview::run(rest),
        Some("gtk") => gtk::run(),
        Some("lighten") => level::lighten(rest),
        Some("machine") => machine::run(),
        Some("sound") => sound::run(rest),
        Some("skerry") => command::run(rest),
        Some("guard") => guard::run(rest),
        Some("repair") => repair::run(rest),
        Some("team") => team::run(rest),
        Some("sentinel") => sentinel::run(rest),
        _ => {
            eprintln!("usage: skerry-core load | end [--force] pid:start... | files <action> ... | colors auto|exact|monitor | accent <picture> [light] | shapes <icon>... | guard | team ... | sentinel ... | repair ... | preview ... | gtk | machine | lighten <video> <picture> | skerry ...");
            2
        }
    };
    std::process::exit(code);
}
