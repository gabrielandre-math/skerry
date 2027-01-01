pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "."

// The overview of the day: what happened while nobody was here, what is asked of the person, and when it comes up by itself.
QtObject {
  id: daily
  // "first": the first time each day; "back": also after two hours away; "off": only when asked for.
  readonly property string how: Look.prefs.day || "first"
  property bool showing: false
  // What the assistant presented last, so that it does not tell the same twice.
  property string presented: ""

  // ---- what the helper gathered
  property var page: ({ since: 0, callers: [], did: [], fell: [], brief: "off" })
  readonly property string helper: Quickshell.env("HOME") + "/.local/share/skerry/skerry-core"
  readonly property Process reading: Process {
    stdout: StdioCollector { onStreamFinished: { try { daily.page = JSON.parse(text) } catch (e) {} daily.fresh = true } }
  }
  // It was read since it was last asked for.
  property bool fresh: false
  function refresh(ask) { fresh = false; reading.running = false; reading.command = [helper, "day", ask ? "open" : "see"]; reading.running = true }
  // Kept here too, so that nothing waits for the file.
  function note(what) {
    if (what === "seen") kept = Object.assign({}, kept, { seen: Date.now() / 1000 })
    Quickshell.execDetached([helper, "day", what])
  }

  // ---- the brief, while it is being written and once it is there
  readonly property real dawn: new Date(Store.now.getFullYear(), Store.now.getMonth(), Store.now.getDate()).getTime() / 1000
  readonly property var writing: Services.list.find(function(j) { return j.kind === "brief" && Services.going(j) }) || null
  readonly property bool waited: showing && page.brief === "asked" && !writing && !(told && told.kind === "brief" && told.at >= dawn)
  readonly property var told: Services.on ? Services.list.find(function(j) { return (j.kind === "brief" || j.kind === "news") && !Services.going(j) && j.cause && j.at >= daily.dawn }) || null : null
  // What it proposed this morning still stands when something new came later.
  readonly property var brief: Services.on ? Services.list.find(function(j) { return j.kind === "brief" && !Services.going(j) && j.cause && j.at >= daily.dawn }) || null : null

  // ---- when to come up by itself. The day turns at four in the morning, not at midnight.
  property var kept: ({})
  readonly property FileView keptFile: FileView {
    path: Quickshell.env("HOME") + "/.local/state/skerry/day.json"; printErrors: false; blockLoading: true
    onLoaded: { try { daily.kept = JSON.parse(text()) || {} } catch (e) { daily.kept = {} } }
  }
  function dayOf(at) { return new Date((at - 14400) * 1000).toDateString() }
  function due(away) {
    if (how === "off") return false
    var now = Date.now() / 1000
    return !kept.seen || dayOf(kept.seen) !== dayOf(now) || how === "back" && away >= 7200
  }
  function come() { if (!showing) Store.panelRequested("daily", Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : Store.homeScreen) }

  property bool locked: false
  property real left: 0
  onLockedChanged: {
    if (locked) { left = Date.now() / 1000; note("left"); back.stop() }
    else if (!showing && due(Date.now() / 1000 - left)) back.restart()
  }
  // A key or the pointer on the locked screen: it is put up behind the lock, and is there when the password is accepted.
  signal stirred()
  function stir() { if (locked) stirred(); if (locked && !showing && Date.now() / 1000 - left > 5 && due(Date.now() / 1000 - left)) come() }
  readonly property Timer back: Timer { interval: 260; onTriggered: daily.come() }

  // The shell also starts again in the middle of the day; only the first time of a session is an arrival.
  readonly property Process arriving: Process {
    running: true
    command: ["bash", "-c", "f=${XDG_RUNTIME_DIR:-/tmp}/skerry-day; s=${HYPRLAND_INSTANCE_SIGNATURE:-x}; [ \"$(cat \"$f\" 2>/dev/null)\" = \"$s\" ] || { printf %s \"$s\" > \"$f\"; echo new; }"]
    stdout: StdioCollector { onStreamFinished: if (text.trim() === "new" && daily.due(1e9)) daily.settle.start() }
  }
  // Our locked screen has to answer; if it does not, the helper brings back the one of Omarchy.
  readonly property Timer door: Timer { interval: 9000; running: true; onTriggered: Quickshell.execDetached([daily.helper, "day", "door"]) }
  readonly property Timer settle: Timer { interval: 1700; onTriggered: daily.come() }
}
