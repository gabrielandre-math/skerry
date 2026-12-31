# Contributing

Thank you for looking under the hood.

## Reporting a problem

Run `./doctor` (or `skerry doctor`) and paste what it prints. It lists versions, sensors and missing pieces, and no names or addresses. Say what you did, what you expected and what happened. A short recording helps when the problem is about motion.

## Changing something

| Folder | What is in it |
|---|---|
| `plugin/` | The bar: dock, information group, panels, gadgets and the assistant |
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

## A connector of your own

The assistant can use a program of yours as one more service. Make a folder in `~/.config/omarchy/skerry/connectors/<id>` with a `connector.json`:

```json
{
  "name": "Library",
  "logo": "mark.svg",
  "night": "mark-dark.svg",
  "run": ["library"],
  "pulse": 5,
  "enter": true,
  "how": "the books this person borrowed and what is reserved for them",
  "news": "a book that is due, a reservation that arrived"
}
```

`run` is a program in that folder, with its first arguments. `pulse` is how many minutes there are between two looks, and zero or nothing means that it is only asked when needed. `night` is the logo for dark themes. `enter` says that it has a sign-in of its own. The program is called with:

| Arguments | What it answers |
|---|---|
| `beat` | One JSON object: `{"state": "on", "at": <seconds>, "counts": [...], "items": [...]}`. With `"state": "login"` the gadget offers to sign in |
| `search <request>` | Text with what answers the request |
| `look <seconds>` | Text with what happened since then |
| `enter` | Opens its own sign-in, and leaves with 0 when it is done |

An item has `id`, `title`, `line`, `who`, `at`, `url`, `mine` and `urgent`. Only what is new and has `mine` is told. The first beat only learns. A count has `n`, `name` and `url`. With a `pulse`, the connector also has a gadget in the gallery.

## A few rules

- Text on the screen goes in `i18n/`, in every language that is there.
- Colors come from the theme. Fixed colors are only for charts.
- Anything that moves must rest when nobody sees it, and must respect the level in Settings.
- Nothing leaves the computer unless the person asked for it.
- Pictures, icons, sounds and videos need a license that allows them to be shared. Add them to `CREDITS.md`.
