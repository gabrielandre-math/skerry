import QtQuick
import Quickshell
import Quickshell.Io
import "."

// Processor, memory, graphics, disk and network at a glance, with what weighs most.
Item {
  id: root
  property var more: Store.lastLoad ? Store.lastLoad.more : null
  property var gpuPast: Store.lastLoad ? Store.lastLoad.gpu : []
  property string by: "cpu"
  implicitWidth: 372
  implicitHeight: all.height + 32
  Process {
    running: true
    command: [Quickshell.env("HOME") + "/.local/share/skerry/skerry-core", "load"]
    stdout: SplitParser { onRead: function(line) { try { root.more = JSON.parse(line) } catch (e) { return } if (root.more.gpu) root.gpuPast = root.gpuPast.concat([root.more.gpu.use]).slice(-26); Store.lastLoad = { more: root.more, gpu: root.gpuPast } } }
  }
  function size(n) { var u = ["B", "KB", "MB", "GB", "TB"], i = 0; while (n >= 1000 && i < 4) { n /= 1024; i++ } return (i > 2 || i > 1 && n < 10 ? n.toFixed(1) : Math.round(n)) + " " + u[i] }
  readonly property var net: { var l = more ? more.nets.filter(function(n) { return n.live }) : []; return l.sort(function(a, b) { return b.total - a.total })[0] || null }
  readonly property var heavy: {
    if (!more) return []
    var g = {}
    more.list.forEach(function(p) { var k = p.app || p.name; if (!g[k]) g[k] = { name: p.name, app: p.app, cpu: 0, mem: 0 }; g[k].cpu += p.cpu; g[k].mem += p.mem })
    return Object.keys(g).map(function(k) { var e = g[k].app ? Store.entryFor(g[k].app) : null; return { name: e ? e.name : g[k].name, icon: e ? Store.iconOf(e) : "", cpu: g[k].cpu, mem: g[k].mem } }).sort(function(a, b) { return b[root.by] - a[root.by] }).slice(0, 4)
  }

  component Tile: Rectangle {
    id: tile
    property string name: ""
    property string value: ""
    property string note: ""
    property var past: []
    property color ink: Look.accent
    width: (all.width - 8) / 2; height: 92; radius: 16; color: Look.fill; clip: true
    Spark { x: 0; y: 40; width: parent.width; height: 52; values: tile.past; ink: tile.ink }
    Label { x: 13; y: 11; width: parent.width - 34 - aside.implicitWidth; text: tile.name; font.pixelSize: 12; color: Look.dim }
    Label { id: aside; anchors.right: parent.right; anchors.rightMargin: 13; y: 11; text: tile.note; font.pixelSize: 11; color: Look.dim }
    Roll { x: 13; y: 27; text: tile.value; size: 20 }
  }

  Column {
    id: all
    x: 16; y: 16; width: parent.width - 32; spacing: 8
    Grid {
      columns: 2; spacing: 8
      Tile { name: "CPU"; value: Math.round(Store.cpu) + "%"; note: Store.cpuTemp > 0 ? Math.round(Store.cpuTemp) + " °C" : ""; past: Store.cpuHistory; ink: "#3f97ff" }
      Tile { name: Store.t("memory"); value: Math.round(100 * Store.memUsed / Store.memTotal) + "%"; note: (Store.memUsed / 1048576).toFixed(1) + " / " + Math.round(Store.memTotal / 1048576) + " GB"; past: Store.memHistory; ink: "#8f74f2" }
      Tile { visible: !root.more || !!root.more.gpu; name: "GPU"; value: root.more && root.more.gpu ? Math.round(root.more.gpu.use) + "%" : "…"; note: root.more && root.more.gpu ? Math.round(root.more.gpu.temp) + " °C   " + (root.more.gpu.used / 1024).toFixed(1) + " GB" : ""; past: root.gpuPast; ink: "#c95bea" }
      Rectangle {
        width: (all.width - 8) / 2; height: 92; radius: 16; color: Look.fill
        Label { x: 13; y: 11; width: parent.width - 34 - room.implicitWidth; text: Store.t("disk"); font.pixelSize: 12; color: Look.dim }
        Label { id: room; anchors.right: parent.right; anchors.rightMargin: 13; y: 11; text: Math.round(Store.diskFree / 1e9) + " GB " + Store.t("disk.free"); font.pixelSize: 11; color: Look.dim }
        Rectangle { x: 13; y: 34; width: parent.width - 26; height: 6; radius: 3; color: Look.line; Rectangle { height: 6; radius: 3; width: parent.width * (1 - Store.diskFree / Store.diskTotal); color: Store.diskFree / Store.diskTotal < 0.08 ? Look.crit : "#38c872" } }
        Label { anchors.right: parent.right; anchors.rightMargin: 13; y: 49; text: Store.t("net"); font.pixelSize: 11; color: Look.dim }
        Label { x: 13; y: 49; text: "↓ " + (root.net ? root.size(root.net.down) + "/s" : "…"); font.pixelSize: 12; font.features: ({ tnum: 1 }) }
        Label { x: 13; y: 67; text: "↑ " + (root.net ? root.size(root.net.up) + "/s" : "…"); font.pixelSize: 12; font.features: ({ tnum: 1 }) }
      }
    }
    Item {
      width: parent.width; height: 26
      Label { x: 4; height: parent.height; text: Store.t("heavy"); font.pixelSize: 12; color: Look.dim }
      Segments { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; cell: 22; size: 11; pad: 18; radius: 10; color: "transparent"; options: [["cpu", "CPU"], ["mem", Store.t("memory")]]; value: root.by; onChosen: function(to) { root.by = to } }
    }
    Column {
      width: parent.width; height: 4 * 28
      Repeater {
        model: 4
        Item {
          id: row
          required property int index
          readonly property var p: root.heavy[index] || null
          width: parent.width; height: 28; opacity: p ? 1 : 0
          Behavior on opacity { NumberAnimation { duration: 160 } }
          Image { id: face; x: 4; anchors.verticalCenter: parent.verticalCenter; width: 18; height: 18; visible: status === Image.Ready; source: row.p ? row.p.icon : ""; sourceSize.width: 36; sourceSize.height: 36; mipmap: true }
          Glyph { visible: !face.visible; x: 4; width: 18; height: parent.height; text: "󰒓"; font.pixelSize: 14; color: Look.faint }
          Label { x: 31; width: parent.width - 170; height: parent.height; text: row.p ? row.p.name : "" }
          Label { anchors.right: parent.right; anchors.rightMargin: 78; width: 60; height: parent.height; horizontalAlignment: Text.AlignRight; font.pixelSize: 12; font.features: ({ tnum: 1 }); color: root.by === "cpu" ? Look.text : Look.dim; text: row.p ? (row.p.cpu < 10 ? row.p.cpu.toFixed(1) : Math.round(row.p.cpu)) + "%" : "" }
          Label { anchors.right: parent.right; anchors.rightMargin: 4; width: 70; height: parent.height; horizontalAlignment: Text.AlignRight; font.pixelSize: 12; font.features: ({ tnum: 1 }); color: root.by === "mem" ? Look.text : Look.dim; text: row.p ? root.size(row.p.mem) : "" }
        }
      }
    }
  }
}
