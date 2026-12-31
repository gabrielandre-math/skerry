# Contributing

Thank you for looking under the hood.

## Reporting a problem

Run `./doctor` (or `skerry doctor`) and paste what it prints. It lists versions, sensors and missing pieces, and no names or addresses. Say what you did, what you expected and what happened. A short recording helps when the problem is about motion.

## Changing something

| Folder | What is in it |
|---|---|
| `plugin/` | The bar: dock, information group, panels |
| `extras/` | The volume pill and the notifications |
| `apps/` | Settings, Files, Task Manager and Wallpapers |
| `core/` | The program behind them, in Rust |
| `engine/` | The wallpaper manager's engine, in Rust |
| `hypr/` | Window rules, keys and motion for Hyprland |
| `themes/`, `themed/` | Themes, and the templates for GTK programs |
| `setup/` | What `install`, `uninstall` and `doctor` share |

1. Install from your clone with `./install`. Run it again after a change: it copies the files and the windows take them without being closed.
2. Check your work: `omarchy plugin validate .`, `qmllint` on the QML files you changed, and `cargo test --release` in `core/` or `engine/`.
3. Test the way out too. After `./uninstall`, your configuration must be as it was before `./install`.
4. Keep commits small, with a message that says what changes for the person who uses it.

## A few rules

- Text on the screen goes in `i18n/`, in every language that is there.
- Colors come from the theme. Fixed colors are only for charts.
- Anything that moves must rest when nobody sees it, and must respect the level in Settings.
- Nothing leaves the computer unless the person asked for it.
- Pictures, icons, sounds and videos need a license that allows them to be shared. Add them to `CREDITS.md`.
