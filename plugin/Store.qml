pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import Quickshell.Wayland
import qs.Commons
import "Parse.js" as Parse

// Everything the islands read, polled once however many monitors there are.
Singleton {
  id: store

  readonly property string home: Quickshell.env("HOME")
  readonly property string stateDir: home + "/.local/state/omarchy"

  Words { id: strings; directory: Qt.resolvedUrl("i18n") }
  function t(key) { return strings.t(key) }
  readonly property var locale: Qt.locale(strings.formats)
  // How the days are called here, for what is written with one in it. English and Portuguese are always understood.
  // A day in short, in the order of each language, made from the long forms its texts bring: with its weekday, without it, and only the number of it.
  readonly property string dayForm: brief(t("cal.day")).replace(/^ddd, /, "ddd ")
  readonly property string dateForm: brief(t("g.digital.date"))
  readonly property string numberForm: dayForm.replace(/ ?MMM ?/, " ").replace(/M[月월] ?/, "").trim()
  function brief(form) { return form.replace("dddd", "ddd").replace("MMMM", "MMM").replace(/ 'de' /g, " ") }
  function day(d, form) { return locale.toString(d, form) }
  // The name of a month by itself is not the one it has inside a date, and the year comes first for some.
  function monthName(d) { return /M[月월]/.test(dateForm) ? locale.toString(d, dateForm.slice(0, 2)) : locale.standaloneMonthName(d.getMonth(), Locale.LongFormat) }
  function monthYear(d) { var first = t("cal.full").match(/^yyyy[^Md]*/); return first ? locale.toString(d, first[0]) + monthName(d) : monthName(d) + " " + d.getFullYear() }
  readonly property var days: ({ today: t("today"), tomorrow: t("clock.tomorrow"), days: [0, 1, 2, 3, 4, 5, 6].map(function(n) { return locale.standaloneDayName(n, Locale.LongFormat) }) })
  function bytes(n) { var u = ["B", "KB", "MB", "GB", "TB"], i = 0; n = Number(n) || 0; while (n >= 1000 && i < 4) { n /= 1000; i++ } return n.toLocaleString(locale, "f", i && n < 10 ? 1 : 0) + " " + u[i] }

  // ---- panels, opened by click or by key: omarchy-shell islands toggle start
  signal switching(string what, string screen)
  signal panelRequested(string panel, string screen)
  // Something flew into the information group.
  signal caught()
  // What is standing in the bar, for the check after an update (`skerry check`).
  property var standing: ({})
  function stand(kind) { standing[kind] = (standing[kind] || 0) + 1 }
  IpcHandler {
    target: "skerry"
    function apps(): string { return String(store.dockItems.length) }
    function health(): string { return Object.keys(store.standing).sort().join(" ") }
    function toggle(panel: string): void {
      store.panelRequested(panel, Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "")
    }
    // Alt + Tab: "next" and "prev" open it or move on, "done" goes to the chosen window.
    function windows(what: string): void { store.switching(what, Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "") }
    // Changes the wallpaper with a dissolve: "next", "prev" or a picture.
    function paper(which: string): void { store.paper(which) }
    function edge(where: string): string { return store.setEdge(where) ? store.edge : "left, right, top or bottom" }
  }

  // A window has just opened in sight on that screen.
  signal windowCame(string screen)
  // Esc, whoever has the keyboard: what is in the hand goes back to where it was.
  signal escaped()
  // Shift, for what lies on the desktop: that has no keyboard, and a click there does not say it.
  property bool shifted: false
  // Keys come as Hyprland events: "skerry:windows:next", "skerry:panel:start".
  Connections {
    target: Hyprland
    function onRawEvent(e) {
      if (e.name === "configreloaded") { homesProc.running = true; store.glassToasts(store.toasting) }
      // Which monitor changed workspace is only known by asking.
      if (/^(workspacev2|moveworkspacev2|changeworkspaceid|createworkspacev2|destroyworkspacev2)$/.test(e.name)) { Hyprland.refreshMonitors(); Hyprland.refreshWorkspaces() }
      // A program asking for its own window to be minimized (a button it draws itself).
      if (e.name === "minimized" && /,1$/.test(e.data)) { Hyprland.dispatch("skerry_windows.minimize(\"" + e.data.split(",")[0].replace(/[^0-9a-fx]/gi, "") + "\")"); return }
      if (e.name === "openwindow") { var on = Hyprland.monitors.values.find(function(m) { return m.activeWorkspace && m.activeWorkspace.name === e.data.split(",")[1] }); if (on) store.windowCame(on.name) }
      if (e.name === "closewindow") { delete store.kept["0x" + e.data]; delete store.lately["0x" + e.data] }
      if (e.name === "activewindowv2" && e.data) store.lately["0x" + e.data] = ++store.turns
      if (e.name !== "custom" || e.data.indexOf("skerry:") !== 0) return
      var p = e.data.split(":"), screen = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
      if (p[1] === "windows") store.switching(p[2], screen)
      else if (p[1] === "esc") store.escaped()
      else if (p[1] === "shift") store.shifted = p[2] === "1"
      else if (p[1] === "modes") modesProc.running = true
      else if (p[1] === "zone" && p[2] === "stays") { store.zoning("", Qt.rect(0, 0, 0, 0)); Knock.play("snap") }
      else if (p[1] === "zone") store.zoning(p.length > 6 ? p.slice(2, -4).join(":") : "", p.length > 6 ? Qt.rect(Number(p[p.length - 4]), Number(p[p.length - 3]), Number(p[p.length - 2]), Number(p[p.length - 1])) : Qt.rect(0, 0, 0, 0))
      else if (p[1] === "panel") { if (p[2] === "assistant" && !store.parked) { store.sit(store.marks[screen]) } store.panelRequested(p[2], screen) }
      else if (p[1] === "notice") store.told(p[2], screen)
      else if (p[1] === "desk" && p[2] === "up") store.deskLet(Number(p[3]))
      else if (p[1] === "desk" && p.length >= 5) store.pressedDesk(p[2], Number(p[3]), Number(p[4]))
      else if (p[1] === "back" && p[2]) { var back = ToplevelManager.toplevels.values.filter(function(w) { return store.addressOf(w) === p[2] })[0]; if (back) store.show(back) }
      else if (p[1] === "minimize" && p.length >= 8) store.tucking(p[2], Qt.rect(Number(p[3]), Number(p[4]), Number(p[5]), Number(p[6])), p.slice(7).join(":"))
      else if (p[1] === "recede" && p.length >= 5) store.sinking(p[2], p[3].split(";").map(function(b) { var n = b.split(",").map(Number); return { x: n[0], y: n[1], width: n[2], height: n[3] } }), p.slice(4).join(":"))
    }
  }

  // Workspace -> "floating", "dwindle" or "scrolling", as Omarchy keeps them; "default" is for the others.
  property var modes: ({ "default": "dwindle" })
  // Whether the organizer was asked to lay the windows out right away.
  property bool hurried: false
  // The assistant has something to say, on the screen the person is at.
  signal told(string id, string screen)
  // The conversation grows out of what was touched: where that is on its screen, or nothing for the middle.
  property rect seat: Qt.rect(0, 0, 0, 0)
  property Item seated: null
  // Where the assistant lives in the bar of each screen, and the conversation that was left there.
  property var marks: ({})
  property var parked: null
  property bool returning: false
  // The middle of its mark on that screen, or nothing when the bar does not show it.
  function markOn(name) {
    var item = marks[name], w = item && item.visible && item.width > 1 ? item.QsWindow.window : null
    if (!w || !w.origin) return null
    var p = item.mapToItem(null, item.width / 2, item.height / 2)
    return { x: w.origin.x + p.x, y: w.origin.y + p.y, side: !w.flat }
  }
  signal received(string screen)
  // The pointer is on something that opens the conversation: it can get ready.
  signal nearing(string what)
  // Where a thing of the shell is on its screen.
  function rectOf(item) {
    var w = item && item.visible && item.width > 1 ? item.QsWindow.window : null
    if (!w || !w.origin) return Qt.rect(0, 0, 0, 0)
    var p = item.mapToItem(null, 0, 0)
    return Qt.rect(w.origin.x + p.x, w.origin.y + p.y, item.width, item.height)
  }
  function sit(item) { seat = rectOf(item); seated = seat.width > 0 ? item : null }
  // What it came out of may be gone by the time it closes: then it goes back into its mark.
  function settleSeat(screen) { if (!seated || marks[screen] !== seated && !(seated.visible && seated.QsWindow.window && seated.QsWindow.window.visible)) sit(marks[screen]) }
  // A card of the desktop asks for a panel of the bar: it comes out beside the card, and goes back into it.
  property Item inviting: null
  property Item visiting: null
  // How far to the right the cards reach: the panel leaves them all in sight.
  property real shore: 0
  // From a card of the bar: it goes, and what was asked for comes.
  signal parting()
  function turnTo(panel, item) { var w = item.QsWindow.window; parting(); panelRequested(panel, w && w.screen ? w.screen.name : homeScreen) }
  function settings(page) { parting(); run("uwsm-app -- $HOME/.local/bin/skerry-settings " + page) }
  function watch(page) { parting(); run("uwsm-app -- $HOME/.local/bin/skerry-tasks " + page) }
  function visit(panel, item, screen, reach) { inviting = item; shore = reach; panelRequested(panel, screen); invited.restart() }
  readonly property Timer invited: Timer { interval: 1500; onTriggered: store.inviting = null }
  // What pours things into the bar, one for each screen.
  property var pourers: ({})
  function talk(item) {
    var w = item ? item.QsWindow.window : null
    if (!w || !w.origin || !w.screen) { run("hyprctl dispatch 'hl.dsp.event(\"skerry:panel:assistant\")'"); return }
    if (!(parked && marks[w.screen.name] === item)) { sit(item); parked = null }
    panelRequested("assistant", w.screen.name)
  }
  function modeOf(id) { return modes[id] || modes["default"] }
  function arrange(id, mode) { Quickshell.execDetached([home + "/.local/bin/skerry", "arrange", String(id), mode]) }
  Process {
    id: modesProc
    running: true
    command: ["bash", "-c", "cd \"${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/workspace-layouts\" 2>/dev/null && sed -n 's/.*\\(workspace = \"\\([0-9]*\\)\", mode\\|default\\) = \"\\([a-z]*\\)\".*/\\2 \\3/p' *.lua"]
    stdout: StdioCollector { onStreamFinished: { var m = { "default": "dwindle" }; text.split("\n").forEach(function(l) { var p = l.split(" "); if (p.length === 2) m[p[0] || "default"] = p[1] }); store.modes = m } }
  }
  // Omarchy's own shortcut calls the workspaces widget of its bar, which is not on this one.
  IpcHandler { target: "omarchy.workspaces"; function refresh(): void { modesProc.running = true } }

  // Monitor -> the numbered workspaces the configuration gives it.
  property var homes: ({})
  // [{ key, id, name }], the workspaces a monitor owns and any other it has.
  function spotsOf(monitor) {
    if (!monitor) return []
    var out = (homes[monitor.name] || []).map(function(n) { return { key: String(n), id: n, name: String(n) } }), all = Hyprland.workspaces.values
    for (var i = 0; i < all.length; i++) {
      var w = all[i]
      if (!w.monitor || w.monitor.name !== monitor.name || /^special/.test(w.name) || out.some(function(o) { return o.id === w.id })) continue
      out.push({ key: w.id > 0 ? String(w.id) : "name:" + w.name, id: w.id, name: w.name })
    }
    return out.sort(function(a, b) { return (a.id > 0 ? a.id : 1e6) - (b.id > 0 ? b.id : 1e6) })
  }
  Process {
    id: homesProc
    running: true
    command: ["bash", "-c", "hyprctl workspacerules -j | jq -c '[.[]|select(.monitor and (.workspaceString|test(\"^[0-9]+$\")))]|group_by(.monitor)|map({key:.[0].monitor,value:map(.workspaceString|tonumber)|sort})|from_entries'"]
    stdout: StdioCollector { onStreamFinished: { try { store.homes = JSON.parse(text) } catch (e) {} } }
  }

  // ---- the glass bends the wallpaper in use, and the accent follows it when asked to
  Process {
    running: true
    command: ["inotifywait", "-mq", "-e", "create,moved_to", "--format", "%f", store.stateDir + "/current"]
    stdout: SplitParser { onRead: function(name) { if (name === "background" || name === "theme") { fresh.restart(); if (Look.prefs.auto === true) tint.restart() } } }
  }
  Connections { target: Look; function onPaleChanged() { if (Look.prefs.auto) tint.restart() } }
  Timer { id: fresh; interval: 250; onTriggered: { Look.lookProc.running = true; if (store.dressed) paperDress.running = true } }
  // Below the full level a new wallpaper takes its lighter form. At the full one that matters only when Omarchy brings back, with a
  // theme, the lighter form it had seen there. What arrives during a passage is seen to at its end.
  // The level itself is worked out at the start, and when the computer goes to the battery or comes back.
  readonly property bool dressed: Look.level !== "full" || Look.paper.indexOf("/skerry/paper/") > 0
  onDressedChanged: if (dressed) paperDress.running = true
  onVeilChanged: if (veil === "" && dressed) paperDress.running = true
  Process { id: paperDress; command: [store.home + "/.local/bin/skerry", "level", "paper"] }
  Process { id: leveling; running: true; command: [store.home + "/.local/bin/skerry", "level"]; onExited: Look.levelFile.reload() }
  readonly property bool unplugged: UPower.onBattery
  onUnpluggedChanged: leveling.running = true
  Timer { id: tint; interval: 900; onTriggered: Quickshell.execDetached([store.home + "/.local/bin/skerry", "accent", "auto"]) }

  // ---- short sounds, off until asked for: nothing of them is loaded before
  signal noticed()
  // What happened, by the name of its sound. The helper decides whether it is heard: see sound.rs.
  function sound(event) { if (Look.prefs.sounds === true) Quickshell.execDetached([home + "/.local/share/skerry/skerry-core", "sound", event, Qt.resolvedUrl("sounds").toString().replace("file://", "")]) }
  // Only the bar listens for what happens; a window of ours that looks in here does not.
  LazyLoader { active: Look.prefs.sounds === true && Lights.hosted; component: Component { Sounds {} } }

  // ---- the layer of notifications is always there and mostly empty: its blur is on only while something may be showing
  property bool toasting: true
  function glassToasts(on) { toasting = on; Hyprland.dispatch("skerry_windows.notices(" + on + ")"); if (on) toastRest.restart() }
  Process {
    running: true
    command: ["dbus-monitor", "--session", "--profile", "interface='org.freedesktop.Notifications',member='Notify'"]
    stdout: SplitParser { onRead: function(line) { if (line.indexOf("Notify") >= 0) { store.noticed(); if (store.toasting) toastRest.restart(); else store.glassToasts(true) } } }
  }
  FileView { id: toastFile; path: store.stateDir + "/notifications/live.json"; printErrors: false; blockLoading: true }
  Timer { id: toastRest; interval: 15000; running: true; onTriggered: { toastFile.reload(); toastFile.waitForJob(); if ((toastFile.text() || "[]").trim() === "[]") store.glassToasts(false); else restart() } }

  // A shell that starts draws the still over the video that is already playing; give the screen back to it.
  Timer { property int seen: 0; interval: seen ? 5000 : 1500; running: seen < 2; repeat: true; onTriggered: { seen++; Quickshell.execDetached([store.home + "/.local/bin/skerry", "paper", "alive"]) } }

  // The monitor that holds the gadgets and the files of the desktop: the one of the first workspace, or the first there is.
  readonly property string homeScreen: {
    var all = Quickshell.screens, own = all.find(function(s) { return homes[s.name] && homes[s.name].indexOf(1) >= 0 })
    return own ? own.name : all.length ? all[0].name : ""
  }
  // The desktop of each monitor, for the menu to ask what is under the pointer.
  property var desks: ({})
  property var shelves: ({})

  // ---- changing the wallpaper
  signal deskAsked(string screen, real x, real y)
  // The button that asked came up again, after the pointer went that far.
  signal deskLet(real far)
  signal unveil()
  property string veil: ""
  property var covered: ({})
  property string nextPaper: ""
  property double paperSince: Date.now()
  // The islands lie over the desktop: a press on one of them is theirs.
  // Set by the notifications: whether the pointer is on one of them.
  property var onNotice: null
  // How deep the dock lies along an edge of a screen, for what is on the wallpaper to keep out of it.
  function docked(screen, edge) {
    var d = screen ? (lands[screen.name] || {}).dock : null
    if (!d || !(d.width > 0) || Look.prefs.hide) return 0
    var at = d.height > d.width ? (d.x < screen.width / 2 ? "left" : "right") : d.y < screen.height / 2 ? "top" : "bottom"
    return at !== edge ? 0 : edge === "left" ? d.x + d.width : edge === "right" ? screen.width - d.x : edge === "top" ? d.y + d.height : screen.height - d.y
  }
  function pressedDesk(screen, x, y) {
    if (Pen.over || onNotice && onNotice()) return
    var spots = lands[screen] || {}
    for (var k in spots) { var b = spots[k]; if (x >= b.x && x < b.x + b.width && y >= b.y && y < b.y + b.height) return }
    deskAsked(screen, x, y)
  }
  function paper(which) { if (paperTake.running || paperSwap.running || veil !== "") return; paperSince = Date.now(); paperTake.exec([home + "/.local/bin/skerry", "paper", "copy", which]) }
  Process {
    id: paperTake
    stdout: StdioCollector { onStreamFinished: {
      var out = text.trim().split("\n")
      if (out.length < 2) return
      store.nextPaper = out[1]; store.covered = ({})
      if (out[0] === "-") paperSwap.exec([store.home + "/.local/bin/skerry", "paper", "swap", store.nextPaper])
      else { store.veil = "file://" + out[0]; paperLate.restart() }
    } }
  }
  function veiled(screen) {
    covered[screen] = true
    if (!paperSwap.running && Quickshell.screens.every(function(s) { return covered[s.name] })) goPaper()
  }
  function goPaper() { if (nextPaper === "") return; paperLate.stop(); var to = nextPaper; nextPaper = ""; paperSwap.exec([home + "/.local/bin/skerry", "paper", "swap", to]) }
  // A screen that is off never draws; it must not hold the others.
  Timer { id: paperLate; interval: 900; onTriggered: store.goPaper() }
  Process { id: paperSwap; onExited: { store.unveil(); if (store.veil === "") return; paperGone.restart() } }
  Timer { id: paperGone; interval: 1600; onTriggered: store.veil = "" }
  Timer {
    interval: 20000; repeat: true; running: Number(Look.prefs.rotate) > 0
    onTriggered: if (Date.now() - store.paperSince >= Number(Look.prefs.rotate) * 60000) store.paper("next")
  }

  // ---- load
  property real cpu: 0
  property real steady: 0
  property real cpuTemp: 0
  property var cpuHistory: []
  property var memHistory: []
  property real memTotal: 1
  property real memUsed: 0
  property real diskTotal: 1
  property real diskFree: 0
  property var lastCpu: null

  FileView { id: statFile; path: "/proc/stat"; blockLoading: true; printErrors: false }
  FileView { id: memFile; path: "/proc/meminfo"; blockLoading: true; printErrors: false }
  FileView { id: tempFile; blockLoading: true; printErrors: false }
  Process {
    running: true
    command: ["bash", "-c", "for h in /sys/class/hwmon/hwmon*; do case $(<$h/name) in coretemp|k10temp|zenpower) echo $h/temp1_input; break;; esac; done"]
    stdout: StdioCollector { onStreamFinished: tempFile.path = text.trim() }
  }
  function readLoad() {
    statFile.reload(); memFile.reload()
    var f = String(statFile.text()).split("\n")[0].trim().split(/\s+/).slice(1, 9).map(Number)
    if (f.length === 8) {
      var idle = f[3] + f[4], total = f.reduce(function(a, b) { return a + b }, 0)
      if (lastCpu && total > lastCpu.total) {
        var now = Math.max(0, Math.min(100, 100 * (1 - (idle - lastCpu.idle) / (total - lastCpu.total))))
        // Small wobbles stay unseen: each one would redraw every monitor for half a second.
        steady = steady + 0.5 * (now - steady)
        if (Math.abs(steady - cpu) >= 2.5) cpu = steady
        cpuHistory = cpuHistory.concat([now]).slice(-26)
      }
      lastCpu = { idle: idle, total: total }
    }
    var mem = String(memFile.text())
    var all = /MemTotal:\s+(\d+)/.exec(mem), free = /MemAvailable:\s+(\d+)/.exec(mem)
    if (all && free) { memTotal = Number(all[1]); memUsed = memTotal - Number(free[1]); memHistory = memHistory.concat([100 * memUsed / memTotal]).slice(-26) }
    if (tempFile.path != "") { tempFile.reload(); cpuTemp = Number(tempFile.text()) / 1000 || 0 }
  }
  Timer { interval: 2000; running: true; repeat: true; triggeredOnStart: true; onTriggered: store.readLoad() }

  Process {
    id: diskProc
    command: ["df", "-B1", "--output=size,avail", "/"]
    stdout: StdioCollector {
      onStreamFinished: {
        var n = text.trim().split("\n").pop().trim().split(/\s+/).map(Number)
        if (n.length === 2 && n[0] > 0) { store.diskTotal = n[0]; store.diskFree = n[1] }
      }
    }
  }
  Timer { interval: 60000; running: true; repeat: true; triggeredOnStart: true; onTriggered: diskProc.running = true }

  // ---- clock
  SystemClock { id: clock; precision: SystemClock.Minutes }
  readonly property date now: clock.date
  readonly property string today: Parse.dayKey(now)

  // ---- who and how long
  property string firstName: ""
  property int upFor: 0
  readonly property string uptime: t("uptime").arg(upFor >= 60 ? Math.floor(upFor / 60) + " h " + (upFor % 60) + " min" : upFor + " min")
  Process {
    running: true
    command: ["bash", "-c", "n=$(getent passwd \"$USER\" | cut -d: -f5 | cut -d, -f1); [ -n \"$n\" ] || n=$(git config --global user.name); echo \"${n:-${USER%%[-_.]*}}\""]
    stdout: StdioCollector { onStreamFinished: { var n = text.trim().split(" ")[0]; store.firstName = n.charAt(0).toUpperCase() + n.slice(1) } }
  }
  FileView { id: upFile; path: "/proc/uptime"; blockLoading: true; printErrors: false }

  // ---- weather, for the place set in Omarchy
  property string weatherIcon: ""
  property string weatherTemp: ""
  property var weather: null
  property string weatherName: ""
  function weatherSymbol(code, hour) {
    var night = hour >= 18 || hour < 6, c = Number(code)
    if (c === 113) return night ? "moon" : "sun"
    if (c === 116) return night ? "cloudmoon" : "partly"
    if (c === 119 || c === 122) return "cloud"
    if (c === 143 || c === 248 || c === 260) return "fog"
    if (c === 200 || c >= 386 && c <= 392) return "storm"
    if (c === 179 || c === 227 || c === 230 || c >= 323 && c <= 338 || c === 368 || c === 371 || c === 395) return "snow"
    return "rain"
  }
  function weatherGlyph(code, hour) {
    var night = hour >= 18 || hour < 6, c = String(code)
    return c === "113" && night ? "󰖔" : c === "116" && night ? "󰼱" : (weatherGlyphs[c] || "󰖗")
  }
  readonly property var weatherGlyphs: ({
    "113": "󰖙", "116": "󰖕", "119": "󰖐", "122": "󰖐", "143": "󰖑", "248": "󰖑", "260": "󰖑",
    "200": "󰙾", "386": "󰙾", "389": "󰙾", "392": "󰙾", "395": "󰖘",
    "227": "󰖘", "230": "󰖘", "323": "󰖘", "326": "󰖘", "329": "󰖘", "332": "󰖘", "335": "󰖘", "338": "󰖘", "368": "󰖘", "371": "󰖘"
  })
  Process {
    id: weatherProc
    command: ["bash", "-c", "place=$(timeout 5 omarchy-weather-location) || exit 1; q=$(jq -rn --arg p \"$place\" '$p|@uri'); curl -fsS --max-time 8 \"https://wttr.in/$q?format=j1\" | jq -c --arg p \"$place\" '{t:.current_condition[0].temp_C,c:.current_condition[0].weatherCode,place:($p|split(\",\")[0]),feel:.current_condition[0].FeelsLikeC,hum:.current_condition[0].humidity,wind:.current_condition[0].windspeedKmph,days:[.weather[]|{d:.date,hi:.maxtempC,lo:.mintempC,c:.hourly[4].weatherCode,r:([.hourly[].chanceofrain|tonumber]|max),uv:.uvIndex,up:((.astronomy[0].sunrise//\"\")|sub(\" AM\";\"\")),down:(try (.astronomy[0].sunset|sub(\" PM\";\"\")|split(\":\")|((.[0]|tonumber)+12|tostring)+\":\"+.[1]) catch \"\")}],hours:[.weather[0:2][]|.date as $d|.hourly[]|{d:$d,h:(.time|tonumber/100),t:.tempC,c:.weatherCode,r:.chanceofrain}]}'"]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var w = JSON.parse(text)
          store.weatherTemp = Math.round(Number(w.t)) + "°"
          store.weatherIcon = store.weatherGlyph(w.c, store.now.getHours())
          store.weatherName = store.weatherSymbol(w.c, store.now.getHours())
          store.weather = w
        } catch (e) {}
      }
    }
  }
  Timer { interval: store.weatherTemp ? 1800000 : 120000; running: true; repeat: true; triggeredOnStart: true; onTriggered: weatherProc.running = true }

  // ---- network
  readonly property var netDevices: Networking.devices ? Networking.devices.values : []
  readonly property var netActive: {
    var found = null
    for (var i = 0; i < netDevices.length; i++) {
      var d = netDevices[i]
      if (d && d.connected && (!found || d.type === DeviceType.Wired)) found = d
    }
    return found
  }
  readonly property bool wired: !!netActive && netActive.type === DeviceType.Wired
  readonly property string netName: {
    if (!netActive) return t("net.off")
    if (wired) return t("net.wired")
    var list = netActive.networks ? netActive.networks.values : []
    for (var i = 0; i < list.length; i++) if (list[i].connected) return list[i].name
    return "Wi-Fi"
  }
  readonly property string netSymbol: !netActive ? "offline" : wired ? "wired" : "wifi"
  readonly property string netIcon: !netActive ? "󰤮" : wired ? "󰈀" : "󰤨"

  // ---- sound
  readonly property var sink: Pipewire.defaultAudioSink
  readonly property var source: Pipewire.defaultAudioSource
  // A device made of a filter, such as the room of eight channels, is heard through another one: that one has the volume, as with the keys of the keyboard.
  readonly property var spout: !sink || /^(alsa|bluez)_output\./.test(sink.name) ? null : (Pipewire.nodes ? Pipewire.nodes.values : []).filter(function(n) {
    return n && n.isStream && n.type === PwNodeType.AudioOutStream && (n.name === sink.name.replace(/^effect_input\./, "effect_output.") || String(n.name).indexOf(sink.name + ".") === 0)
  })[0] || null
  readonly property var loud: { var l = spout && Pipewire.linkGroups ? Pipewire.linkGroups.values.filter(function(g) { return g && g.source === spout && g.target && g.target.isSink && !g.target.isStream })[0] : null; return l ? l.target : sink }
  PwObjectTracker { objects: [store.sink, store.loud, store.source].concat(store.captures).concat(store.streams).filter(Boolean) }
  readonly property var streams: (Pipewire.nodes ? Pipewire.nodes.values : []).filter(function(n) { return n.isStream && n.type === PwNodeType.AudioOutStream && n.name !== "skerry-sound" })
  // The louder side is the volume. Set by the average, an uneven balance would push that side over the top.
  readonly property var sides: loud && loud.audio ? Array.from(loud.audio.volumes) : []
  readonly property real volume: sides.length ? Math.max.apply(null, sides) : 0
  readonly property bool muted: loud && loud.audio ? loud.audio.muted : false
  readonly property bool micMuted: source && source.audio ? source.audio.muted : true
  readonly property string sinkName: deviceName(sink)
  readonly property string sourceName: deviceName(source)
  readonly property string sinkId: sink ? sink.name : ""
  readonly property string sourceId: source ? source.name : ""
  // Plain rows: a node can go away at any moment, and a view holding one would take the shell with it.
  readonly property var sinks: devicesOf(PwNodeType.AudioSink)
  readonly property var sources: devicesOf(PwNodeType.AudioSource)
  function deviceName(n) {
    return n ? n.nickname || n.description || n.name : ""
  }
  function devicesOf(type) {
    var rows = []
    ;(Pipewire.nodes ? Pipewire.nodes.values : []).forEach(function(n) {
      // A virtual microphone may come without a type; the one in use is always listed.
      if (!n || n.isStream || !n.name || n.name === "quickshell" || n.type !== type && n.name !== (type === PwNodeType.AudioSink ? sinkId : sourceId)) return
      rows.push({ id: n.name, label: deviceName(n) })
    })
    // Two devices with one name are told apart by the long one.
    rows.forEach(function(r) { r.twin = rows.some(function(o) { return o !== r && o.label === r.label }) })
    return rows.sort(function(a, b) { return a.label.localeCompare(b.label) }).map(function(r) { return { id: r.id, label: r.twin ? r.label + "  " + r.id.split(".").pop() : r.label } })
  }
  // Omarchy's command also takes along what is already playing or recording.
  function useDevice(name) {
    var n = (Pipewire.nodes ? Pipewire.nodes.values : []).filter(function(o) { return o && !o.isStream && o.name === name })[0]
    if (!n) return
    if (n.isSink) Pipewire.preferredDefaultAudioSink = n; else Pipewire.preferredDefaultAudioSource = n
    Quickshell.execDetached([n.isSink ? "omarchy-audio-output-set-default" : "omarchy-audio-input-set-default", String(n.id), name])
  }
  readonly property string volumeSymbol: muted || volume < 0.005 ? "muted" : volume < 0.34 ? "volume0" : volume < 0.67 ? "volume1" : "volume2"
  readonly property string volumeIcon: muted || volume < 0.005 ? "󰝟" : volume < 0.34 ? "󰕿" : volume < 0.67 ? "󰖀" : "󰕾"
  function setVolume(v) { if (loud && loud.audio) { if (v > 0) loud.audio.muted = false; var to = Math.max(0, Math.min(1, v)), top = volume; loud.audio.volumes = sides.map(function(x) { return top > 0.0001 ? x / top * to : to }) } }
  // Programs with sound going out right now, one line for each program.
  readonly property var voices: {
    var by = {}, order = []
    var all = Pipewire.nodes ? Pipewire.nodes.values : []
    for (var i = 0; i < all.length; i++) {
      var n = all[i], p = n.properties || {}
      if (!n.isStream || n.type !== PwNodeType.AudioOutStream || !n.audio || n.name === "skerry-sound") continue
      var name = String(p["application.name"] || n.description || n.name || ""), key = name.toLowerCase()
      if (!name || /^(cava|quickshell)$/.test(key)) continue
      if (!by[key]) { by[key] = { key: key, name: name, icon: String(p["application.icon-name"] || p["application.process.binary"] || ""), nodes: [] }; order.push(key) }
      by[key].nodes.push(n)
    }
    return order.slice(0, 5).map(function(k) { return by[k] })
  }
  function toggleMute() { if (loud && loud.audio) loud.audio.muted = !loud.audio.muted }

  // Programs recording from a microphone. Meters and cava listen to the
  // speakers or to levels only, and are not somebody listening in.
  readonly property var captures: (Pipewire.nodes ? Pipewire.nodes.values : []).filter(function(n) {
    return n && n.isStream && n.type === PwNodeType.AudioInStream
  })
  readonly property string listener: {
    if (micMuted) return ""
    for (var i = 0; i < captures.length; i++) {
      var p = captures[i].properties || {}
      if (p["stream.monitor"] === "true" || p["stream.capture.sink"] === "true") continue
      var name = String(p["application.name"] || captures[i].name || "")
      if (/cava|pavucontrol|peak|quickshell|omarchy/i.test(name)) continue
      return name
    }
    return ""
  }

  // ---- music
  readonly property var player: {
    var list = Mpris.players ? Mpris.players.values : [], best = null
    for (var i = 0; i < list.length; i++) {
      var p = list[i]
      if (!p || !p.trackTitle || /playerctld/i.test(p.dbusName || "")) continue
      if (!best || (p.isPlaying && !best.isPlaying) || (p.isPlaying === best.isPlaying && p.dbusName === heard)) best = p
    }
    return best
  }
  readonly property bool playing: !!player && player.isPlaying
  property string heard: ""
  onPlayingChanged: if (playing) heard = player.dbusName || ""
  property var wave: [0, 0, 0, 0, 0, 0]
  Process {
    running: store.playing
    command: ["bash", "-c", "exec cava -p <(printf '[general]\\nbars=6\\nframerate=30\\nsleep_timer=2\\n[output]\\nmethod=raw\\nraw_target=/dev/stdout\\ndata_format=ascii\\nascii_max_range=100\\nbar_delimiter=59\\nchannels=mono\\n')"]
    stdout: SplitParser { onRead: function(line) { var v = line.split(";"); if (v.length >= 6) store.wave = v.slice(0, 6).map(Number) } }
    onRunningChanged: if (!running) store.wave = [0, 0, 0, 0, 0, 0]
  }

  // ---- own state: pins, recent apps, to-dos, events, the running timer
  // The screen edge that holds the information group.
  property string edge: "top"
  // At the top it is a menu bar: bare icons on the wallpaper, no glass around them.
  readonly property bool bare: edge === "top" && Look.prefs.menubar !== false
  readonly property int band: bare ? Look.menuHeight : Look.islandHeight + Look.sideMargin
  function setEdge(where) {
    if (["left", "right", "top", "bottom"].indexOf(where) < 0) return false
    if (edge !== where) { edge = where; save() }
    return true
  }
  property var pins: ["omarchy-browser", "omarchy-terminal", "skerry-files", "omarchy-agent"]
  property var recent: []
  property var todos: []
  property var events: []
  property var timer: null
  property bool loaded: false

  FileView {
    id: own
    path: store.stateDir + "/skerry.json"
    blockLoading: true
    printErrors: false
    atomicWrites: true
  }
  Component.onCompleted: {
    try {
      var d = JSON.parse(own.text() || "{}")
      if (Array.isArray(d.pins)) pins = d.pins
      if (Array.isArray(d.recent)) recent = d.recent
      if (Array.isArray(d.buried)) buried = d.buried
      if (Array.isArray(d.todos)) todos = d.todos
      if (Array.isArray(d.events)) events = d.events.filter(function(e) { return e && e.day >= Parse.dayKey(Parse.addDays(new Date(), -31)) })
      if (d.timer && d.timer.end) timer = d.timer
      if (/^(left|right|top|bottom)$/.test(d.edge || "")) edge = d.edge
    } catch (e) { console.warn("skerry.json is unreadable, starting empty") }
    loaded = true
    // Omarchy's own menus, cards and lock screen in the typeface of the islands; its symbols come from the font next in line.
    Style.fontFamily = Qt.binding(function() { return Look.font })
  }
  function save() {
    if (loaded) own.setText(JSON.stringify({ pins: pins, recent: recent, todos: todos, events: events, timer: timer, edge: edge, buried: buried }, null, 1) + "\n")
  }

  function eventsOn(day) {
    return events.filter(function(e) { return e.day === day }).sort(function(a, b) { return (a.time || "") < (b.time || "") ? -1 : 1 })
  }
  function addEvent(text, day) {
    var e = Parse.event(text, new Date(), day, days)
    if (!e.title) return null
    e.id = Date.now()
    events = events.concat([e]); save()
    return e
  }
  function removeEvent(id) { events = events.filter(function(e) { return e.id !== id }); save() }
  readonly property var nextEvent: {
    var at = Qt.formatTime(now, "HH:mm")
    var list = eventsOn(today).filter(function(e) { return e.time && e.time >= at })
    return list.length ? list[0] : null
  }
  onNowChanged: {
    upFile.reload()
    var up = Math.floor(parseFloat(upFile.text()) / 60) || 0
    upFor = up
    if (nextEvent && nextEvent.time === Qt.formatTime(now, "HH:mm") && nextEvent.told !== true) {
      nextEvent.told = true
      Quickshell.execDetached(["omarchy-notification-send", "-g", "󰃭", nextEvent.title, nextEvent.time])
    }
  }

  // ---- timer and focus
  property real left: 0
  function startTimer(minutes, focus) {
    if (timer && timer.focus) endFocus()
    timer = { end: Date.now() + minutes * 60000, total: minutes * 60, focus: !!focus, quiet: !!focus && !dnd }
    if (timer.quiet) Quickshell.execDetached(["omarchy-toggle-notification-silencing"])
    left = minutes * 60
    save()
  }
  function endFocus() { if (timer && timer.quiet && dnd) Quickshell.execDetached(["omarchy-toggle-notification-silencing"]) }
  function stopTimer() { endFocus(); timer = null; save() }
  Timer {
    interval: 250; repeat: true; running: store.timer !== null; triggeredOnStart: true
    onTriggered: {
      store.left = Math.max(0, (store.timer.end - Date.now()) / 1000)
      if (store.left > 0) return
      var focus = store.timer.focus
      store.stopTimer()
      done.command = ["bash", "-c", "sleep 0.4; omarchy-notification-send -g 󰔟 \"$1\" \"$2\"", "bash", store.t(focus ? "focus.done" : "timer.done"), store.t("timer.doneBody")]
      done.running = true
    }
  }
  Process { id: done }

  // ---- notifications and quiet, from the shell's own files
  property var notes: []
  property bool dnd: false
  property int seen: 0
  FileView {
    path: store.stateDir + "/notifications/history.json"
    watchChanges: true; printErrors: false
    onFileChanged: reload()
    onLoaded: { try { store.notes = JSON.parse(text()).slice(0, 40) } catch (e) { store.notes = [] } }
  }
  FileView {
    path: store.stateDir + "/notifications/quiet.json"
    watchChanges: true; printErrors: false
    onFileChanged: reload()
    onLoaded: { try { store.dnd = JSON.parse(text()).dnd === true } catch (e) { store.dnd = false } }
  }

  // ---- what was copied; read only while a panel shows it
  property bool clipsWanted: false
  property var clipReaders: ({})
  function readClips(who, on) {
    var r = Object.assign({}, clipReaders); if (on) r[who] = true; else delete r[who]
    clipReaders = r; clipsWanted = Object.keys(r).length > 0
  }
  property var clips: []
  FileView {
    path: store.clipsWanted ? store.stateDir + "/clipboard-history.json" : ""
    watchChanges: true; printErrors: false
    onFileChanged: reload()
    onLoaded: { try { store.clips = JSON.parse(text()) } catch (e) { store.clips = [] } }
  }
  // Kept while the panel leaves, so that it does not go out empty.
  onClipsWantedChanged: if (clipsWanted) forgetting.stop(); else forgetting.restart()
  Timer { id: forgetting; interval: 600; onTriggered: if (!store.clipsWanted) store.clips = [] }
  // The last measure of the machine, for the card to open with numbers in it.
  property var lastLoad: null
  // The ones kept for good, in a folder only its owner can read. "from" is where a kept picture was copied from.
  readonly property string stayDir: Quickshell.env("SKERRY_KEPT") || home + "/.local/state/skerry/kept"
  property var stays: []
  FileView {
    id: staysFile
    path: store.stayDir + "/list.json"
    watchChanges: true; printErrors: false
    onFileChanged: reload()
    onLoaded: { try { store.stays = JSON.parse(text()) } catch (e) { store.stays = [] } }
  }
  function stayOf(e) { return stays.findIndex(function(s) { return s.type === e.type && (e.type === "image" ? s.path === e.path || s.from === e.path : s.text === e.text) }) }
  function toggleStay(e) {
    if (stayProc.running) return
    var at = stayOf(e), list = stays.slice(), dir = stayDir
    if (at >= 0) {
      var gone = list.splice(at, 1)[0]
      stayProc.command = gone.type === "image" && gone.path.indexOf(dir + "/") === 0 ? ["rm", "-f", "--", gone.path] : ["true"]
    } else if (e.type === "image") {
      var to = dir + "/" + Date.now() + e.path.replace(/^.*(\.\w+)$/, "$1")
      list.unshift({ type: "image", path: to, from: e.path, mime: e.mime })
      stayProc.command = ["bash", "-c", "mkdir -pm 700 \"$1\" && cp -- \"$2\" \"$3\"", "_", dir, e.path, to]
    } else {
      list.unshift({ type: "text", text: e.text })
      stayProc.command = ["mkdir", "-pm", "700", dir]
    }
    stayProc.next = list; stayProc.running = true
  }
  Process { id: stayProc; property var next: []; onExited: function(code) { if (code === 0) { store.stays = next; staysFile.setText(JSON.stringify(next)) } } }

  // ---- apps and their windows
  // Reading allApps redraws whoever asks when a program is installed, updated or removed: its old entry is gone by then.
  // One tile per program, even when an old id still finds the new entry.
  function entriesOf(ids) {
    var seen = {}
    return !allApps ? [] : ids.map(function(id) { return DesktopEntries.byId(id) }).filter(function(e) { return e && !seen[e.id] && (seen[e.id] = true) })
  }
  // Omarchy opens what runs in a terminal as org.omarchy.btop, org.omarchy.about and so on: it is the program itself when that one
  // has a launcher, or else the terminal it is in.
  function entryFor(appId) {
    if (!appId) return null
    var e = DesktopEntries.byId(appId) || DesktopEntries.heuristicLookup(appId), m = e ? null : /^org\.omarchy\.(.+)$/.exec(appId)
    if (!m) return e || null
    for (var id in stands) if (stands[id] === "omarchy-terminal") var shell = DesktopEntries.byId(id)
    return DesktopEntries.byId(m[1]) || DesktopEntries.byId("omarchy-" + m[1]) || shell || DesktopEntries.byId("omarchy-terminal")
  }
  // The chosen icon set goes first: a themed lookup prefers a packaged PNG of
  // the right size over the set's drawing.
  property var drawn: ({})
  property string drawnRevision: ""
  function icon(name) {
    if (!name) return ""
    if (String(name).charAt(0) === "/") return "file://" + name
    return drawn[name] ? "file://" + home + "/.local/state/omarchy/current/icons/" + name + ".svg?" + drawnRevision : Quickshell.iconPath(name, true)
  }
  FileView {
    path: store.home + "/.local/state/omarchy/current/icons.revision"
    watchChanges: true; printErrors: false
    onFileChanged: reload()
    onLoaded: { store.drawnRevision = text().trim().split(/\s/)[0]; drawnScan.running = true }
  }
  Process {
    id: drawnScan
    command: ["ls", store.home + "/.local/state/omarchy/current/icons"]
    stdout: StdioCollector { onStreamFinished: { var d = {}; text.split("\n").forEach(function(f) { if (/\.svg$/.test(f)) d[f.slice(0, -4)] = true }); store.drawn = d } }
  }
  // The generic browser pin wears the icon of the browser it opens.
  function worn(entry) {
    if (entry.id === "omarchy-browser")
      for (var id in stands) if (stands[id] === entry.id) { var real = entryFor(id); if (real) return real }
    return entry
  }
  // An optional pack whose icons are whole rounded squares, brought by the person; any other goes on a plate.
  readonly property string packHome: home + "/.local/share/skerry/icon-pack/"
  property var pack: ({})
  // Drawn here, on the same square as the pack.
  readonly property var ours: ({
    "skerry-files": "files.svg", "skerry-wallpapers": "wallpapers.svg",
    "skerry-settings": "settings.svg", "skerry-tasks": "monitor.svg", "omarchy-terminal": "terminal.svg",
    // Programs whose own picture is small, loose, or of another time.
    "kitty": "terminal.svg", "foot": "terminal.svg", "footclient": "terminal.svg", "foot-server": "terminal.svg", "btop": "meters.svg", "omacalc": "calculator.svg", "omaview": "pictures.svg", "omasnap": "screenshot.svg", "omawrite": "writer.svg",
    "signed": "sign.svg", "gliff": "remote.svg", "disktree": "treemap.svg", "cups": "printer.svg", "system-config-printer": "printer.svg", "nm-connection-editor": "wifi.svg", "blueman-manager": "bluetooth.svg",
    "org.gnome.papers": "documents.svg", "org.gnome.evince": "documents.svg", "evince": "documents.svg", "fcitx5-configtool": "input.svg",
    "qv4l2": "capture.svg", "qvidcap": "capture.svg", "limine-snapper-restore": "restore.svg", "ciscopackettracer": "network.svg",
    "voxtype-configure": "voice.svg", "voxtype-meetings": "voice.svg", "com.github.pintaproject.pinta": "paint.svg", "pinta": "paint.svg", "org.gnome.diskutility": "disks.svg", "uuctl": "services.svg"
  })
  // A program with no picture of its own asks the theme for one of these names: it gets ours.
  readonly property var common: ({
    "utilities-terminal": "terminal", "accessories-calculator": "calculator", "accessories-text-editor": "editor", "utilities-system-monitor": "monitor", "preferences-system": "settings", "preferences-desktop": "settings", "applications-system": "settings",
    "system-software-install": "store", "system-software-update": "updates", "software-update-available": "updates", "dialog-password": "passwords", "internet-mail": "mail", "emblem-mail": "mail", "mail-unread": "mail", "x-office-calendar": "calendar",
    "office-calendar": "calendar", "x-office-address-book": "contacts", "x-office-document": "documents", "application-pdf": "documents", "multimedia-audio-player": "music", "audio-x-generic": "music", "image-x-generic": "pictures", "multimedia-photo-viewer": "pictures",
    "camera-photo": "camera", "camera-web": "camera", "camera-video": "capture", "audio-input-microphone": "recorder", "printer": "printer", "network-workgroup": "network", "network-wireless": "wifi", "preferences-system-network": "wifi", "bluetooth": "bluetooth",
    "preferences-system-bluetooth": "bluetooth", "battery": "energy", "preferences-system-power": "energy", "weather-few-clouds": "weather", "weather-clear": "weather", "preferences-system-time": "clock", "alarm-symbolic": "clock", "drive-harddisk": "disks",
    "input-keyboard": "input", "accessories-dictionary": "notes", "applications-screenshooter": "screenshot", "gnome-maps": "maps", "preferences-desktop-remote-desktop": "remote"
  })
  function oursOf(entry) { return ours[String(entry.id || "").toLowerCase().replace(/-\d[\d.]*$/, "")] || (common[entry.icon] ? common[entry.icon] + ".svg" : "") }
  readonly property var alias: ({
    "com.microsoft.vscode": "visual-studio-code", "omarchy-discord": "discord",
    "x": "", "pinta": "", "com.github.pintaproject.pinta": ""
  })
  FileView { path: store.packHome + "index.json"; printErrors: false; onLoaded: { try { store.pack = JSON.parse(text()) } catch (e) {} } }
  // How each icon is drawn: [air, dark, light, x, y, w, h], from skerry-core shapes.
  property var airs: ({})
  FileView { path: (Quickshell.env("XDG_CACHE_HOME") || store.home + "/.cache") + "/skerry/shapes.json"; printErrors: false; blockLoading: true; onLoaded: { try { if (!Object.keys(store.airs).length) store.airs = JSON.parse(text()) } catch (e) {} } }
  // An icon with a shape of its own stands by itself, as on a Mac. One that the glass would swallow gets a square.
  function freeOf(entry) {
    if (!entry || Look.wrap === "all" || /^skerry-/.test(entry.id) || Look.prefs.suit !== false && oursOf(entry)) return null
    var a = airs[worn(entry).icon]
    return a && a[0] < 0 && a[Look.pale ? 2 : 1] < 0.45 ? a : null
  }
  // The plate is of the other tone when this one would swallow the icon too.
  function darkPlate(entry) {
    var a = airs[worn(entry).icon]
    return !a || a[1] > 0.45 === a[2] > 0.45 ? !Look.pale : a[2] > 0.45
  }
  function airOf(entry) { var a = airs[worn(entry).icon]; return a === undefined ? -1 : a[0] }
  onAllAppsChanged: { airWait.restart(); namesSoon.restart() }
  onPackChanged: airWait.restart()
  onDrawnRevisionChanged: airWait.restart()
  Connections { target: Look; function onPrefsChanged() { airWait.restart() } }
  Timer { id: airWait; interval: 700; onTriggered: airScan.running = Look.tiles }
  Process {
    id: airScan
    command: ["nice", store.home + "/.local/share/skerry/skerry-core", "shapes"].concat(store.allApps.filter(function(e) { return e.icon }).map(function(e) { return store.worn(e).icon }).filter(function(n, i, all) { return all.indexOf(n) === i }))
    stdout: StdioCollector { onStreamFinished: { try { store.airs = JSON.parse(text) } catch (e) {} } }
  }
  function suitOf(entry) {
    if (Look.prefs.suit === false || !entry) return ""
    if (oursOf(entry)) return Qt.resolvedUrl("icons/" + oursOf(entry))
    if (Look.tiles && freeOf(entry)) return ""
    var e = worn(entry), names = [e.id, e.icon, e.startupClass]
    for (var i = 0; i < names.length; i++) {
      var n = String(names[i] || "").toLowerCase()
      if (!n) continue
      var to = alias[n]
      if (to === "") return ""
      to = pack[to || n]
      if (to) return "file://" + packHome + "png/" + to + ".png"
    }
    return ""
  }
  function iconOf(entry) { return suitOf(entry) || icon(worn(entry).icon) }
  readonly property var allApps: (DesktopEntries.applications ? DesktopEntries.applications.values : []).filter(function(e) { return e && !e.noDisplay && e.name })
  // Programs taken out of the start panel; they stay installed.
  readonly property var apps: allApps.filter(function(e) { return buried.indexOf(e.id) < 0 })
    .slice().sort(function(a, b) { return called(a).localeCompare(called(b)) })

  // Names come in the language of the system. Chosen another one here, they are read again in it.
  readonly property string tongue: Look.prefs.lang && String(Look.prefs.lang).slice(0, 2) !== Qt.locale().name.slice(0, 2) ? String(Look.prefs.lang).replace("-", "_") : ""
  property var names: ({})
  function called(entry) { return entry ? names[entry.id] || entry.name : "" }
  onTongueChanged: namesSoon.restart()
  Timer { id: namesSoon; interval: 400; onTriggered: if (store.tongue) { namesProc.running = false; namesProc.running = true } else store.names = ({}) }
  Process {
    id: namesProc
    command: ["bash", "-c", "IFS=: read -ra d <<< \"${XDG_DATA_HOME:-$HOME/.local/share}:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}\"; for p in \"${d[@]}\"; do find -L \"$p/applications\" -maxdepth 2 -name '*.desktop' -print0 2>/dev/null; done | xargs -0r awk -v full=\"Name[$1]=\" -v near=\"Name[${1%%_*}]=\" 'function put() { if (!(id in seen)) { seen[id] = 1; w = a ? a : b ? b : (near == \"Name[en]=\" ? c : \"\"); if (w) print id \"\\t\" w } } FNR == 1 { if (id) put(); id = FILENAME; sub(/.*\\/applications\\//, \"\", id); gsub(/\\//, \"-\", id); sub(/\\.desktop$/, \"\", id); a = b = c = \"\"; on = 0 } /^\\[/ { on = $0 == \"[Desktop Entry]\" } on && index($0, full) == 1 { a = substr($0, length(full) + 1) } on && index($0, near) == 1 { b = substr($0, length(near) + 1) } on && index($0, \"Name=\") == 1 { c = substr($0, 6) } END { if (id) put() }'", "bash", store.tongue]
    stdout: StdioCollector { onStreamFinished: { var n = {}; text.split("\n").forEach(function(l) { var v = l.split("\t"); if (v[1]) n[v[0]] = v[1] }); store.names = n } }
  }

  // Pinned launchers such as omarchy-terminal stand for whatever program the
  // user picked, so its windows belong to that pin.
  property var stands: ({})
  Process {
    running: true
    command: ["bash", "-c", "timeout 5 xdg-terminal-exec --print-id 2>/dev/null | head -1; timeout 5 omarchy default browser 2>/dev/null | head -1"]
    stdout: StdioCollector {
      onStreamFinished: {
        var l = text.trim().split("\n"), s = {}
        if (l[0]) s[l[0].split(":")[0].replace(/\.desktop$/, "")] = "omarchy-terminal"
        if (l[1]) s[({ edge: "microsoft-edge", chrome: "google-chrome", brave: "brave-browser" })[l[1]] || l[1]] = "omarchy-browser"
        store.stands = s
      }
    }
  }
  function plain(s) { return String(s || "").normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase() }
  function nameOf(id) { return called(entryFor(id)) }
  // A window of Omarchy without a name of its own shows its command: omarchy-launch-about is "About".
  function spoken(title) { var m = /^omarchy-(?:launch-)?([a-z][a-z-]*)$/.exec(title || ""); return m ? m[1].charAt(0).toUpperCase() + m[1].slice(1).replace(/-/g, " ") : title || "" }
  function handleOf(top) {
    var list = Hyprland.toplevels.values
    for (var i = 0; i < list.length; i++) if (list[i].wayland === top) return list[i]
    return null
  }
  // When each window last had the keyboard, to go back to the one that was being used.
  property var lately: ({})
  property int turns: 0
  function latest(tops) { return tops.reduce(function(a, b) { return (store.lately[addressOf(b)] || 0) > (store.lately[addressOf(a)] || 0) ? b : a }) }
  function addressOf(top) { var h = handleOf(top); return h ? "0x" + h.address.replace(/^0x/, "") : "" }
  function minimized(top) {
    var h = handleOf(top)
    return !!(h && h.workspace && h.workspace.name === "special:minimized")
  }
  // Width over height of a window, within what still reads as a picture.
  function shape(top) {
    var h = handleOf(top), s = h && h.lastIpcObject ? h.lastIpcObject.size : null
    return s && s[1] > 0 ? Math.max(0.55, Math.min(2.4, s[0] / s[1])) : 1.6
  }
  // Minimized windows: where each one was and how it looked, for the way back.
  property var kept: ({})
  // A picture weighs megabytes, but the collector only sees a tiny object and lets them pile up.
  function tidy() {
    Object.keys(kept).slice(0, -8).forEach(function(id) { delete kept[id] })
    sweep.restart()
  }
  Timer { id: sweep; interval: 2500; onTriggered: gc() }
  signal tucking(string address, rect box, string monitor)
  // The windows that go behind the maximized one that was clicked.
  signal sinking(string address, var boxes, string monitor)
  // A window dragged to an edge: where it would land, or no monitor when it is nowhere.
  signal zoning(string monitor, rect box)
  signal rising(string address, string monitor, var go)
  property var raised: null
  Timer { id: raisedLate; interval: 1700; onTriggered: { var go = store.raised; store.raised = null; if (go) go() } }
  function stow(address) {
    if (/^0x[0-9a-f]+$/i.test(address)) Hyprland.dispatch("skerry_windows.hide(\"" + address + "\")")
  }
  function sunk(address) { if (/^0x[0-9a-f]+$/i.test(address)) Hyprland.dispatch("skerry_windows.recede(\"" + address + "\")") }
  function show(top, seen) {
    var id = addressOf(top)
    if (seen && id) delete kept[id]
    if (!id || !minimized(top) || !kept[id] || !Hyprland.focusedMonitor) { place(top); return }
    var gone = false
    var go = function() { if (!gone) { gone = true; delete store.kept[id]; store.place(top) } }
    // Whatever becomes of the animation, the window comes.
    try { rising(id, Hyprland.focusedMonitor.name, go) } catch (e) { go() }
    if (raised) raised()
    raised = go; raisedLate.restart()
  }
  // A minimized window comes back to the workspace in front of the user.
  function place(top) {
    var h = handleOf(top)
    if (h && /^(0x)?[0-9a-f]+$/i.test(h.address)) {
      Hyprland.dispatch((minimized(top) ? "skerry_windows.give_back" : "skerry_windows.bring") + "(\"" + addressOf(top) + "\")")
    } else top.activate()
  }
  // Brings a window to a workspace and puts it in front.
  function bring(top, workspace) {
    var h = handleOf(top)
    if (!h) return
    var target = "window = \"address:" + (h.address.indexOf("0x") === 0 ? "" : "0x") + h.address + "\""
    Hyprland.dispatch("hl.dsp.window.move({ workspace = \"" + (workspace.id > 0 ? workspace.id : "name:" + workspace.name) + "\", follow = false, " + target + " })")
    Hyprland.dispatch("hl.dsp.focus({ " + target + " })")
  }
  // The program in front on each monitor, kept while another monitor has the focus.
  property var fronts: ({})
  // With nothing in front, the name of the system.
  readonly property string system: Look.system
  function frontOf(screen) { return fronts[screen] || system }
  // What Omarchy opens in a terminal says in its title what it is.
  function frontName(top) {
    var said = spoken(top.title), own = /^org\.omarchy\./.test(top.appId) && !DesktopEntries.byId(top.appId) && said !== top.title
    return own ? said : nameOf(top.appId) || said
  }
  function lookFront() {
    var m = Hyprland.focusedMonitor
    if (!m) return
    var top = ToplevelManager.activeToplevel, h = top ? handleOf(top) : null, here = top && (!h || !h.monitor || h.monitor.name === m.name)
    var name = here && top.activated ? frontName(top) : ""
    if (fronts[m.name] === name) return
    var f = Object.assign({}, fronts); f[m.name] = name; fronts = f
  }
  Timer { id: frontWait; interval: 60; onTriggered: store.lookFront() }
  // The window that was already in front when the shell came up tells nobody.
  Timer { running: true; interval: 900; onTriggered: store.lookFront() }
  Connections { target: ToplevelManager; function onActiveToplevelChanged() { frontWait.restart() } }
  Connections { target: Hyprland; function onFocusedMonitorChanged() { frontWait.restart() } function onFocusedWorkspaceChanged() { frontWait.restart() } }
  function urgentOf(top) {
    var list = Hyprland.toplevels.values
    for (var i = 0; i < list.length; i++) if (list[i].wayland === top) return list[i].urgent
    return false
  }
  readonly property var dockItems: {
    if (!allApps) return []
    var order = [], by = {}
    function group(id, entry) {
      if (!by[id]) { by[id] = { id: id, entry: entry, windows: [], pinned: false }; order.push(id) }
      return by[id]
    }
    for (var i = 0; i < pins.length; i++) {
      var e = DesktopEntries.byId(pins[i])
      if (e) group(pins[i], e).pinned = true
    }
    var tops = ToplevelManager.toplevels.values
    for (var j = 0; j < tops.length; j++) {
      var found = entryFor(tops[j].appId)
      var id = found ? found.id : (tops[j].appId || "?")
      var pin = stands[tops[j].appId] || found && stands[found.id]
      if (pin && by[pin] && !by[id]) id = pin
      group(id, found).windows.push(tops[j])
    }
    return order.map(function(id) { return by[id] })
  }
  property var buried: []
  function toggleBuried(id) { buried = buried.indexOf(id) >= 0 ? buried.filter(function(b) { return b !== id }) : buried.concat([id]); save() }
  function forget(id) { recent = recent.filter(function(r) { return r !== id }); save() }
  function uninstall(entry) { Quickshell.execDetached(["omarchy-launch-floating-terminal-with-presentation", home + "/.local/bin/skerry remove-app " + entry.id.replace(/[^A-Za-z0-9._-]/g, "")]) }
  function togglePin(id) {
    pins = pins.indexOf(id) >= 0 ? pins.filter(function(p) { return p !== id }) : pins.concat([id])
    save()
  }
  // Another order for some of them; the others keep their places.
  function repin(ids) { var n = 0, out = pins.map(function(p) { return ids.indexOf(p) >= 0 ? ids[n++] : p }); if (String(out) === String(pins)) return; pins = out; save() }
  signal launched(string id)
  // The order of the recent apps changes once the panel they are in has closed.
  Timer {
    id: recall
    property string id: ""
    interval: 420
    onTriggered: { store.recent = [id].concat(store.recent.filter(function(r) { return r !== id })).slice(0, 6); store.save() }
  }
  // A click on the icon of a program with one window: out of the way when it is in plain sight, to the front otherwise.
  function flip(top, screen) { var id = addressOf(top); if (id) Hyprland.dispatch("skerry_windows.icon(\"" + id + "\", \"" + screen + "\")") }
  function minimize(top) { var id = addressOf(top); if (id) Hyprland.dispatch("skerry_windows.minimize(\"" + id + "\")") }
  // Screen -> where the islands are on it, so that an open panel leaves them within reach of the pointer.
  property var lands: ({})
  function land(screen, name, box) {
    var all = Object.assign({}, lands), mine = Object.assign({}, all[screen])
    mine[name] = box; all[screen] = mine; lands = all
  }
  // With files, it opens them.
  function launch(entry, files) {
    if (!entry) return
    launched(entry.id)
    recall.id = entry.id; recall.restart()
    if (entry.runInTerminal) Quickshell.execDetached(["omarchy-launch-tui"].concat((entry.command || []).filter(function(w) { return !/^%[a-zA-Z]$/.test(w) }), files || []))
    else Quickshell.execDetached(["uwsm-app", "--", "gtk-launch", "--", entry.id + ".desktop"].concat(files || []))
  }
  function run(command) { Quickshell.execDetached(["bash", "-lc", command]) }
}
