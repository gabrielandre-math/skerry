import QtQuick
import Quickshell.Io
import "."

// What comes and what goes through the network in use.
Item {
  id: gadget
  implicitHeight: 158
  property bool seen: true
  property bool preview: false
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
    if (!way) { down = 0; up = 0; last = null; return }
    var row = String(counts.text()).split("\n").filter(function(l) { return l.trim().indexOf(way[0] + ":") === 0 })[0]
    if (!row) return
    var f = row.split(":")[1].trim().split(/\s+/).map(Number), now = Date.now()
    if (last && last.name === way[0] && f[0] >= last.down) { var s = (now - last.at) / 1000; down = (f[0] - last.down) / s; up = (f[8] - last.up) / s; line = line.concat([down]).slice(-26) }
    last = { name: way[0], down: f[0], up: f[8], at: now }
  }
  Timer { interval: 2000; repeat: true; running: gadget.seen; triggeredOnStart: true; onTriggered: gadget.read() }
  Label { x: 18; y: 15; width: parent.width - 36; text: Store.t("g.net"); font.pixelSize: 13; font.weight: Font.DemiBold }
  component Way: Row { property string mark: ""; property real rate: 0; property color ink: Look.text; spacing: 8; Glyph { width: 14; height: 18; text: parent.mark; font.pixelSize: 14; color: parent.ink } Label { height: 18; text: gadget.written(parent.rate); font.pixelSize: 15; font.weight: Font.Medium; font.features: ({ tnum: 1 }) } }
  Way { x: 18; y: 42; mark: "\u{f0045}"; rate: gadget.down; ink: Look.accent }
  Way { x: 18; y: 65; mark: "\u{f005d}"; rate: gadget.up; ink: Look.dim }
  Spark { x: 18; y: 98; width: parent.width - 36; height: 42; values: gadget.line; ceiling: gadget.most; ink: Look.accent }
}
