pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "."

// How many things are in the trash. The folder tells when it changes, and one short process counts them.
Singleton {
  id: pail
  readonly property string tool: Quickshell.env("HOME") + "/.local/share/skerry/skerry-core"
  readonly property string folder: (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/Trash/files"
  property int items: 0
  readonly property bool full: items > 0
  // What holds them, from the last time somebody asked: { items, size, done }.
  property var held: null
  property bool again: false
  // Also asked for by whoever looks at it: the trash of another disk has no one to tell.
  function count() { if (counting.running) again = true; else counting.running = true }
  function weigh() { held = null; weighing.running = false; weighing.running = true }
  Process {
    id: counting
    running: true
    command: [pail.tool, "folders", "trash", "count"]
    stdout: StdioCollector {
      onStreamFinished: {
        var n = parseInt(text), was = pail.items
        if (!(n >= 0)) return
        pail.items = n
        // The first thing ever thrown away is what makes the folder.
        if (!was && n) { near.path = ""; near.path = pail.folder }
      }
    }
    onExited: if (pail.again) { pail.again = false; Qt.callLater(pail.count) }
  }
  Process { id: weighing; command: [pail.tool, "folders", "trash"]; stdout: SplitParser { onRead: function(line) { try { pail.held = JSON.parse(line) } catch (e) {} } } }
  FileView { id: near; path: pail.folder; preload: false; printErrors: false; watchChanges: true; onFileChanged: rest.restart() }
  Timer { id: rest; interval: 250; onTriggered: pail.count() }
}
