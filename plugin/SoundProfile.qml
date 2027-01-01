import QtQuick
import Quickshell
import Quickshell.Io
import "."

// How the output in use was set to sound, and the same sound without it, for who has set it. Nobody else sees a line.
Item {
  id: root
  property var ends: []
  // The 7.1 plays on another device: that one is what was set.
  property string through: ""
  readonly property var end: ends.find(function(d) { return Store.sinkId === "skerry.seven" ? d.key === through : !!Store.sink && d.id === Store.sink.id }) || null
  readonly property bool shown: !!end && !!end.profile && end.trial <= 0
  property var last: null
  // `shown` may not have been worked out again yet when this runs.
  onEndChanged: if (end && end.profile) last = end
  implicitHeight: Math.max(0, room.value); clip: true; visible: shown || implicitHeight > 0.5

  function read() { if (reading.running) again = true; else if (card) reading.running = true }
  property bool again: false
  // It is read when the panel opens, not while it is closed.
  property bool card: false
  onCardChanged: read()
  Connections { target: Store; function onSinkIdChanged() { root.read() } }
  readonly property string tool: Quickshell.env("HOME") + "/.local/share/skerry/skerry-core"
  Process {
    id: reading; command: [root.tool, "audio", "status"]
    stdout: StdioCollector {
      onStreamFinished: {
        try { var v = JSON.parse(text); if (v.ok) { root.through = v.surround && v.surround.to || ""; root.ends = v.devices } } catch (e) {}
      }
    }
    onExited: if (root.again) { root.again = false; Qt.callLater(root.read) }
  }
  Process { id: turning; onExited: root.read() }

  Spring { id: room; target: root.shown ? 40 : 0; kind: Pace.unfold; rest: 0.05 }
  Shift { x: 6; y: 8; width: parent.width - both.width - 18; height: 32; text: !root.last ? "" : root.last.profile.scene ? Store.t("sound.scene." + root.last.profile.scene) : Store.t("sound.mine"); font.pixelSize: 12; color: Look.dim }
  Segments {
    id: both
    anchors.right: parent.right; y: 10; size: 11; pad: 20; cell: 22
    options: [["original", Store.t("sound.before")], ["profile", Store.t("sound.after")]]
    value: root.last && root.last.using === "original" ? "original" : "profile"
    onChosen: function(to) { if (turning.running || !root.end) return; turning.command = [root.tool, "audio", "swap", root.end.key, to === "original" ? "original" : "profile"]; turning.running = true }
  }
}
