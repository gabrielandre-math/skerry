import QtQuick
import Quickshell
import Quickshell.Io
import "."

// Short sounds for what happened: only loaded while the preference is on. Nothing waits in between:
// the folders tell when they change, and one short process decides whether it is worth a sound.
Scope {
  id: sounds
  readonly property string home: Quickshell.env("HOME")
  readonly property string tool: Qt.resolvedUrl("sounds").toString().replace("file://", "")
  function say(event) { Quickshell.execDetached([home + "/.local/share/skerry/skerry-core", "sound", event, tool]) }
  Component.onCompleted: say("look")

  component Watch: Scope {
    id: w
    property string path
    property string event
    property int calm: 400
    FileView { path: w.path; preload: false; printErrors: false; watchChanges: true; onFileChanged: rest.restart() }
    Timer { id: rest; interval: w.calm; onTriggered: sounds.say(w.event) }
  }
  Watch { path: (Quickshell.env("XDG_DATA_HOME") || sounds.home + "/.local/share") + "/Trash/files"; event: "trash" }
  Watch { path: Quickshell.env("OMARCHY_SCREENSHOT_DIR") || sounds.home + "/Pictures/Screenshots"; event: "shot"; calm: 60 }
  Watch { path: "/run/udev/data"; event: "device"; calm: 500 }
  Connections { target: Store; function onNoticed() { if (!Store.dnd) late.restart() } }
  Timer { id: late; interval: 180; onTriggered: sounds.say("notice") }
}
