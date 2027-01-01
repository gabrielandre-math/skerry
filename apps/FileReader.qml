import QtQuick
import Quickshell
import Quickshell.Io

// What the window knows of the folder it shows. One program reads, sorts and watches; here the rows only become entries.
Scope {
  id: reader
  required property string tool
  property string path: ""
  property bool hidden: false
  property string sort: "name"
  property bool reversed: false
  property string group: ""
  property var entries: []
  property var parts: []
  // "" while all is well, or why there is nothing to show.
  property string code: ""
  // Nothing has come yet for the folder that was asked.
  property bool waiting: true
  property int trash: -1
  property var disks: []
  // A new list is there, of a folder just opened or of the same one.
  signal told(bool fresh)

  function entry(r, base) {
    var f = r[1], real = r.length > 4
    return { path: real ? r[4] : base + r[0], name: r[0], dir: (f & 1) > 0, link: (f & 2) > 0, broken: (f & 4) > 0, runs: (f & 8) > 0, shut: (f & 16) > 0, locked: (f & 16) > 0, empty: (f & 32) > 0, size: r[2], time: r[3], from: real ? r[5] || "" : "", gone: real ? r[6] || 0 : 0 }
  }
  property string asked: ""
  function ask(again) {
    if (!path || !helper.ready) return
    var q = JSON.stringify({ path: path, hidden: hidden, sort: sort, reversed: reversed, group: group, again: again === true })
    if (q === asked && !again) return
    asked = q; helper.write(q + "\n")
  }
  function lookAgain() { if (helper.ready) helper.write('{"trash":true}\n{"look":true}\n') }
  function lookDisks() { if (helper.ready) helper.write('{"disks":true}\n') }
  onPathChanged: { waiting = true; code = ""; Qt.callLater(ask) }
  onHiddenChanged: Qt.callLater(ask)
  onSortChanged: Qt.callLater(ask)
  onReversedChanged: Qt.callLater(ask)
  onGroupChanged: Qt.callLater(ask)
  Process {
    id: helper
    command: [reader.tool, "folders"]
    property bool ready: false
    running: true; stdinEnabled: true
    onStarted: { ready = true; reader.asked = ""; reader.ask(); reader.lookDisks() }
    // It comes back by itself if it ever falls.
    onExited: { ready = false; again.restart() }
    stdout: SplitParser {
      onRead: function(line) {
        var d
        try { d = JSON.parse(line) } catch (e) { return }
        if (d.trash !== undefined) { reader.trash = d.trash; return }
        if (d.disks) { reader.disks = d.disks; return }
        if (d.path !== reader.path) return
        var fresh = reader.waiting
        if (d.code) { reader.parts = []; reader.entries = []; reader.code = d.code }
        else if (d.patch) { var l = reader.entries.slice(); d.patch.forEach(function(p) { l[p[0]] = reader.entry(p[1], reader.base) }); reader.entries = l }
        else {
          reader.code = ""
          reader.base = reader.path === "/" ? "/" : reader.path + "/"
          var b = reader.base, rows = d.rows, n = rows.length, out = new Array(n)
          for (var i = 0; i < n; i++) out[i] = reader.entry(rows[i], b)
          reader.parts = d.parts || []; reader.entries = out
        }
        reader.waiting = false; reader.told(fresh)
      }
    }
  }
  property string base: "/"
  Timer { id: again; interval: 600; onTriggered: helper.running = true }
}
