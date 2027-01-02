# Installing, updating and taking out

## Parts

| Part | What it adds | In the usual set |
|---|---|---|
| `bar` | The dock, the information group, the panels, the volume pill, the notifications and the menu that answers to the pointer | always |
| `motion` | Springs, shadow, light on the border, buttons on the left of the title bar | yes |
| `apps` | Settings, Files, Task Manager and Wallpapers | yes |
| `themes` | Eleven themes with their pictures | yes |
| `gtk` | GTK programs in the colors of the theme, and OBS, Kdenlive, LocalSend and Moonlight | yes |
| `lock` | The clock, the day and the music around the password of Omarchy's own lock screen | yes |
| `video` | Video wallpaper, played by `owe` | no |
| `crashes` | Opens a program again after a crash, and says so. Tells you about memory, processor, disk, services and temperature | no |

`./install` asks which ones you want. `./install --parts bar,apps` answers in advance. The bar works alone.

`omarchy plugin add https://github.com/gabrielandre-math/skerry --enable` brings the files and puts one button in your bar, "Set up Skerry". It opens the same installer in a terminal. Nothing else changes until you say yes there.

## Your files

These get lines of ours. A copy is kept before the first change. When one of them is a link, a file takes its place, what it leads to is not changed, and the uninstall puts the link back.

| File | What goes in |
|---|---|
| `~/.config/hypr/hyprland.lua` | One line, or two with `motion`, marked `-- skerry` |
| `~/.config/omarchy/shell.json` | The layout of the bar |
| `~/.config/omarchy/shell.toml` | The height of the bar and the glass of the menus, between marks |
| `~/.config/gtk-3.0/gtk.css`, `~/.config/gtk-4.0/gtk.css` | Three lines at the top |
| `~/.config/obs-studio/user.ini`, `~/.config/kdenliverc`, the settings of LocalSend | With `gtk`: the color theme, only where it is still the one the program came with |

Everything else goes to folders of its own. If one of those is a link, or a folder of yours can be written by everyone, the installer says which and stops before it changes anything. Key combinations that you have bound yourself stay yours if you say so.

## The lock screen

Omarchy's own lock takes the password, checks it and unlocks. `lock` only draws around it, and only after its screen was made once without a fault. When the shell starts, Skerry asks the lock whether it answers. If it does not, the one of Omarchy comes back by itself. To go back by hand, turn it off in Settings, Desktop, or run `omarchy plugin disable io.github.gabrielandre-math.skerry-lock` and `omarchy plugin enable omarchy.lock`.

## What comes from the network

| What | From | When |
|---|---|---|
| Rust libraries listed in `core/Cargo.lock` and `engine/Cargo.lock` | crates.io | When it compiles |
| `rust`, `inter-font`, `owe`, `ffmpeg`, `omarchy-hyprland-titlebars` | The repositories Omarchy already uses | Only the ones missing, after you say yes |
| Videos of the themes | The releases page of this project | Only if you ask, with the size shown first |
| Weather | wttr.in | While the day panel shows it |
| Search for wallpapers | The sources listed in Wallpapers | When you search |

## Crashes, notices and your agents

The part `crashes` opens a program again and shows a notification. The same small program tells you when memory, processor, disk, services or temperature stay out of the ordinary.

Agents are separate. None works on its own until you tick a job for it in Settings, Agents. That page says what an account receives. It goes to the company behind that account. What you ask with `SUPER` `U` works without the part `crashes`.

To use a second account of the same agent, choose "Add another account" on that page. The agent's own program opens in a terminal to sign you in, and the account you were using stays in use.

| Where | What is there |
|---|---|
| `~/.local/state/skerry/team` | What you asked, the answers, and the copies made before a change |
| `~/.local/state/skerry/sentinel` | The last notices, and the ones you silenced |
| `~/.local/share/skerry/agents.json` | Which agents can work on their own, and how each one is called |

## Updating

`git pull`, then `./install` again. It changes only what is different, and leaves your settings and your bar as they are. When the bar itself changed, the shell starts again by itself, so you see the new one at once.

## Taking out

`skerry uninstall` gives back each file as it was. If you changed one of them since, your changes stay and only our lines go. What was added goes to the trash in one folder, so nothing is lost. Packages stay, because other programs may use them, and their names are shown at the end.
