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
  function size(n) { var u = ["B", "KB", "MB", "GB", "TB"], i = 0; while (n >= 1000 && i < 4) { n /= 1024; i++ } return Store.locale.toString(Number(n), "f", i > 2 || i > 1 && n < 10 ? 1 : 0) + " " + u[i] }
  readonly property var net: { var l = more ? more.nets.filter(function(n) { return n.live }) : []; return l.sort(function(a, b) { return b.total - a.total })[0] || null }
  readonly property var heavy: {
    if (!more) return []
    var g = {}
    more.list.forEach(function(p) { var k = p.app || p.name; if (!g[k]) g[k] = { name: p.name, app: p.app, cpu: 0, mem: 0 }; g[k].cpu += p.cpu; g[k].mem += p.mem })
    return Object.keys(g).map(function(k) { var e = g[k].app ? Store.entryFor(g[k].app) : null; return { name: e ? e.name : g[k].name, icon: e ? Store.iconOf(e) : "", cpu: g[k].cpu, mem: g[k].mem } }).sort(function(a, b) { return b[root.by] - a[root.by] }).slice(0, 4)
  }

  component Meter: Press {
    id: tile
    property string name: ""
    property string value: ""
    property string note: ""
    property var past: []
    property color ink: Look.accent
    // High enough to say so.
    property bool high: false
    width: (all.width - 8) / 2; height: 96; radius: 18; base: Look.fill
    onClicked: Store.watch("performance")
    Item { anchors.fill: parent; clip: true; Spark { x: 1; y: 44; width: parent.width - 2; height: 44; values: tile.past; ink: tile.high ? Look.crit : tile.ink } }
    Label { x: 14; y: 12; width: parent.width - 34 - aside.implicitWidth; text: tile.name; font.pixelSize: 12; font.weight: Font.DemiBold; color: Look.dim }
    Roll { id: aside; anchors.right: parent.right; anchors.rightMargin: 14; y: 12; text: tile.note; size: 11; weight: Font.Normal; color: Look.dim }
    Roll { x: 14; y: 28; text: tile.value; size: 21; color: tile.high ? Look.crit : Look.text }
  }

  Column {
    id: all
    x: 14; y: 14; width: parent.width - 28; spacing: 8
    Grid {
      columns: 2; spacing: 8
      Meter { name: "CPU"; value: Math.round(Store.cpu) + "%"; high: Store.cpu >= 90 || Store.cpuTemp >= 90; note: Store.cpuTemp > 0 ? Math.round(Store.cpuTemp) + " °C" : ""; past: Store.cpuHistory; ink: "#3f97ff" }
      Meter { name: Store.t("memory"); value: Math.round(100 * Store.memUsed / Store.memTotal) + "%"; high: Store.memUsed / Store.memTotal >= 0.92; note: Store.locale.toString(Store.memUsed / 1048576, "f", 1) + " / " + Math.round(Store.memTotal / 1048576) + " GB"; past: Store.memHistory; ink: "#8f74f2" }
      Meter { visible: !root.more || !!root.more.gpu; name: "GPU"; value: root.more && root.more.gpu ? Math.round(root.more.gpu.use) + "%" : "…"; high: !!root.more && !!root.more.gpu && root.more.gpu.temp >= 88; note: root.more && root.more.gpu ? Math.round(root.more.gpu.temp) + " °C   " + Store.locale.toString(root.more.gpu.used / 1024, "f", 1) + " GB" : ""; past: root.gpuPast; ink: "#2fb8a0" }
      Press {
        width: (all.width - 8) / 2; height: 96; radius: 18; base: Look.fill
        readonly property real used: 1 - Store.diskFree / Store.diskTotal
        onClicked: Store.watch("performance")
        Label { x: 14; y: 12; width: parent.width - 34 - room.implicitWidth; text: Store.t("disk"); font.pixelSize: 12; font.weight: Font.DemiBold; color: Look.dim }
        Label { id: room; anchors.right: parent.right; anchors.rightMargin: 14; y: 12; text: Math.round(Store.diskFree / 1e9) + " GB " + Store.t("disk.free"); font.pixelSize: 11; color: Look.dim; font.features: ({ tnum: 1 }) }
        Rectangle { x: 14; y: 35; width: parent.width - 28; height: 5; radius: 2.5; color: Look.fillHover; Rectangle { height: 5; radius: 2.5; width: parent.width * Math.max(0, Math.min(1, fill.value)); color: fill.target > 0.92 ? Look.crit : fill.target > 0.85 ? Look.warn : "#38c872"; Spring { id: fill; target: 1 - Store.diskFree / Store.diskTotal; kind: Pace.fill } } }
        component Way: Item { id: way; property string name: ""; property string rate: ""; x: 14; width: parent.width - 28; height: 18; Label { height: 18; text: way.name; font.pixelSize: 11; color: Look.dim } Roll { anchors.right: parent.right; y: 1; text: way.rate; size: 12; weight: Font.Normal } }
        Way { y: 50; name: Store.t("net.in"); rate: root.net ? root.size(root.net.down) + "/s" : "…" }
        Way { y: 69; name: Store.t("net.out"); rate: root.net ? root.size(root.net.up) + "/s" : "…" }
      }
    }
    Rectangle {
      width: parent.width; height: 46 + 4 * 32 + 8; radius: 18; color: Look.fill
      Shift { x: 14; y: 8; height: 30; width: parent.width - 30 - pick.width; text: Sense.load || Store.t("heavy"); font.pixelSize: 12; font.weight: Font.DemiBold; color: Sense.load ? Sense.hot : Look.dim }
      Segments { id: pick; anchors.right: parent.right; anchors.rightMargin: 10; y: 10; cell: 24; size: 11; pad: 18; radius: 12; color: Look.fill; options: [["cpu", "CPU"], ["mem", Store.t("memory")]]; value: root.by; onChosen: function(to) { root.by = to } }
      Column {
        x: 6; y: 44; width: parent.width - 12
        Repeater {
          model: 4
          Press {
            id: row
            required property int index
            readonly property var p: root.heavy[index] || null
            // Against the first of the list.
            readonly property real share: p && root.heavy[0] && root.heavy[0][root.by] > 0 ? p[root.by] / root.heavy[0][root.by] : 0
            width: parent.width; height: 32; radius: 10; opacity: p ? 1 : 0; activeFocusOnTab: false
            onClicked: Store.watch("processes")
            Behavior on opacity { NumberAnimation { duration: Pace.fade } }
            Crisp { id: face; x: 8; anchors.verticalCenter: parent.verticalCenter; width: 20; height: 20; visible: status === Image.Ready; source: row.p ? row.p.icon : "" }
            Glyph { visible: !face.visible; x: 8; width: 20; height: parent.height; text: "󰒓"; font.pixelSize: 15; color: Look.faint }
            Label { x: 37; width: 118; height: parent.height; text: row.p ? row.p.name : "" }
            Rectangle {
              x: 164; width: parent.width - x - 82; height: 5; radius: 2.5; anchors.verticalCenter: parent.verticalCenter; color: Look.fillHover
              Rectangle { height: 5; radius: 2.5; width: row.share > 0 ? Math.max(5, parent.width * Math.min(1, long.value)) : 0; color: root.by === "cpu" ? "#3f97ff" : "#8f74f2"; Behavior on color { ColorAnimation { duration: Pace.fade } } Spring { id: long; target: row.share; kind: Pace.fill } }
            }
            Label { anchors.right: parent.right; anchors.rightMargin: 10; width: 66; height: parent.height; horizontalAlignment: Text.AlignRight; font.pixelSize: 12; font.weight: Font.DemiBold; font.features: ({ tnum: 1 }); text: !row.p ? "" : root.by === "mem" ? root.size(row.p.mem) : Store.locale.toString(Number(row.p.cpu), "f", row.p.cpu < 10 ? 1 : 0) + "%" }
          }
        }
      }
    }
  }
}
