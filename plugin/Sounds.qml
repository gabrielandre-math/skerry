import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import "."

// What happens on this computer and may have a sound: only loaded while the preference is on. Nothing waits in between:
// folders and services tell when they change, and one short process decides whether it is worth a sound.
Scope {
  id: sounds
  readonly property string home: Quickshell.env("HOME")
  // What is only being read for the first time did not happen now.
  property bool ready: false
  Timer { running: true; interval: 3000; onTriggered: sounds.ready = true }
  function say(event) { if (ready) Store.sound(event) }
  Component.onCompleted: Store.sound("look")

  component Watch: Scope {
    id: w
    property string path
    property string event
    property int calm: 400
    FileView { path: w.path; preload: false; printErrors: false; watchChanges: true; onFileChanged: rest.restart() }
    Timer { id: rest; interval: w.calm; onTriggered: Store.sound(w.event) }
  }
  Watch { path: (Quickshell.env("XDG_DATA_HOME") || sounds.home + "/.local/share") + "/Trash/files"; event: "trash" }
  Watch { path: Quickshell.env("OMARCHY_SCREENSHOT_DIR") || sounds.home + "/Pictures/Screenshots"; event: "shot"; calm: 60 }
  Watch { path: "/run/udev/data"; event: "device"; calm: 500 }
  // The recorder of the screen keeps its number here while it runs.
  Watch { path: Quickshell.env("XDG_RUNTIME_DIR"); event: "recording"; calm: 250 }

  // ---- notifications: the card is on file a quarter of a second later, and says who sent it
  Connections { target: Store; function onNoticed() { if (!Store.dnd) late.restart() } }
  Timer { id: late; interval: 340; onTriggered: Store.sound("notice") }

  // ---- silence, timers and what plugs in
  property bool wasTimer: Store.timer !== null && !Store.timer.focus
  Connections {
    target: Store
    function onDndChanged() { sounds.say(Store.dnd ? "focus-on" : "focus-off") }
    function onTimerChanged() {
      if (sounds.wasTimer && Store.timer === null && Store.left <= 0) sounds.say("timer")
      sounds.wasTimer = Store.timer !== null && !Store.timer.focus
    }
    function onUnpluggedChanged() { if (!Store.unplugged) sounds.say("charger") }
  }
  readonly property var cell: UPower.displayDevice
  readonly property bool low: !!cell && cell.isLaptopBattery && Store.unplugged && cell.percentage > 0 && cell.percentage <= 0.12
  onLowChanged: if (low) say("battery")

  // ---- the volume, a touch for each step of it. Another device has another volume, and that is not a step.
  property real heard: -1
  property string from: ""
  Connections {
    target: Store
    function onVolumeChanged() {
      var at = Store.loud ? Store.loud.name : "", was = sounds.heard
      if (at !== sounds.from) { sounds.from = at; sounds.heard = Store.volume; return }
      if (Math.abs(Store.volume - was) < 0.015 || tick.running) return
      sounds.heard = Store.volume; tick.start()
      if (was >= 0) sounds.say("volume")
    }
  }
  Timer { id: tick; interval: 90 }

  // ---- the look of the desktop, when somebody changes it
  property string theme: Look.theme
  Connections { target: Look; function onThemeChanged() { if (Look.theme === "" || Look.theme === sounds.theme) return; var was = sounds.theme; sounds.theme = Look.theme; if (was && !Look.prefs.auto) sounds.say("theme") } }

  // ---- the assistant: it answered, it finished something, or it waits for a yes
  property var going: ({})
  property int asked: Services.waiting
  Connections {
    target: Services
    function onWaitingChanged() { if (Services.waiting > sounds.asked) sounds.say("assistant-needs"); sounds.asked = Services.waiting }
    function onListChanged() {
      var on = {}, over = null
      Services.list.forEach(function(j) { if (Services.going(j)) on[j.id] = true; else if (sounds.going[j.id] && !over) over = j })
      sounds.going = on
      // Its question is a sound of its own, and what it does by itself is silent unless it fails.
      if (!over || over.auto && over.state !== "failed" || (over.acts || []).some(function(a) { return !a.state })) return
      if (over.state === "failed") sounds.say("error")
      else if (over.state !== "cancelled" && over.state !== "undone") sounds.say(over.voice && Services.talking ? "assistant-answers" : "assistant-done")
    }
  }
}
