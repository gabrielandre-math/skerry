import QtQuick
import QtQuick.Controls.Basic as C
import "Kit"

// The whole machine on one screen. Every card opens its own detail.
Flickable {
  id: see
  required property var app
  property Component graph
  signal wanted(string gauge)
  signal picked(string row)
  readonly property var d: app.now
  readonly property real gap: 10
  readonly property real third: (width - 28 - gap * 2) / 3
  readonly property real strip: 66
  readonly property real full: Math.max(600, height - 28)
  readonly property real rowA: Math.round((full - strip - gap * 3) * 0.34)
  readonly property real rowB: Math.round((full - strip - gap * 3) * 0.28)
  readonly property real rowC: full - strip - gap * 3 - rowA - rowB
  contentHeight: full + 28
  clip: true; boundsBehavior: Flickable.StopAtBounds
  C.ScrollBar.vertical: C.ScrollBar { policy: C.ScrollBar.AsNeeded }

  function heat(v) { return v >= 90 ? Look.crit : v >= 75 ? Look.warn : Look.dim }
  readonly property var net: { var l = d ? d.nets.filter(function(n) { return n.live }) : []; return l.sort(function(a, b) { return b.total - a.total })[0] || null }
  property string by: "cpu"
  readonly property var heavy: {
    app.order
    var r = app.rows
    return Object.keys(r).filter(function(k) { return r[k] && !r[k].title && r[k].depth === 0 }).map(function(k) { return r[k] }).sort(function(a, b) { return b[see.by] - a[see.by] || b.mem - a.mem }).slice(0, 8)
  }

  component Card: Item {
    id: card
    property string name: ""
    property string about: ""
    property string gauge: ""
    property color ink: Look.accent
    property int turn: 0
    default property alias inside: room.data
    // Cards arrive one after the other when the page opens.
    readonly property real here: Math.max(0, Math.min(1, arrive.value * 1.9 - turn * 0.18))
    opacity: here
    transform: Translate { y: (1 - card.here) * 22 }
    Press {
      anchors.fill: parent; radius: 18; base: Look.fill; hover: card.gauge ? Qt.alpha(Look.text, 0.105) : Look.fill; activeFocusOnTab: false
      cursorShape: card.gauge ? Qt.PointingHandCursor : Qt.ArrowCursor
      onClicked: if (card.gauge) see.wanted(card.gauge)
    }
    Rectangle { x: 16; y: 18; width: 4; height: 12; radius: 2; color: card.ink }
    Label { id: cardName; x: 27; y: 14; height: 20; font.weight: Font.DemiBold; text: card.name }
    Label { x: cardName.x + cardName.implicitWidth + 12; y: 14; height: 20; width: parent.width - x - 16; horizontalAlignment: Text.AlignRight; font.pixelSize: 12; color: Look.dim; text: card.about }
    Item { id: room; anchors.fill: parent }
  }
  component Track: Rectangle {
    id: track
    property real share: 0
    property real second: 0
    property color ink: Look.accent
    height: 6; radius: 3; color: Look.line
    Rectangle { height: 6; radius: 3; color: Qt.alpha(track.ink, 0.35); width: parent.width * Math.min(1, first.value + track.second); visible: track.second > 0 }
    Rectangle { height: 6; radius: 3; color: track.ink; width: Math.max(track.share > 0 ? 6 : 0, parent.width * first.value) }
    Spring { id: first; target: Math.max(0, Math.min(1, track.share)); frequency: 10; damping: 0.92 }
  }
  component Fact: Row { id: fact; property string name: ""; property string value: ""; property color tone: Look.text; spacing: 6; Label { text: fact.name; font.pixelSize: 12; color: Look.dim } Label { text: fact.value; font.pixelSize: 12; color: fact.tone; font.features: ({ tnum: 1 }) } }
  component Plot: Loader { id: plot; property var ids: []; property color ink: Look.accent; property real ceiling: 100; sourceComponent: see.graph; onLoaded: { item.ids = Qt.binding(function() { return plot.ids }); item.ink = Qt.binding(function() { return plot.ink }); item.ceiling = Qt.binding(function() { return plot.ceiling }); item.bare = true } }

  property bool on: true
  Spring { id: arrive; target: see.on && see.d ? 1 : 0; frequency: 9; damping: 0.95 }

  Item {
    x: 14; y: 14; width: see.width - 28; height: see.full
    visible: !!see.d

    // ---- processor
    Card {
      id: chip
      width: parent.width; height: see.rowA; turn: 0; name: see.app.t("cpu"); gauge: "cpu"; ink: "#3f97ff"
      about: see.d ? see.d.cpu.name : ""
      readonly property real half: Math.max(318, Math.round((width - 48) * 0.46))
      Roll { x: 16; y: 42; size: 34; text: see.d ? see.app.num(see.d.cpu.use) + "%" : "" }
      Column {
        x: 122; y: 47; spacing: 4
        Row { spacing: 16; Fact { name: see.app.t("speed"); value: see.d ? see.app.num(see.d.cpu.freq, 2) + " GHz" : "" } Fact { name: see.app.t("temp"); value: see.d ? see.d.cpu.temp + " °C" : ""; tone: see.d && see.d.cpu.temp >= 75 ? see.heat(see.d.cpu.temp) : Look.text } }
        Row { spacing: 16; Fact { name: see.app.t("load"); value: see.d ? see.d.cpu.load.map(function(v) { return see.app.num(v, 2) }).join("  ") : "" } }
      }
      Plot { x: 1; y: 92; width: chip.half + 14; height: parent.height - y - 1; ids: ["cpu"]; ink: "#3f97ff" }
      Grid {
        id: cores
        readonly property int count: see.d ? see.d.cpu.cores.length : 0
        x: chip.half + 32; y: 46; width: parent.width - x - 16; height: parent.height - y - 14
        columns: Math.max(1, Math.ceil(count / 4)); columnSpacing: 6; rowSpacing: 6
        Repeater {
          model: cores.count
          Rectangle {
            id: core
            required property int index
            readonly property real use: see.d.cpu.cores[index] || 0
            readonly property real warmth: see.d.cpu.temps[index] || 0
            width: (cores.width - 6 * (cores.columns - 1)) / cores.columns; height: (cores.height - 18) / 4; radius: 8; color: Look.fill; clip: true
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; radius: 8; height: parent.height * level.value; color: Qt.alpha("#3f97ff", 0.55) }
            Spring { id: level; target: core.use / 100; frequency: 12; damping: 0.85 }
            Label { x: 9; height: parent.height; width: parent.width - 11; elide: Text.ElideNone; font.pixelSize: core.width < 48 ? 11 : 12; font.weight: Font.DemiBold; font.features: ({ tnum: 1 }); text: see.app.num(core.use) + "%" }
            Label { visible: core.warmth > 0 && core.width > 66; anchors.right: parent.right; anchors.rightMargin: 9; height: parent.height; font.pixelSize: 11; color: see.heat(core.warmth); text: core.warmth + "°" }
          }
        }
      }
    }

    // ---- cooling: every temperature and fan
    Card {
      id: frost
      y: see.rowA + see.gap; width: parent.width; height: see.strip; turn: 1; name: see.app.t("cooling"); gauge: "cooling"; ink: "#38c6d9"
      readonly property var c: see.app.cooling
      readonly property real room: width - 32
      Row {
        x: 16; y: 37; spacing: 18
        Fact { name: see.app.t("cpu"); value: see.d ? see.d.cpu.temp + "°" : ""; tone: see.d ? see.heat(see.d.cpu.temp) === Look.dim ? Look.text : see.heat(see.d.cpu.temp) : Look.text }
        Fact { name: see.app.t("gpu"); value: see.d && see.d.gpu.name ? see.app.num(see.d.gpu.temp) + "°  " + see.app.num(see.d.gpu.fan) + "%" : "" }
        Fact { visible: !!frost.c.temps.board && x + width <= frost.room; name: see.app.t("board"); value: frost.c.temps.board + "°" }
        Fact { visible: !!frost.c.temps.ssd && x + width <= frost.room; name: "SSD"; value: frost.c.temps.ssd + "°" }
        Repeater {
          model: frost.c.fans.length
          Fact { required property int index; readonly property var f: frost.c.fans[index] || ["", 0]; visible: x + width <= frost.room; name: see.app.fan(f); value: see.app.num(f[1]) + " rpm" }
        }
      }
    }

    // ---- memory
    Card {
      y: see.rowA + see.strip + see.gap * 2; width: see.third; height: see.rowB; turn: 1; name: see.app.t("memory"); gauge: "mem"; ink: "#8f74f2"
      about: see.d ? see.app.bytes((see.d.mem.total - see.d.mem.free) * 1024) + (see.third > 220 ? " / " + see.app.bytes(see.d.mem.total * 1024) : "") : ""
      Plot { x: 1; y: 58; width: parent.width - 2; height: parent.height - y - 48; ids: ["mem"]; ink: "#8f74f2" }
      Roll { x: 16; y: 38; size: 24; text: see.d ? see.app.num(100 * (1 - see.d.mem.free / see.d.mem.total)) + "%" : "" }
      Track { x: 16; y: parent.height - 38; width: parent.width - 32; ink: "#8f74f2"; share: see.d ? 1 - see.d.mem.free / see.d.mem.total : 0; second: see.d ? see.d.mem.cached / see.d.mem.total * 0.98 : 0 }
      Row { x: 16; y: parent.height - 25; spacing: 14; Fact { name: see.app.t("cached"); value: see.d ? see.app.bytes(see.d.mem.cached * 1024) : "" } Fact { visible: see.third > 220; name: "Swap"; value: see.d ? see.app.bytes((see.d.mem.swapTotal - see.d.mem.swapFree) * 1024) : "" } }
    }
    // ---- graphics
    Card {
      visible: !!see.d && !!see.d.gpu.name
      x: see.third + see.gap; y: see.rowA + see.strip + see.gap * 2; width: see.third; height: see.rowB; turn: 2; name: see.app.t("gpu"); gauge: "gpu"; ink: "#c95bea"
      about: see.d && see.d.gpu.name ? see.d.gpu.name.replace(/^NVIDIA (GeForce )?/, "") : ""
      Plot { x: 1; y: 58; width: parent.width - 2; height: parent.height - y - 48; ids: ["gpu"]; ink: "#c95bea" }
      Roll { x: 16; y: 38; size: 24; text: see.d && see.d.gpu.name ? see.app.num(see.d.gpu.use) + "%" : "" }
      Track { x: 16; y: parent.height - 38; width: parent.width - 32; ink: "#c95bea"; share: see.d && see.d.gpu.total ? see.d.gpu.used / see.d.gpu.total : 0 }
      Row { x: 16; y: parent.height - 25; spacing: 14; Fact { name: "VRAM"; value: see.d && see.d.gpu.name ? see.app.num(see.d.gpu.used / 1024, 1) + " GB" : "" } Fact { value: see.d && see.d.gpu.name ? see.app.num(see.d.gpu.temp) + " °C" : "" } Fact { value: see.d && see.d.gpu.name ? see.app.num(see.d.gpu.power) + " W" : "" } }
    }
    // ---- network
    Card {
      id: wires
      readonly property var most: see.net ? Math.max.apply(null, [102400].concat(see.app.past["down:" + see.net.id] || [], see.app.past["up:" + see.net.id] || [])) * 1.1 : 100
      x: (see.third + see.gap) * 2; y: see.rowA + see.strip + see.gap * 2; width: see.third; height: see.rowB; turn: 3; name: see.app.t("network"); gauge: see.net ? "net:" + see.net.id : ""; ink: "#f2a33a"
      about: see.net ? see.net.id : ""
      Plot { x: 1; y: 66; width: parent.width - 2; height: parent.height - y - 28; ids: see.net ? ["down:" + see.net.id, "up:" + see.net.id] : []; ink: "#f2a33a"; ceiling: wires.most }
      Label { x: 16; y: 40; font.pixelSize: 15; font.weight: Font.DemiBold; font.features: ({ tnum: 1 }); text: see.net ? "↓ " + see.app.rate(see.net.down) : "" }
      Label { x: parent.width / 2 + 6; y: 40; font.pixelSize: 15; font.weight: Font.DemiBold; font.features: ({ tnum: 1 }); text: see.net ? "↑ " + see.app.rate(see.net.up) : "" }
      Fact { x: 16; y: parent.height - 25; name: see.app.t("totalNet"); value: see.net ? see.app.bytes(see.net.total) : "" }
    }

    // ---- what weighs most
    Card {
      id: weights
      y: see.rowA + see.strip + see.rowB + see.gap * 3; width: see.third * 2 + see.gap; height: see.rowC; turn: 4; name: see.app.t("heavy"); ink: Look.accent
      readonly property int fit: Math.max(1, Math.floor((height - 46) / 28))
      Segments { anchors.right: parent.right; anchors.rightMargin: 9; y: 8; cell: 26; size: 12; pad: 20; color: "transparent"; options: [["cpu", see.app.t("cpu")], ["mem", see.app.t("memory")]]; value: see.by; onChosen: function(to) { see.by = to } }
      Repeater {
        model: Math.min(weights.fit, see.heavy.length)
        Press {
          id: heavyRow
          required property int index
          readonly property var p: see.heavy[index] || null
          x: 8; y: 40 + index * 28; width: weights.width - 16; height: 28; radius: 8; activeFocusOnTab: false
          onClicked: if (p) see.picked(p.id)
          Image { id: face; x: 9; anchors.verticalCenter: parent.verticalCenter; width: 18; height: 18; visible: status === Image.Ready; source: heavyRow.p ? heavyRow.p.icon : ""; sourceSize.width: 36; sourceSize.height: 36; mipmap: true }
          Glyph { visible: !face.visible; x: 9; width: 18; height: parent.height; text: "󰒓"; font.pixelSize: 14; color: Look.faint }
          Label { x: 36; width: parent.width * 0.4 - x; height: parent.height; text: heavyRow.p ? heavyRow.p.name : "" }
          Track { x: parent.width * 0.42; anchors.verticalCenter: parent.verticalCenter; width: Math.min(parent.width * 0.3, parent.width * 0.58 - 146); height: 4; ink: see.by === "cpu" ? "#3f97ff" : "#8f74f2"; share: !heavyRow.p || !see.heavy.length ? 0 : heavyRow.p[see.by] / Math.max(see.by === "cpu" ? 5 : 1, see.heavy[0][see.by]) }
          Label { anchors.right: parent.right; anchors.rightMargin: 88; height: parent.height; font.pixelSize: 12; font.features: ({ tnum: 1 }); color: see.by === "cpu" ? Look.text : Look.dim; text: heavyRow.p ? see.app.pct(heavyRow.p.cpu) : "" }
          Label { anchors.right: parent.right; anchors.rightMargin: 9; height: parent.height; font.pixelSize: 12; font.features: ({ tnum: 1 }); color: see.by === "mem" ? Look.text : Look.dim; text: heavyRow.p ? see.app.bytes(heavyRow.p.mem) : "" }
        }
      }
    }
    // ---- disks
    Card {
      id: store
      readonly property var disk: see.d && see.d.disks.length ? see.d.disks.slice().sort(function(a, b) { return b.read + b.write - a.read - a.write })[0] : null
      x: (see.third + see.gap) * 2; y: see.rowA + see.strip + see.rowB + see.gap * 3; width: see.third; height: see.rowC; turn: 5; name: see.app.t("diskUse"); gauge: disk ? "disk:" + disk.id : ""; ink: "#38c872"
      about: disk ? see.app.pct(disk.use) : ""
      Column {
        x: 16; y: 44; width: parent.width - 32; spacing: 11
        Row { spacing: 16; Fact { name: see.app.t("reading"); value: store.disk ? see.app.rate(store.disk.read) : "" } Fact { name: see.app.t("writing"); value: store.disk ? see.app.rate(store.disk.write) : "" } }
        Repeater {
          model: see.d ? see.d.volumes.slice(0, 3) : []
          Column {
            id: volume
            required property var modelData
            width: parent.width; spacing: 6
            Item { width: parent.width; height: 16; Label { font.pixelSize: 12; width: parent.width * 0.45; elide: Text.ElideMiddle; text: volume.modelData.at === "/" ? see.app.t("system") : volume.modelData.at.split("/").pop() } Label { anchors.right: parent.right; font.pixelSize: 12; color: Look.dim; text: see.app.t("left").arg(see.app.bytes(volume.modelData.free)) } }
            Track { width: parent.width; ink: volume.modelData.free / volume.modelData.total < 0.08 ? Look.crit : "#38c872"; share: 1 - volume.modelData.free / volume.modelData.total }
          }
        }
        Column {
          width: parent.width; spacing: 6; visible: !!see.d && see.d.mem.swapTotal > 0
          Item { width: parent.width; height: 16; Label { font.pixelSize: 12; text: "Swap" } Label { anchors.right: parent.right; font.pixelSize: 12; color: Look.dim; text: see.d ? see.app.t("left").arg(see.app.bytes(see.d.mem.swapFree * 1024)) : "" } }
          Track { width: parent.width; ink: "#38c872"; share: see.d && see.d.mem.swapTotal ? 1 - see.d.mem.swapFree / see.d.mem.swapTotal : 0 }
        }
      }
      Fact { x: 16; y: parent.height - 27; name: see.app.t("uptime"); value: see.d ? see.app.lasted(see.d.cpu.up) : "" }
    }
  }
}
