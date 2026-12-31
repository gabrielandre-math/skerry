![Skerry](docs/images/banner.webp)

Skerry gives [Omarchy](https://omarchy.org) a dock, a menu bar, glass panels, windows that minimize into the dock, and wallpapers that move.

I made it for the computer I use all day. It runs on top of Omarchy, keeps your keys and your files, and leaves with one command.

[Install](#install) | [Keys](#keys) | [How to leave](#how-to-leave) | [What it costs](#what-it-costs) | [Privacy](#privacy) | [Limits](#limits)

![The desktop with Files, a terminal and a note open, the dock below and the menu bar above](docs/images/preview.webp)

## See it

![The pointer runs over the dock, a window goes into its icon and comes back](docs/images/dock-moving.webp)

| | |
|---|---|
| ![Start open over a window](docs/images/start.webp)<br>**Start.** Pinned apps, recent ones, and all of them below. | ![Start showing what it found](docs/images/search.webp)<br>**Search.** Open it and type. Apps, files, sums and the web. |
| ![Quick settings on the right](docs/images/quick.webp)<br>**Quick settings.** Network, sound per app, screenshot, theme. | ![A live preview above the dock](docs/images/dock-preview.webp)<br>**Previews.** The window itself, live, above its icon. |
| ![Files showing a picture](docs/images/files-preview.webp)<br>**Files.** Space shows what is inside without opening it. | ![Task Manager](docs/images/tasks.webp)<br>**Task Manager.** What the computer is doing, and which app is doing it. |

![Four moments of a window going into the dock](docs/images/minimize.webp)

*Minimizing, in four moments. The window goes to the icon it belongs to, wherever the dock is.*

## What it does

### The dock

Icons grow under the pointer and their neighbors make room. Hover to see the windows of an app, click to bring them back, right click for the menu. It can live on any of the four edges, change size, and hide while there are windows.

![The dock on the left edge](docs/images/dock-left.webp)

### The menu bar

The name of the app in front and the workspaces are on the left. The day and the song are in the middle. Processor, memory, disk, weather, network and sound are on the right. It can also be a column on one side. Rest the pointer on a part of it and the details come down.

| | |
|---|---|
| ![The day under the menu bar](docs/images/menubar-day.webp) | ![The weather under the menu bar](docs/images/menubar.webp) |

A click opens more. The day panel keeps your appointments, a to do list, a timer, the song, notifications and what you copied.

![The day panel](docs/images/day.webp)

### Windows

Hold `ALT` and press `TAB` to see the windows live. Press `F3` and the open windows tidy themselves up. Press it again for the next layout. Drag a window to an edge and it takes that half.

| | |
|---|---|
| ![Live windows while holding ALT and TAB](docs/images/switcher.webp)<br>Switching | ![All the windows and workspaces](docs/images/organizer.webp)<br>All of them, with the workspaces above |
| ![Three windows side by side](docs/images/arrange.webp)<br>Tidied up with `F3` | ![A window dragged to the right edge](docs/images/snap.webp)<br>Snapping to an edge |

### What you copied

Text, pictures, links and colors, with search. Pin what you use every day.

![The list of what was copied](docs/images/clips.webp)

### Files and Task Manager

Files has tabs, previews, search and undo. Task Manager has an overview, processes, graphs, cooling, a page for crashes and one for your agents.

| | |
|---|---|
| ![The home folder](docs/images/files.webp) | ![The graphs](docs/images/tasks-performance.webp) |

### Eleven themes

Nine dark and two light. A theme changes the windows, the terminal, the editor and the wallpaper together, as every Omarchy theme does.

They all come with the installer. Each one is also a theme by itself, with its videos, and works on Omarchy without the rest: [Aurora](https://github.com/gabrielandre-math/omarchy-skerry-aurora-theme), [Dawn](https://github.com/gabrielandre-math/omarchy-skerry-dawn-theme), [Dusk](https://github.com/gabrielandre-math/omarchy-skerry-dusk-theme), [Ember](https://github.com/gabrielandre-math/omarchy-skerry-ember-theme), [Forest](https://github.com/gabrielandre-math/omarchy-skerry-forest-theme), [Graphite](https://github.com/gabrielandre-math/omarchy-skerry-graphite-theme), [Lagoon](https://github.com/gabrielandre-math/omarchy-skerry-lagoon-theme), [Nebula](https://github.com/gabrielandre-math/omarchy-skerry-nebula-theme), [Night](https://github.com/gabrielandre-math/omarchy-skerry-night-theme), [Sakura](https://github.com/gabrielandre-math/omarchy-skerry-sakura-theme) and [Tahoe](https://github.com/gabrielandre-math/omarchy-skerry-tahoe-theme).

![Every theme](docs/images/themes.webp)

![Going from one theme to another](docs/images/theme-moving.webp)

| | |
|---|---|
| ![The desktop in a light theme](docs/images/desktop-light.webp) | ![The desktop with nothing open](docs/images/desktop-empty.webp) |

### Wallpapers

Each theme has its own scenes, filmed by people who allow them to be shared. Add your own pictures and videos, or search Wikimedia Commons and NASA from the same window.

![The Wallpapers window](docs/images/wallpapers.webp)

### Notifications and volume

| | |
|---|---|
| ![Three notifications](docs/images/notifications.webp) | ![The volume pill](docs/images/volume.webp) |

### Crashes

When a program closes by itself, Skerry says which one and why, and opens it again. If you want, one of your agents can look for the cause and repair what is safe. This is off until you choose it. A repair that changed files has an Undo. It needs the `crashes` part of the installer.

![The page that lists the crashes](docs/images/crashes.webp)

### A team of agents

Omarchy can hold accounts of several coding agents, and more than one account of the same agent. Skerry lets you share the work between them. In Settings, each account gets the jobs you tick: crashes, services, settings files, what an update left out of place, memory, processor, disk, temperature, starting up. An account can also be kept for you. It then does nothing until you call it.

![Three accounts in Settings, each with its jobs](docs/images/agents-settings.webp)

`SUPER` `U` opens the place to ask. Ask for a change on the desktop, or send the text you selected, or a piece of the screen. Each account has its own queue, so two can work at the same time.

![Requests and what came of them](docs/images/agents.webp)

- Nothing starts by itself until you tick it.
- An agent can change a few settings folders, and they are copied first. If the check afterwards finds something worse, everything goes back. What changed has an Undo.
- It can run a short list of Omarchy's own commands, such as the theme, the font and the bar. When a step needs your password, you see the command and decide.
- Tidying Downloads is a proposal. Files only move after you say yes, and they can go back.
- Jobs that start by themselves stop when an account has used 80% of its limit, and there are at most eight in a day.
- Each agent's own program does the signing in. Skerry never sees a password or a token, and never hands a job to another account because a limit ended.

[apps/agents.json](apps/agents.json) says which agents can work like this and how each one is called.

### Notices about the computer

A small program looks at the computer every 15 seconds. It calls no agent, and speaks only when something stays out of the ordinary:

- Memory is running short, or a program keeps growing. What has been out of sight for ten minutes goes to swap first.
- Something out of sight has been using the processor for minutes. A button keeps it on one core until its window is back.
- The disk is filling up, or losing space fast.
- A service stopped and did not come back. A button starts it again.
- The processor is hot with little to do, or the pump stopped.
- There is a mistake in the Hyprland settings you have just saved.
- The computer took much longer to start, or an update left something out of place.

If you gave that subject to an account, it looks into it first and the notice brings the cause. Each kind has a switch, and each notice has a "Don't tell me again". It takes 11 MB of memory. This also comes with the `crashes` part.

### Settings

Everything above can be changed there, and it changes as you touch it.

| | |
|---|---|
| ![The Bar page in Settings](docs/images/settings.webp) | ![The Themes page in Settings](docs/images/settings-themes.webp) |

## It adjusts to your computer

Skerry looks at the graphics card, the memory, the battery and the screens, and picks a level. You can pick another in Settings.

| | Full | Light | Low |
|---|---|---|---|
| Wallpaper | the whole video | a 1080p copy at 30 frames | a photo |
| Behind windows | as you choose | the video rests | a photo |
| Glass | full blur | lighter blur | the lightest blur |
| Light on the border | runs | still | still |

When something is missing, such as a package or video decoding, Settings says what to install.

![The performance level in Settings](docs/images/levels.webp)

## Keys

| Keys | What happens |
|---|---|
| `SUPER` alone, or `SUPER` `D` | Start |
| `SUPER` `R` | Quick search |
| `SUPER` `N` | Day panel |
| `SUPER` `P` | Quick settings |
| `SUPER` `CTRL` `V` | What you copied |
| `SUPER` `M` | Minimize the window |
| `SUPER` `E` | Files |
| `CTRL` `SHIFT` `ESC` | Task Manager |
| `SUPER` `U` | Ask an agent |
| `SUPER` `SHIFT` `U` | Ask about the selected text |
| `SUPER` `ALT` `U` | Ask about a piece of the screen |
| `ALT` `TAB` | Switch windows |
| `F3` | Tidy up the windows, again for the next layout |
| `SHIFT` `F3` | See all windows |
| `CTRL` `ALT` arrows | Send the window to a side |
| `Space`, in Files | See what is inside |
| Right click on the empty desktop | Desktop menu |

If you have already given one of these combinations another job, the installer asks before taking it.

## Install

You need Omarchy 4.6 or newer, with Hyprland 0.57 or newer.

```bash
git clone https://github.com/gabrielandre-math/skerry
cd skerry
./install
```

Or bring it as a plugin, and click the button "Set up Skerry" that appears in the bar:

```bash
omarchy plugin add https://github.com/gabrielandre-math/skerry --enable
```

The installer shows what will change and asks before it starts. To only read the list:

```bash
./install --dry-run
```

You choose the parts: the bar, the motion of the windows, the apps, the themes, GTK colors, video wallpaper, and crashes with the notices. The last two are not marked at first. The videos are a separate download, and you see the size before it begins.

Two small programs are compiled on your computer, so it needs Rust. If it is not there, the installer offers to install it. Without Rust you still get the bar and the themes, with empty meters.

Then open Settings from Start, or run `skerry-settings`. [docs/install.md](docs/install.md) has the details of each part and of updating.

## How to leave

To go back to the bar of Omarchy for a while, and return later:

```bash
skerry off
skerry on
```

To remove everything:

```bash
skerry uninstall
```

Your configuration files go back to what they were, and what you changed in them since then stays. Everything that was added goes to the trash, in one folder.

## What it costs

Measured on a desktop with a mid-range NVIDIA card, one window open. The numbers are for the whole card, and another session was running on it at the same time, so look at the difference between the lines. Processor use is a share of one core.

| 1920x1080 | Card, power | Card, use | Hyprland | Video player | Video memory |
|---|---|---|---|---|---|
| Full | 63.5 W | 47% | 4.5% | 6.7% | 513 MB |
| Light | 58.3 W | 41% | 2.0% | 2.9% | 282 MB |
| Light, behind a maximized window | 53.6 W | 38% | 0.3% | 0.3% | 282 MB |
| Low | 54.9 W | 38% | 0.9% | 0% | 0 |

| 3840x2160 | Card, power | Card, use | Hyprland | Video player |
|---|---|---|---|---|
| Full | 70.6 W | 57% | 4.6% | 9.0% |
| Light | 63.7 W | 47% | 2.2% | 3.7% |
| Light, behind a maximized window | 53.2 W | 38% | 0.3% | 0.4% |
| Low | 57.1 W | 38% | 0.9% | 0% |

If the graphics card cannot decode the video, the processor has to, and the whole video takes 79% of one core. Skerry chooses the photo on those computers.

## Privacy

There is no account and no telemetry. What you copy, your appointments and your notifications stay on your computer.

These are the things that use the network:

- The weather comes from wttr.in, for the place set in Omarchy.
- A web search from Start opens your browser, when you choose that line.
- Wallpapers searches Wikimedia Commons, NASA, Pexels or Pixabay when you ask it to. The last two need a key of your own.
- The installer downloads Rust libraries, and the videos if you want them.
- If you use agents, the account that does a job receives what you asked and the facts about it: names of programs, windows and files, parts of the system log and, for a crash, its stack. It goes to the company behind that account. While it works, an agent can read files of yours to find the cause. It is told to leave passwords, keys, browser profiles and messages alone. Settings says this on the page where you choose.

## Limits

- It is made for Omarchy 4.6 and Hyprland 0.57. It does not run on other desktops.
- I use it on one computer, with an NVIDIA card and two screens. AMD, Intel and laptops were only tested with simulated hardware. If you have one of those, your report helps a lot.
- The limits that choose the level are estimates. If the choice is wrong for your computer, change it in Settings and tell me.
- The interface is in English and Brazilian Portuguese.
- The buttons on the title bar need the package `omarchy-hyprland-titlebars`.

## Build and contribute

The bar and the apps are QML, for Quickshell. The two programs behind them are Rust.

```bash
cd core && cargo build --release --locked && cargo test --release
cd ../engine && cargo build --release --locked && cargo test --release
omarchy plugin validate ..
```

Run `./install` again after a change. It copies the files and open windows take them.

Bug reports, translations, themes and fixes are welcome. Paste what `skerry doctor` prints when you report a problem: it lists versions and missing pieces, and no names. [CONTRIBUTING.md](CONTRIBUTING.md) says where each thing is.

## License

The code is under the [MIT license](LICENSE), by Gabriel Andre.

The scenes belong to their authors, under CC BY 4.0 or CC BY-SA 4.0. [CREDITS.md](CREDITS.md) names each one, with links and what was changed. The pictures on this page show those scenes and keep the same licenses.

Skerry is made for Omarchy and is not part of it.
