import QtQuick
import QtQuick.Controls.Basic as C
import qs.Commons as Commons
import Quickshell
import "Kit"

// The menu of the right button, with menus inside it. A row is { g: symbol, t: text, k: keys, run: what it does, sub: rows or a
// function that gives them, off, on: marked, crit, icon }; null is a line between groups.
Item {
  id: menu
  anchors.fill: parent
  property bool up: false
  property var stack: []
  readonly property var depths: stack.map(function(_, i) { return i })
  property Item before: null
  signal closed()
  z: 60

  FontMetrics { id: wide; font.family: Look.font; font.pixelSize: 13 }
  FontMetrics { id: fine; font.family: Look.font; font.pixelSize: 11 }
  function tidy(rows) {
    var out = []
    ;(rows || []).forEach(function(r) { if (r || out.length && out[out.length - 1]) out.push(r) })
    while (out.length && !out[out.length - 1]) out.pop()
    return out
  }
  function measured(rows) {
    var w = rows.reduce(function(m, r) { return r ? Math.max(m, 38 + wide.advanceWidth(r.t) + (r.k ? 26 + fine.advanceWidth(r.k) : 0) + (r.sub ? 30 : 16)) : m }, 190)
    return { w: Math.ceil(Math.min(340, w)) + 12, h: rows.reduce(function(s, r) { return s + (r ? 30 : 9) }, 12) }
  }
  // The press that opened it, carried to a row, in this menu or in one inside it, and let go there.
  Pull {
    id: pull
    find: function(item, x, y) {
      var p = item.mapToItem(menu, x, y)
      for (var d = menu.stack.length - 1; d >= 0; d--) {
        var s = menu.stack[d]
        if (p.x < s.x || p.x > s.x + s.w || p.y < s.y || p.y > s.y + s.h) continue
        var at = p.y - s.y - 6 + (s.scroll || 0)
        for (var i = 0; i < s.rows.length; i++) { var h = s.rows[i] ? 30 : 9; if (at >= 0 && at < h) return s.rows[i] && !s.rows[i].off ? i * 100 + d : -1; at -= h }
        return -1
      }
      return -2
    }
    onOver: function(n) {
      if (n < 0 || winks.running) return
      var d = n % 100, i = Math.floor(n / 100)
      if (menu.marks[d] === i) return
      var m = Object.assign({}, menu.marks); m[d] = i; menu.marks = m
      open.depth = d; open.at = i; open.restart()
    }
    onChosen: function(n) { open.stop(); menu.take(n % 100, Math.floor(n / 100)) }
    onAway: menu.close()
  }
  function show(px, py, list, area) {
    var rows = tidy(list)
    if (!rows.length) return
    var s = measured(rows), h = Math.min(s.h, height - 16), flip = py + h > height - 8 && py - h > 8
    gone.stop(); lay = Qt.point(over.point.position.x, over.point.position.y); moved = false
    stack = [{ rows: rows, x: Math.max(8, Math.min(width - s.w - 8, px)), y: flip ? py - h : Math.max(8, Math.min(height - h - 8, py)), w: s.w, h: h, low: flip, right: px + s.w > width - 8, serial: ++serials }]
    if (!up) before = Window.activeFocusItem
    up = true
    keys.forceActiveFocus()
    pull.follow(area)
  }
  property int serials: 0
  // Where the pointer was when the menu came, until it really moves.
  property point lay
  HoverHandler { id: over; parent: menu.parent }
  property bool moved: false
  function stirred(p) { if (Math.abs(p.x - lay.x) + Math.abs(p.y - lay.y) > 1) moved = true; return moved }
  // Opens the menu of a row beside it.
  function dive(depth, at, byKey) {
    var from = stack[depth], r = from.rows[at]
    if (!r || !r.sub || r.off) return
    if (stack[depth + 1] && stack[depth + 1].of === at) { if (byKey) pick(depth + 1, first(stack[depth + 1].rows)); return }
    var rows = tidy(typeof r.sub === "function" ? r.sub() : r.sub), s = measured(rows), h = Math.min(s.h, height - 16), y = from.y + 6 - (from.scroll || 0)
    for (var i = 0; i < at; i++) y += from.rows[i] ? 30 : 9
    var left = from.x + from.w + s.w - 6 > width - 8 && from.x - s.w + 6 > 8
    stack = stack.slice(0, depth + 1).concat([{ rows: rows, x: left ? from.x - s.w + 6 : Math.min(width - s.w - 8, from.x + from.w - 6), y: Math.max(8, Math.min(height - h - 8, y - 6)), w: s.w, h: h, low: false, right: left, of: at, serial: ++serials }])
    if (byKey) pick(depth + 1, first(rows))
  }
  // The rows of a menu that is open have changed: the programs of a file arrived, the list of what was copied was read.
  function refill(rows) { if (!up || !stack.length) return; var s = stack.slice(); s[0] = Object.assign({}, s[0], { rows: tidy(rows) }); stack = s }
  function first(rows) { return rows.findIndex(function(r) { return r && !r.off }) }
  function close() { if (!up) return; pull.drop(); winks.stop(); up = false; if (before && before.visible) before.forceActiveFocus(); before = null; gone.restart(); closed() }
  Timer { id: gone; interval: 180; onTriggered: if (!menu.up) menu.stack = [] }
  function take(depth, at) {
    var r = stack[depth] && stack[depth].rows[at]
    if (!r || r.off) return
    if (r.sub) { dive(depth, at, true); return }
    if (winks.running) return
    pick(depth, at); winks.row = r; winks.depth = depth
    if (Pace.blink) { winks.dark = true; winks.restart() } else done()
  }
  function done() { var r = winks.row; winks.row = null; close(); if (r && r.run) r.run() }
  // The chosen row goes dark and lights again before anything happens, so that one sees what was chosen.
  Timer { id: winks; property var row: null; property int depth: -1; property bool dark: false; interval: Pace.blink / 2; onTriggered: if (dark) { dark = false; restart() } else menu.done() }
  // ---- the keyboard walks in the deepest one
  property var marks: ({})
  function pick(depth, at) { var m = {}; for (var k in marks) if (k < depth) m[k] = marks[k]; m[depth] = at; marks = m }
  onStackChanged: { var m = {}; for (var k in marks) if (k < stack.length && (k > 0 || up)) m[k] = marks[k]; marks = m }
  onUpChanged: if (up) marks = ({})
  function step(by) {
    var d = stack.length - 1, rows = stack[d].rows, n = marks[d] === undefined ? -1 : marks[d]
    if (n < 0 && by < 0) n = 0
    for (var i = 0; i < rows.length; i++) { n = (n + by + rows.length) % rows.length; if (rows[n] && !rows[n].off) break }
    pick(d, n)
  }
  function key(e) {
    var d = stack.length - 1, at = marks[d] === undefined ? -1 : marks[d]
    e.accepted = true
    if (d < 0 || winks.running) return
    if (e.key === Qt.Key_Down) step(1)
    else if (e.key === Qt.Key_Up) step(-1)
    else if (e.key === Qt.Key_Home) { pick(d, -1); step(1) }
    else if (e.key === Qt.Key_End) { pick(d, 0); step(-1) }
    else if (e.key === Qt.Key_Right) { if (stack[d].rows[at] && stack[d].rows[at].sub) dive(d, at, true) }
    else if (e.key === Qt.Key_Left) { if (d > 0) stack = stack.slice(0, d) }
    else if (e.key === Qt.Key_Escape) { if (d > 0) stack = stack.slice(0, d); else close() }
    else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) take(d, at)
    else if (e.text && e.text >= " ") {
      // A letter goes to the next row that starts with it.
      var c = e.text.toLowerCase(), rows = stack[d].rows
      for (var i = 1; i <= rows.length; i++) { var n = (at + i + rows.length) % rows.length; if (rows[n] && !rows[n].off && rows[n].t.toLowerCase().charAt(0) === c) { pick(d, n); break } }
    }
  }
  Item { id: keys; Keys.onPressed: function(e) { menu.key(e) } }
  MouseArea { anchors.fill: parent; visible: menu.up; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onPressed: function(m) { menu.close(); if (m.button === Qt.RightButton) m.accepted = false } onWheel: function(w) { w.accepted = true } }

  Repeater {
    model: ScriptModel { values: menu.depths }
    Item {
      id: panel
      required property int modelData
      // What it shows stays while it leaves.
      property var page: ({ rows: [], x: 0, y: 0, w: 200, h: 40 })
      readonly property var now: menu.stack[modelData]
      onNowChanged: if (now) { var fresh = now.serial !== page.serial; page = now; if (fresh) { wheel.spring.running = false; roll.contentY = 0; if (Commons.Style.reduceMotion) grow.jump(1); else { grow.jump(0); grow.running = true } } }
      readonly property int mark: menu.marks[modelData] === undefined ? -1 : menu.marks[modelData]
      x: page.x; y: page.y; width: page.w; height: page.h
      enabled: menu.up
      opacity: menu.up ? Math.min(1, grow.value * 2.2) : 0
      Behavior on opacity { id: veil; enabled: veil.targetValue === 0; NumberAnimation { duration: Pace.tint } }
      scale: 0.9 + 0.1 * grow.value
      transformOrigin: page.low ? (page.right ? Item.BottomRight : Item.BottomLeft) : page.right ? Item.TopRight : Item.TopLeft
      Spring { id: grow; target: 1; kind: Pace.open }
      Glass { anchors.fill: parent; radius: 14; lens: false; deep: true; tint: Qt.alpha(Look.pale ? Look.solid : Qt.lighter(Commons.Color.background, 1.35), 0.985) }
      // The mark glides from row to row.
      function topOf(i) { var y = 0; for (var n = 0; n < i; n++) y += page.rows[n] ? 30 : 9; return y }
      onMarkChanged: {
        if (mark < 0) return
        var y = topOf(mark)
        if (!lit.seen) { lit.seen = true; slide.jump(y) }
        slide.target = y
        wheel.see(y, 30)
      }
      Flickable {
        id: roll
        x: 6; y: 6; width: parent.width - 12; height: parent.height - 12; contentHeight: list.height; clip: contentHeight > height + 1; interactive: false
        onContentYChanged: if (panel.now) panel.now.scroll = contentY
        Reel { id: wheel; flick: roll; step: 60 }
        C.ScrollBar.vertical: Rail {}
        Rectangle {
          id: lit
          property bool seen: false
          readonly property var row: panel.page.rows[panel.mark]
          y: slide.value; width: parent.width; height: 30; radius: 9; color: row && row.crit ? Qt.alpha(Look.crit, 0.16) : Look.fillHover
          opacity: panel.mark >= 0 && !(winks.running && winks.dark && winks.depth === panel.modelData) ? 1 : 0
          Behavior on opacity { enabled: !winks.running; NumberAnimation { duration: Pace.tint; onRunningChanged: if (!running && lit.opacity === 0) lit.seen = false } }
          Behavior on color { ColorAnimation { duration: Pace.tint } }
          Spring { id: slide; kind: Pace.track; rest: 0.1 }
        }
        Column {
          id: list
          width: parent.width
          Repeater {
            model: panel.page.rows.length
            Item {
              id: row
              required property int index
              readonly property var r: panel.page.rows[index] || null
              width: list.width; height: r ? 30 : 9
              opacity: r && r.off ? 0.38 : 1
              Rectangle { visible: hit.containsPress && !!row.r && !row.r.off; anchors.fill: parent; radius: 9; color: Qt.alpha(Look.text, 0.08) }
              Rectangle { visible: !row.r; x: 8; y: 4; width: parent.width - 16; height: 1; color: Look.line }
              Glyph { visible: !!row.r && !(row.r.icon); x: 8; width: 20; height: parent.height; text: row.r ? row.r.on ? "󰄬" : row.r.g || "" : ""; font.pixelSize: 15; color: row.r && row.r.crit ? Look.crit : row.r && row.r.on ? Look.accent : Look.dim }
              Loader { active: !!row.r && !!row.r.icon; x: 9; anchors.verticalCenter: parent.verticalCenter; width: 18; height: 18; sourceComponent: Crisp { source: row.r.icon; pixels: 32 } }
              Label { x: 38; width: parent.width - x - (keysOf.text ? keysOf.implicitWidth + 20 : 0) - (row.r && row.r.sub ? 24 : 8); height: parent.height; text: row.r ? row.r.t : ""; color: row.r && row.r.crit ? Look.crit : Look.text }
              Label { id: keysOf; anchors.right: parent.right; anchors.rightMargin: 10; height: parent.height; text: row.r && row.r.k || ""; font.pixelSize: 11; color: Look.faint }
              Glyph { visible: !!row.r && !!row.r.sub; anchors.right: parent.right; anchors.rightMargin: 4; width: 18; height: parent.height; text: "󰅂"; font.pixelSize: 13; color: Look.dim }
              MouseArea {
                id: hit
                anchors.fill: parent; hoverEnabled: true; enabled: !!row.r; acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: row.r && !row.r.off ? Qt.PointingHandCursor : Qt.ArrowCursor
                // A pointer that was already lying here when the menu came did not choose anything.
                onPositionChanged: function(m) { if (!winks.running && panel.mark !== row.index && menu.stirred(mapToItem(menu, m.x, m.y))) enter() }
                function enter() {
                  if (!row.r || row.r.off) { if (panel.modelData === menu.stack.length - 1) menu.pick(panel.modelData, -1); return }
                  var m = Object.assign({}, menu.marks); m[panel.modelData] = row.index; menu.marks = m
                  open.depth = panel.modelData; open.at = row.index; open.restart()
                }
                onClicked: { open.stop(); if (row.r && row.r.sub) { var m = Object.assign({}, menu.marks); m[panel.modelData] = row.index; menu.marks = m; menu.dive(panel.modelData, row.index, false) } else menu.take(panel.modelData, row.index) }
              }
            }
          }
        }
      }
    }
  }
  // A moment on a row opens what is inside it, and closes what another one had opened. On the way into an open one nothing closes.
  Timer {
    id: open
    property int depth: 0
    property int at: -1
    interval: menu.stack.length > depth + 1 ? 230 : 130
    onTriggered: {
      var s = menu.stack[depth], r = s && s.rows[at]
      if (!menu.up || !r || menu.marks[depth] !== at) return
      if (r.sub) menu.dive(depth, at, false)
      else if (menu.stack.length > depth + 1) menu.stack = menu.stack.slice(0, depth + 1)
    }
  }
}
