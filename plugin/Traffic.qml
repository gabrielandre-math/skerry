import QtQuick
import Quickshell.Io
import "."

// What comes and what goes through the network in use, in bytes a second, while somebody looks.
Item {
  id: flow
  visible: false
  property bool seen: true
  property bool off: false
  property real down: 0
  property real up: 0
  property var last: null
  property var line: []
  readonly property real most: Math.max(131072, Math.max.apply(null, line.concat([0])) * 1.15)
  function written(v) { var u = ["KB/s", "MB/s", "GB/s"], n = v / 1000, i = 0; while (n >= 1000 && i < 2) { n /= 1000; i++ } return Store.locale.toString(n, "f", n < 10 && i ? 1 : 0) + " " + u[i] }
  FileView { id: routes; path: "/proc/net/route"; blockLoading: true; printErrors: false }
  FileView { id: counts; path: "/proc/net/dev"; blockLoading: true; printErrors: false }
  function read() {
    routes.reload(); counts.reload()
    var way = String(routes.text()).split("\n").map(function(l) { return l.split("\t") }).filter(function(f) { return f[1] === "00000000" })[0]
    off = !way
    if (!way) { down = 0; up = 0; last = null; line = line.concat([0]).slice(-26); return }
    var row = String(counts.text()).split("\n").filter(function(l) { return l.trim().indexOf(way[0] + ":") === 0 })[0]
    if (!row) return
    var f = row.split(":")[1].trim().split(/\s+/).map(Number), now = Date.now()
    if (last && last.name === way[0] && f[0] >= last.down) { var s = (now - last.at) / 1000; down = (f[0] - last.down) / s; up = (f[8] - last.up) / s; line = line.concat([down]).slice(-26) }
    last = { name: way[0], down: f[0], up: f[8], at: now }
  }
  Timer { interval: 2000; repeat: true; running: flow.seen; triggeredOnStart: true; onTriggered: flow.read() }
}
