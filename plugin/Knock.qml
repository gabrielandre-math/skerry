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
}
