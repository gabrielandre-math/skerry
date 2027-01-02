import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "."

// Every window, live, the last used first. Letters filter, a number goes straight there.
Stage {
  id: sw
  property string filter: ""
  property int at: 1
  property var order: []
  // Few windows, larger pictures. Every one keeps the shape of its window.
  readonly property int pic: order.length <= 4 ? 204 : order.length <= 8 ? 168 : 138
  readonly property var plan: {
    var wides = shown.map(function(w) { return Math.max(176, Math.round(sw.pic * Store.shape(w)) + 24) })
    var room = Math.min(width - 80, 1640), sum = wides.reduce(function(a, b) { return a + b }, 0), lines = Math.max(1, Math.ceil(sum / room))
    var goal = lines === 1 ? room : Math.min(room, sum / lines + 150), rows = [[]], x = 0
    wides.forEach(function(w, i) { if (x && x + w > goal) { rows.push([]); x = 0 } rows[rows.length - 1].push(i); x += w })
    var most = Math.max.apply(null, rows.map(function(r) { return r.reduce(function(a, i) { return a + wides[i] }, 0) }).concat([310])), spots = []
    rows.forEach(function(r, n) {
      var at = 10 + (most - r.reduce(function(a, i) { return a + wides[i] }, 0)) / 2
      r.forEach(function(i) { spots[i] = { x: at, y: 10 + n * (sw.pic + 52), w: wides[i], row: n }; at += wides[i] })
    })
    return { spots: spots, wide: most, rows: rows.length }
  }
  function beside(way) {
    var here = plan.spots[at], best = at, far = 1e9
    plan.spots.forEach(function(s, i) { if (s.row !== here.row + way) return; var d = Math.abs(s.x + s.w / 2 - here.x - here.w / 2); if (d < far) { far = d; best = i } })
    return best
  }
  // The card that comes up under a pointer at rest is not the chosen one: only a pointer that moves chooses.
  property var lain: null
  function stirs(p) { var was = lain; lain = p; return !!was && Math.hypot(p.x - was.x, p.y - was.y) > 0.5 }
  held: true
  Timer { id: soon; interval: 90; onTriggered: sw.held = false }
  readonly property var shown: {
    var q = Store.plain(filter)
    return order.filter(function(w) { return w && (!q || Store.plain(w.title + " " + (Store.nameOf(w.appId) || w.appId)).indexOf(q) >= 0) })
  }
  onShownChanged: at = Math.max(0, Math.min(at, shown.length - 1))
  cardWidth: plan.wide + 20
  cardHeight: Math.min(height - 90, plan.rows * (pic + 52) + 20 + (filter ? 40 : 0))
  focusItem: keys

  function gather() {
    var place = {}
    Hyprland.toplevels.values.forEach(function(h) { if (h.wayland && h.lastIpcObject) place[h.address] = h.lastIpcObject.focusHistoryID })
    var rank = function(w) { var h = Store.handleOf(w); var n = h ? place[h.address] : undefined; return n === undefined ? 999 : n }
    using = ToplevelManager.toplevels.values.some(function(w) { return w.activated && !Store.minimized(w) })
    order = ToplevelManager.toplevels.values.slice().map(function(w, i) { return { w: w, r: w.activated ? -1 : rank(w), i: i } }).sort(function(a, b) { return a.r - b.r || a.i - b.i }).map(function(x) { return x.w })
  }
  function call(way) {
    if (!open) return
    if (!shown.length) return
    at = (at + way + shown.length) % shown.length
  }
  function pick(i) { var w = shown[i]; dismissed(); if (w) Store.show(w) }
  // With a window in use the next one is chosen. With all of them minimized, the last one used.
  property bool using: false
  // A quick tap changes window without showing anything.
  onOpenChanged: if (!open) soon.stop(); else { held = true; lain = null; soon.restart(); filter = ""; gather(); at = Math.min(using ? 1 : 0, order.length - 1); spotX.jump(goal.x); spotY.jump(goal.y); spotW.jump(goal.width) }
  Connections { target: ToplevelManager.toplevels; enabled: sw.open; function onValuesChanged() { var v = ToplevelManager.toplevels.values; sw.order = sw.order.filter(function(w) { return v.indexOf(w) >= 0 }); if (!sw.order.length) sw.dismissed() } }

  readonly property rect goal: { var s = plan.spots[at]; return s ? Qt.rect(s.x, s.y, s.w, pic + 52) : Qt.rect(10, 10, 300, 200) }
  Spring { id: spotX; target: sw.goal.x; kind: Pace.quick; rest: 0.1 }
  Spring { id: spotY; target: sw.goal.y; kind: Pace.quick; rest: 0.1 }
  Spring { id: spotW; target: sw.goal.width; kind: Pace.quick; rest: 0.1 }

  Item {
    id: keys
    anchors.fill: parent; focus: true
    Keys.onPressed: function(e) {
      e.accepted = true
      if (e.key === Qt.Key_Escape) { if (sw.filter) sw.filter = ""; else sw.dismissed() }
      else if (e.key === Qt.Key_Tab) sw.call(e.modifiers & Qt.ShiftModifier ? -1 : 1)
      else if (e.key === Qt.Key_Backtab || e.key === Qt.Key_Left) sw.call(-1)
      else if (e.key === Qt.Key_Right) sw.call(1)
      else if (e.key === Qt.Key_Down) sw.at = sw.beside(1)
      else if (e.key === Qt.Key_Up) sw.at = sw.beside(-1)
      else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) sw.pick(sw.at)
      else if (e.key === Qt.Key_Delete) { if (sw.shown[sw.at]) sw.shown[sw.at].close() }
      else if (e.key === Qt.Key_Backspace) sw.filter = sw.filter.slice(0, -1)
      else if (e.key >= Qt.Key_1 && e.key <= Qt.Key_9 && !sw.filter) { if (sw.shown[e.key - Qt.Key_1]) sw.pick(e.key - Qt.Key_1) }
      else if (e.key >= Qt.Key_A && e.key <= Qt.Key_Z || e.key >= Qt.Key_0 && e.key <= Qt.Key_9) sw.filter += String.fromCharCode(e.key).toLowerCase()
      else if (e.key === Qt.Key_Space && sw.filter) sw.filter += " "
    }
    Rectangle { visible: sw.shown.length > 0; x: spotX.value + 2; y: spotY.value + 2; width: spotW.value - 4; height: sw.goal.height - 4; radius: 18; color: Qt.alpha(Look.accent, 0.2); border.width: 2; border.color: Look.accent }
    Repeater {
      model: Steady { list: sw.shown }
      Item {
        id: card
        required property var modelData
        required property int index
        readonly property real here: index > 11 ? 1 : Math.max(0, Math.min(1, sw.t * 2.4 - 0.4 - index * 0.1))
        readonly property var entry: Store.entryFor(modelData.appId)
        readonly property var spot: sw.plan.spots[index] || ({ x: 10, y: 10, w: 200 })
        x: slipX.value; y: slipY.value; width: spot.w; height: sw.pic + 52
        opacity: here; scale: (0.84 + 0.16 * here) * sink.value
        Give { id: sink; touch: over }
        Spring { id: slipX; target: card.spot.x; kind: Pace.move; rest: 0.1 }
        Spring { id: slipY; target: card.spot.y; kind: Pace.move; rest: 0.1 }
        MouseArea { id: over; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onPositionChanged: function(m) { if (sw.stirs(mapToItem(null, m.x, m.y))) sw.at = card.index } onClicked: sw.pick(card.index) }
        Crisp { x: 14; y: 12; width: 20; height: 20; source: card.entry ? Store.iconOf(card.entry) : "" }
        Label { x: 42; y: 11; width: parent.width - 42 - 40; height: 22; text: card.modelData.title || card.modelData.appId; font.pixelSize: 12; font.weight: sw.at === card.index ? Font.DemiBold : Font.Normal }
        Rectangle { visible: card.index < 9 && !over.containsMouse; anchors.right: parent.right; anchors.rightMargin: 13; y: 12; width: 20; height: 20; radius: 8; color: Look.fill; Label { anchors.centerIn: parent; text: card.index + 1; font.pixelSize: 11; color: Look.dim } }
        Press { tip: "close"; visible: opacity > 0.01; opacity: over.containsMouse || hovered ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Pace.tint } } anchors.right: parent.right; anchors.rightMargin: 11; y: 10; width: 24; height: 24; radius: 8; activeFocusOnTab: false; onClicked: card.modelData.close(); Glyph { anchors.fill: parent; text: "󰅖"; font.pixelSize: 13; color: Look.dim } }
        Item {
          x: 12; y: 40; width: parent.width - 24; height: parent.height - 52
          ScreencopyView { id: shot; anchors.centerIn: parent; captureSource: sw.open ? card.modelData : null; live: true; constraintSize: Qt.size(parent.width, parent.height) }
          Crisp { anchors.centerIn: parent; visible: !shot.hasContent; width: 48; height: 48; opacity: 0.6; source: card.entry ? Store.iconOf(card.entry) : "" }
        }
      }
    }
    Label { visible: sw.shown.length === 0; anchors.centerIn: parent; anchors.verticalCenterOffset: -16; color: Look.dim; text: Store.t("switch.none") }
    Row {
      visible: sw.filter !== ""
      anchors.horizontalCenter: parent.horizontalCenter; y: parent.height - 38; spacing: 8
      Glyph { width: 18; height: 24; text: "󰍉"; font.pixelSize: 15; color: Look.dim }
      Label { height: 24; text: sw.filter; font.pixelSize: 15; font.weight: Font.DemiBold }
    }
  }
}
