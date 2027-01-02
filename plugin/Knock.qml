pragma Singleton
import QtQuick
import Quickshell
import "."

// A short sound for what one's own hand did: something fell into place, a switch turned, a no, a thing done.
// Nothing runs while the sounds are off, and the helper decides the rest: see sound.rs.
QtObject {
  readonly property string tool: Quickshell.env("HOME") + "/.local/share/skerry/skerry-core"
  readonly property string folder: Qt.resolvedUrl("sounds").toString().replace("file://", "")
  function play(name) { if (Look.prefs.sounds === true) Quickshell.execDetached([tool, "sound", name, folder]) }
  // Pushed against an end, a volume or a brightness says so once. A key held down keeps pushing, and is not heard again until it rests.
  function end() { if (!pushing.running) play("limit"); pushing.restart() }
  property Timer pushing: Timer { interval: 420 }
}
