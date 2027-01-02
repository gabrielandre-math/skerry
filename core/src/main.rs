// One small program behind the islands. Each subcommand does one job and leaves, except `load` and `guard`.
mod going;
mod devices;
mod accent;
mod tuner;
mod assistant;
mod folders;
mod audio;
mod finder;
mod shapes;
mod load;
mod connector;
mod controls;
mod colors;
mod running;
mod hush;
mod day;
mod end;
mod team;
mod figure;
mod gadgets;
mod graph;
mod gtk;
mod guard;
mod history;
mod command;
mod evidence;
mod standard;
mod lights;
mod machine;
mod measure;
mod level;
mod nvml;
mod files;
mod profile;
mod preview;
mod programs;
mod hearing;
mod root;
mod repair;
mod sentinel;
mod sound;
mod screens;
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
        Some("devices") => devices::run(rest),
        Some("gadgets") => gadgets::run(rest),
        Some("load") => load::run(),
        Some("end") => end::run(rest),
        Some("folders") => folders::run(&args[1..]),
        Some("files") => files::run(&args[1..]),
        Some("colors") => colors::run(rest),
        Some("accent") => accent::run(rest),
        Some("shapes") => shapes::run(rest),
        Some("preview") => preview::run(rest),
        Some("gtk") => gtk::run(),
        Some("wear") => programs::wear(&words[1..].iter().map(String::as_str).collect::<Vec<_>>()),
        Some("lighten") => level::lighten(rest),
        Some("lights") => lights::run(rest),
        Some("machine") => machine::run(),
        Some("sound") => sound::run(rest),
        Some("screens") => screens::run(rest),
        Some("skerry") => command::run(rest),
        Some("guard") => guard::run(rest),
        Some("repair") => repair::run(rest),
        Some("audio") => audio::run(rest),
        Some("team") => team::run(rest),
        Some("sentinel") => sentinel::run(rest),
        Some("day") => day::run(&rest.iter().map(String::as_str).collect::<Vec<_>>()),
        _ => {
            eprintln!("usage: skerry-core load | end [--force] pid:start... | files <action>|live ... | folders [size|trash|find|children|list|card|programs|disks|mount|unmount|eject] ... | colors auto|exact|monitor | accent <picture> [light] | shapes <icon>... | guard | team ... | sentinel ... | day ... | repair ... | preview ... | gtk | wear <program>... | gadgets | devices | lights ... | machine | audio ... | lighten <video> <picture> | skerry ...");
            2
        }
    };
    std::process::exit(code);
}
