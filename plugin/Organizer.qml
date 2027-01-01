import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import "."

// Every window of the workspace in front, spread out from where it is. Click one to go to it, drag it to
// another workspace, or lay them all out at once: the layout under the pointer shows how it would be.
// Asked for in a hurry (`quick`) it lays the real windows out at once and only leaves the layouts on screen for a moment.
PanelWindow {
  id: org
  required property Item anchorItem
  property var bar: null
  property string edge: ""
  property bool open: false
  signal dismissed()

  screen: anchorItem && anchorItem.QsWindow.window ? anchorItem.QsWindow.window.screen : null
  visible: open || grow.value > 0.004 || slip.value > 0.004
  property bool quick: false
  color: "transparent"
  exclusionMode: ExclusionMode.Ignore
  anchors { top: true; bottom: true; left: true; right: true }
  WlrLayershell.namespace: "skerry-flight"
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: !open || quick ? WlrKeyboardFocus.None : primed ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
  mask: Region { item: !org.open ? null : org.quick ? tray : keys }
  property bool primed: false
  // Exclusive until the keyboard is really here, however long the window takes to come up.
  Timer { id: prime; property int tries: 0; interval: 60; repeat: true; onRunningChanged: tries = 0; onTriggered: if ((++tries > 1 && here.Window.active) || tries > 25) { stop(); org.primed = true } }
  Item { id: here }

  readonly property var monitor: screen ? Hyprland.monitorFor(screen) : null
  readonly property var space: monitor ? monitor.activeWorkspace : null
  readonly property real t: grow.value
  readonly property real title: 30

  // The windows of this workspace, the last used first, and where each one is on the screen with its title bar.
  property var wins: []
  function info(h) { return h && h.lastIpcObject ? h.lastIpcObject : ({}) }
  function gather() {
    wins = Hyprland.toplevels.values.filter(function(h) { var i = info(h); return h.wayland && space && h.workspace && h.workspace.id === space.id && i.at && !i.hidden })
      .sort(function(a, b) { return (info(a).focusHistoryID || 0) - (info(b).focusHistoryID || 0) })
  }
  function crown(h) { var i = info(h); return i.fullscreen >= 2 || (i.tags || []).some(function(t) { return t.indexOf("skerry-no-bar") === 0 }) ? 0 : title }
  function place(h) {
    var i = info(h), c = crown(h)
    return i.at ? Qt.rect(i.at[0] - screen.x, i.at[1] - screen.y - c, i.size[0], i.size[1] + c) : Qt.rect(width / 2, height / 2, 10, 10)
  }
  Connections { target: Hyprland.toplevels; enabled: org.open; function onValuesChanged() { again.restart() } }
  Connections { target: org.space ? org.space.toplevels : null; enabled: org.open; ignoreUnknownSignals: true; function onValuesChanged() { again.restart() } }
  Timer { id: again; interval: 60; onTriggered: { Hyprland.refreshToplevels(); late.restart() } }
  Timer { id: late; interval: 50; onTriggered: org.gather() }

  // Nothing moves before the pictures are there.
  property bool away: false
  property int waited: 0
  Timer {
    interval: 16; repeat: true; running: org.open && !org.quick && !org.away
    onTriggered: {
      org.waited += 1
      var ready = paper.status !== Image.Loading && org.waited > 2
      for (var i = 0; i < cards.count; i++) if (cards.itemAt(i) && !cards.itemAt(i).seen) ready = false
      if (ready || org.waited > 18) org.away = true
    }
  }
  Spring { id: grow; target: org.open && !org.quick && org.away ? 1 : 0; kind: org.open ? Pace.unfold : Pace.close }
  Spring { id: slip; target: org.open && (org.quick || org.away || value > 0.5) ? 1 : 0; kind: org.open ? Pace.open : Pace.close }
  onOpenChanged: {
    if (open) { quick = Store.hurried; was = null; turn = -1; layout = ""; if (quick) tidy(); else begin() }
    else { away = false; soon.stop() }
  }
  function begin() { quick = false; away = false; waited = 0; primed = false; prime.restart(); layout = ""; at = 0; pulled = null; settled = false; Hyprland.refreshToplevels(); first.restart(); keys.forceActiveFocus() }

  // Each call takes the next layout that suits this many windows, and after the last one things go back as they were.
  property var was: null
  property int turn: -1
  readonly property var turns: {
    var first = JSON.stringify(layouts[0].zones)
    return ["all"].concat(layouts.slice(1).filter(function(l) { return l.zones.length === wins.length && JSON.stringify(l.zones) !== first }).map(function(l) { return l.id }))
  }
  function tidy() { if (!quick) { lay(layout || "all"); return } Hyprland.refreshToplevels(); soon.restart(); fade.restart() }
  Timer {
    id: soon; interval: 45
    onTriggered: {
      org.gather()
      if (!org.wins.length) return
      if (!org.was) org.was = { mode: org.space ? Store.modeOf(org.space.id) : "floating", wins: org.wins.slice(), boxes: org.wins.map(org.place) }
      // A layout the windows already have would look as if nothing had happened.
      while (org.turn + 1 < org.turns.length && org.as(org.layouts.filter(function(l) { return l.id === org.turns[org.turn + 1] })[0].zones)) org.turn++
      if (org.turn + 1 < org.turns.length) org.use(org.turns[org.turn + 1]); else org.undo()
    }
  }
  // Whether the windows are laid out this way now, give or take what a program rounds its size to.
  function as(zones) {
    if (zones.length !== wins.length || wins.some(function(h) { return info(h).fullscreen > 0 })) return false
    var order = deal(zones)
    return wins.every(function(h, i) { var a = place(h), b = real(zones[order[i]]); return Math.abs(a.x - b.x) + Math.abs(a.y - b.y) < 12 && Math.abs(a.width - b.width) + Math.abs(a.height - b.height) < 24 })
  }
  function use(id) { turn = turns.indexOf(id); layout = id; apply(chosen.zones, dealt); fade.restart() }
  function undo() {
    turn = -1; layout = ""; fade.restart()
    if (!was) return
    if (was.mode !== "floating") Store.arrange(space.id, was.mode)
    else send(was.wins.map(function(h, i) { var r = was.boxes[i]; return [h, [(r.x - free.x - 8) / free.width, (r.y - free.y - 8) / free.height, (r.width + 8) / free.width, (r.height + 8) / free.height]] }))
  }
  Timer { id: fade; interval: 2800; onTriggered: if (org.open && org.quick) { if (onTray.hovered) restart(); else org.dismissed() } }
  Timer { id: first; interval: 24; onTriggered: { org.gather(); Qt.callLater(function() { org.settled = true }) } }
  // Before this the cards take their places without moving.
  property bool settled: false

  readonly property real chip: Math.round(Math.min(104, height * 0.115))
  readonly property rect room: Qt.rect(48, chip + 66, width - 96, height - chip - 66 - 152)

  // Rows that keep who is above and who is to the left, at the largest size that fits.
  readonly property var spread: {
    var list = wins.map(function(h, i) { var r = place(h), k = Math.max(0.85, Math.min(1.7, Math.pow(620000 / Math.max(1, r.width * r.height), 0.22))); return { i: i, x: r.x + r.width / 2, y: r.y + r.height / 2, w: r.width * k, h: r.height * k } })
    var n = list.length, best = null, gap = 34, under = 40
    if (!n) return []
    list.sort(function(a, b) { return a.y - b.y || a.x - b.x })
    for (var rows = 1; rows <= n; rows++) {
      var lines = [], from = 0
      for (var r = 0; r < rows; r++) { var to = Math.round((r + 1) * n / rows); lines.push(list.slice(from, to).sort(function(a, b) { return a.x - b.x })); from = to }
      var high = lines.reduce(function(a, l) { return a + Math.max.apply(null, l.map(function(o) { return o.h })) }, 0)
      var s = Math.min(0.86, (room.height - rows * under - (rows - 1) * gap) / high)
      lines.forEach(function(l) { s = Math.min(s, (room.width - (l.length - 1) * gap) / l.reduce(function(a, o) { return a + o.w }, 0)) })
      if (s > 0 && (!best || s > best.s * 1.02)) best = { s: s, lines: lines, high: high }
    }
    if (!best) return []
    var out = [], y = room.y + (room.height - best.high * best.s - best.lines.length * under - (best.lines.length - 1) * gap) / 2
    best.lines.forEach(function(l) {
      var tallest = Math.max.apply(null, l.map(function(o) { return o.h })) * best.s
      var x = room.x + (room.width - l.reduce(function(a, o) { return a + o.w * best.s }, 0) - (l.length - 1) * gap) / 2
      l.forEach(function(o) { out[o.i] = Qt.rect(x, y + (tallest - o.h * best.s) / 2, o.w * best.s, o.h * best.s); x += o.w * best.s + gap })
      y += tallest + under + gap
    })
    return out
  }

  // The layouts, in parts of the free screen: x, y, width and height.
  function grid(n) {
    if (n === 3) return [[0, 0, 0.55, 1], [0.55, 0, 0.45, 0.5], [0.55, 0.5, 0.45, 0.5]]
    var rows = n < 4 ? 1 : n < 9 ? 2 : 3, out = [], from = 0
    for (var r = 0; r < rows; r++) { var to = Math.round((r + 1) * n / rows), c = to - from; for (var i = 0; i < c; i++) out.push([i / c, r / rows, 1 / c, 1 / rows]); from = to }
    return out
  }
  readonly property var layouts: [
    { id: "all", zones: grid(Math.max(1, wins.length)) },
    { id: "halves", zones: [[0, 0, 0.5, 1], [0.5, 0, 0.5, 1]] },
    { id: "wide", zones: [[0, 0, 0.62, 1], [0.62, 0, 0.38, 1]] },
    { id: "side", zones: [[0, 0, 0.55, 1], [0.55, 0, 0.45, 0.5], [0.55, 0.5, 0.45, 0.5]] },
    { id: "thirds", zones: [[0, 0, 1 / 3, 1], [1 / 3, 0, 1 / 3, 1], [2 / 3, 0, 1 / 3, 1]] },
    { id: "quarters", zones: [[0, 0, 0.5, 0.5], [0.5, 0, 0.5, 0.5], [0, 0.5, 0.5, 0.5], [0.5, 0.5, 0.5, 0.5]] }
  ].concat(wins.length === 1 ? [{ id: "middle", zones: [[0.17, 0.06, 0.66, 0.88]] }] : [])
  property string layout: ""
  readonly property var chosen: layouts.filter(function(l) { return l.id === org.layout })[0] || null
  // Zones on the real screen, the same way skerry/snap.lua counts them.
  readonly property var free: {
    var r = monitor && monitor.lastIpcObject && monitor.lastIpcObject.reserved ? monitor.lastIpcObject.reserved : [0, 30, 0, 72]
    return Qt.rect(r[0], r[1], width - r[0] - r[2] - 8, height - r[1] - r[3] - 8)
  }
  function real(z) { return Qt.rect(free.x + 8 + z[0] * free.width, free.y + 8 + z[1] * free.height, z[2] * free.width - 8, z[3] * free.height - 8) }
  // The window in use takes the first place; each of the others the place nearest to where it already is.
  function deal(zones) {
    var out = [], left = wins.slice(0, zones.length).map(function(h, i) { return i }), spots = zones.map(function(z, i) { return i })
    var even = zones.every(function(z) { return Math.abs(z[2] * z[3] - zones[0][2] * zones[0][3]) < 0.01 })
    if (!even && left.length) { out[0] = 0; left.shift(); spots.shift() }
    while (left.length && spots.length) {
      var best = null
      left.forEach(function(w) { var r = place(wins[w]); spots.forEach(function(s) {
        var z = real(zones[s]), d = Math.pow(r.x + r.width / 2 - z.x - z.width / 2, 2) + Math.pow(r.y + r.height / 2 - z.y - z.height / 2, 2)
        if (!best || d < best.d) best = { d: d, w: w, s: s }
      }) })
      out[best.w] = best.s
      left.splice(left.indexOf(best.w), 1); spots.splice(spots.indexOf(best.s), 1)
    }
    return out
  }
  readonly property var dealt: chosen ? deal(chosen.zones) : []
  // A small screen in the middle of the room, for the layout under the pointer.
  readonly property real mini: Math.min(room.width / width, (room.height - 10) / (free.height + 8))
  function shrunk(r) { return Qt.rect(width / 2 + (r.x - width / 2) * mini, room.y + (room.height - (free.height + 8) * mini) / 2 + (r.y - free.y) * mini, r.width * mini, r.height * mini) }

  function apply(zones, order) {
    var list = []
    wins.forEach(function(h, i) { if (order[i] !== undefined) list.push([h, zones[order[i]]]) })
    if (!list.length) return
    var go = function() { send(list) }
    if (space && space.id > 0 && Store.modeOf(space.id) !== "floating") { loose.id = space.id; loose.go = go; loose.restart(); Store.arrange(space.id, "floating") } else go()
  }
  // Under the pictures the windows are put in place at once; in the open they glide there.
  function send(list) {
    var moves = list.map(function(m) { return "{\"0x" + m[0].address.replace(/^0x/, "") + "\"," + m[1].map(function(v) { return v.toFixed(7) }).join(",") + "}" })
    Hyprland.dispatch("skerry_snap.lay({" + moves.join(",") + "}" + (quick ? ", true" : "") + ")"); Hyprland.refreshToplevels()
  }
  // The windows can only take their places after they are loose, and a busy computer takes its time to say so.
  Timer { id: loose; property var go: null; property int id: 0; interval: 2000; onTriggered: { var f = go; go = null; if (f) f() } }
  Timer { id: untied; interval: 90; onTriggered: if (loose.running) { loose.stop(); loose.triggered() } }
  Connections { target: Store; enabled: loose.running; function onModesChanged() { if (Store.modeOf(loose.id) === "floating") untied.restart() } }
  // The windows are already in place underneath when the pictures land on them.
  function lay(id) {
    if (!wins.length) { dismissed(); return }
    layout = id
    apply(chosen.zones, dealt)
    landing.restart()
  }
  Timer { id: landing; interval: 70; onTriggered: if (loose.running) restart(); else org.dismissed() }
  function mode(to) { if (space) Store.arrange(space.id, to); dismissed() }
  function pick(i) { var h = wins[i]; if (h) { front = i; Hyprland.dispatch("hl.dsp.focus({ window = \"address:0x" + h.address.replace(/^0x/, "") + "\" })"); Hyprland.dispatch("hl.dsp.window.bring_to_top()") } dismissed() }
  property int front: -1
  property int at: 0
  function step(dx, dy) {
    var here = spread[at], best = -1, far = 1e9
    if (!here) return
    spread.forEach(function(r, i) {
      var ax = r.x + r.width / 2 - here.x - here.width / 2, ay = r.y + r.height / 2 - here.y - here.height / 2
      var along = dx ? ax * dx : ay * dy, off = Math.abs(dx ? ay : ax)
      if (i !== at && along > 8 && along + off * 2 < far) { far = along + off * 2; best = i }
    })
    if (best >= 0) at = best
  }

  // A picture in the hand.
  property var pulled: null
  // Given back with the button still down.
  property bool spent: false
  property point hand: Qt.point(0, 0)
  function over(item) { if (!pulled || !item) return false; var p = item.mapFromItem(keys, hand.x, hand.y); return p.x >= 0 && p.y >= 0 && p.x < item.width && p.y < item.height }
  function drop() {
    var h = pulled, i, chip = null, z = null
    for (i = 0; i < chips.count; i++) if (chips.itemAt(i).aimed) chip = chips.itemAt(i)
    for (i = 0; i < tiles.count; i++) if (tiles.itemAt(i).cell >= 0) z = tiles.itemAt(i).modelData.zones[tiles.itemAt(i).cell]
    pulled = null
    if (!h) return
    if (chip) chip.take(h)
    else if (z) { Hyprland.dispatch("skerry_snap.lay({{\"0x" + h.address.replace(/^0x/, "") + "\"," + z.map(function(v) { return v.toFixed(4) }).join(",") + "}})"); front = wins.indexOf(h); Hyprland.refreshToplevels(); landing.restart() }
  }

  Item {
    id: keys
    // Tab goes along the windows, then along the workspaces and the choices under them, and back here.
    anchors.fill: parent; focus: true; activeFocusOnTab: true
    Keys.onPressed: function(e) {
      e.accepted = true
      if (e.key === Qt.Key_Escape) { if (org.pulled) { org.spent = true; org.pulled = null } else if (org.layout) org.layout = ""; else org.dismissed() }
      else if (e.key === Qt.Key_Left) org.step(-1, 0)
      else if (e.key === Qt.Key_Right) org.step(1, 0)
      else if (e.key === Qt.Key_Up) org.step(0, -1)
      else if (e.key === Qt.Key_Down) org.step(0, 1)
      else if (e.key === Qt.Key_Tab) { if (org.at < org.wins.length - 1) org.at++; else { org.at = 0; var n = keys.nextItemInFocusChain(true); if (n && n !== keys) n.forceActiveFocus(Qt.TabFocusReason) } }
      else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { if (org.layout) org.lay(org.layout); else org.pick(org.at) }
      else if (e.key === Qt.Key_Delete && org.wins[org.at]) org.wins[org.at].wayland.close()
      else if (e.key >= Qt.Key_1 && e.key < Qt.Key_1 + org.layouts.length) { var id = org.layouts[e.key - Qt.Key_1].id; if (org.layout === id) org.lay(id); else org.layout = id }
    }
    MouseArea { anchors.fill: parent; onClicked: org.dismissed() }
    Tips {}

    // The wallpaper hides the real windows while their pictures fly over it.
    Item {
      anchors.fill: parent
      opacity: Math.max(0, Math.min(1, org.t * 5))
      Rectangle { anchors.fill: parent; color: "#101014" }
      Image { id: paper; anchors.fill: parent; asynchronous: true; fillMode: Image.PreserveAspectCrop; source: Look.paper; sourceSize.width: org.screen ? Math.round(org.screen.width * org.screen.devicePixelRatio) : 1920 }
      Rectangle { anchors.fill: parent; color: "#000000"; opacity: 0.34 * Math.max(0, Math.min(1, org.t)) }
    }

    // The screen the layout is drawn on.
    Rectangle {
      readonly property rect r: org.shrunk(Qt.rect(0, org.free.y, org.width, org.free.height + 8))
      x: r.x; y: r.y; width: r.width; height: r.height; radius: 18
      color: Qt.rgba(1, 1, 1, 0.06); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.16)
      opacity: org.chosen && org.open ? org.t : 0; visible: opacity > 0.01
      Behavior on opacity { NumberAnimation { duration: Pace.fade } }
    }

    Repeater {
      id: cards
      model: Steady { list: org.quick ? [] : org.wins; objectProp: "address" }
      Item {
        id: card
        required property var modelData
        readonly property int index: org.wins.indexOf(modelData)
        readonly property bool seen: shot.hasContent
        readonly property rect home: org.place(modelData)
        readonly property int zone: org.chosen && org.dealt[index] !== undefined ? org.dealt[index] : -1
        readonly property bool out: org.chosen !== null && zone < 0
        readonly property rect goal: zone >= 0 ? org.shrunk(org.real(org.chosen.zones[zone])) : org.spread[index] || home
        readonly property bool held: org.pulled === modelData
        // One ring at a time: with the keyboard on the strip above, only the pointer marks a window.
        readonly property bool here: org.at === index && !org.chosen && !org.pulled && (keys.focus || touch.containsMouse)
        Spring { id: gx; target: card.goal.x; kind: Pace.open; rest: 0.1 }
        Spring { id: gy; target: card.goal.y; kind: Pace.open; rest: 0.1 }
        Spring { id: gw; target: card.goal.width; kind: Pace.unfold; rest: 0.1 }
        Spring { id: gh; target: card.goal.height; kind: Pace.unfold; rest: 0.1 }
        Component.onCompleted: if (!org.settled) snap()
        onGoalChanged: if (!org.settled) snap()
        function snap() { gx.jump(goal.x); gy.jump(goal.y); gw.jump(goal.width); gh.jump(goal.height) }
        // In the hand it shrinks around the point it was taken by.
        Spring { id: lift; target: card.held ? 1 : 0; kind: Pace.move }
        property point took: Qt.point(0.5, 0.5)
        property point last: Qt.point(0, 0)
        readonly property real small: 1 - lift.value * (1 - Math.min(1, 170 / Math.max(1, gw.value)))
        function mix(a, b) { return a + (b - a) * org.t }
        width: mix(home.width, gw.value); height: mix(home.height, gh.value)
        x: mix(home.x, gx.value) + (last.x - mix(home.x, gx.value) - took.x * width) * lift.value
        y: mix(home.y, gy.value) + (last.y - mix(home.y, gy.value) - took.y * height) * lift.value
        z: held || lift.value > 0.01 ? 200 : org.front === index ? 150 : 100 - index
        // Pictures have no glass, so they trade places with the real windows little by little.
        opacity: Math.max(0, Math.min(1, org.t * 7)) * (1 - leave) * (1 - 0.28 * lift.value)
        property real leave: out ? 1 : 0
        Behavior on leave { NumberAnimation { duration: Pace.still(150) } }
        transform: Scale { origin.x: card.took.x * card.width; origin.y: card.took.y * card.height; xScale: card.small; yScale: card.small }
        readonly property real fold: home.width > 0 ? width / home.width : 1
        readonly property real corner: 20 * Math.max(0.5, Math.min(1, fold)) * (org.info(modelData).fullscreen ? org.t : 1)
        Rectangle { anchors.fill: parent; anchors.margins: -5; radius: card.corner + 5; color: "transparent"; border.width: 3; border.color: Look.accent; opacity: card.here ? Math.max(0, org.t * 2 - 1) : 0; Behavior on opacity { NumberAnimation { duration: Pace.tint } } }
        Rectangle { anchors.fill: parent; radius: card.corner; color: Look.solid; layer.enabled: true; layer.effect: MultiEffect { shadowEnabled: true; shadowColor: "#000000"; shadowOpacity: 0.42; shadowBlur: 1; blurMax: 40; shadowVerticalOffset: 10 } }
        ClippingRectangle {
          id: face
          anchors.fill: parent; radius: card.corner; color: Look.solid; antialiasing: true
          // The wallpaper out of focus: what a see-through window has behind it.
          Image { x: -card.x; y: -card.y; width: org.width; height: org.height; fillMode: Image.PreserveAspectCrop; source: Look.paper; sourceSize.width: 48; smooth: true; asynchronous: true }
          Rectangle { anchors.fill: parent; color: Look.solid; opacity: 0.45 }
          Item {
            id: head
            width: parent.width; height: org.crown(card.modelData) * card.fold
            Rectangle { anchors.fill: parent; color: Look.solid; opacity: 0.55 }
            Row {
              x: 12 * card.fold; anchors.verticalCenter: parent.verticalCenter; spacing: 8 * card.fold
              Repeater { model: ["#ff5f57", "#febc2e", "#28c840"]; Rectangle { required property string modelData; width: 13 * card.fold; height: width; radius: width / 2; color: modelData } }
            }
          }
          ScreencopyView { id: shot; y: head.height; width: parent.width; height: parent.height - head.height; captureSource: org.visible ? card.modelData.wayland : null; live: org.open; constraintSize: Qt.size(width, height) }
          Rectangle { anchors.fill: parent; radius: card.corner; color: "transparent"; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.16) }
        }
        MouseArea {
          id: touch
          anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.MiddleButton; cursorShape: card.held ? Qt.ClosedHandCursor : Qt.PointingHandCursor
          property point from: Qt.point(0, 0)
          onContainsMouseChanged: if (containsMouse && !org.pulled) org.at = card.index
          onPressed: function(e) { org.spent = false; from = Qt.point(e.x, e.y) }
          onPositionChanged: function(e) {
            if (!(pressedButtons & Qt.LeftButton) || org.spent) return
            var p = mapToItem(keys, e.x, e.y)
            if (!card.held) { if (Math.abs(e.x - from.x) + Math.abs(e.y - from.y) < 10) return; card.took = Qt.point(from.x / card.width, from.y / card.height); org.layout = ""; org.pulled = card.modelData }
            card.last = p; org.hand = p
          }
          onReleased: function(e) { if (org.spent) return; if (card.held) org.drop(); else if (e.button === Qt.MiddleButton) card.modelData.wayland.close(); else if (containsMouse) org.pick(card.index) }
          onCanceled: org.pulled = null
        }
        // Its name under it.
        Item {
          anchors.horizontalCenter: parent.horizontalCenter; y: parent.height + 9; height: 26
          width: Math.min(name.implicitWidth + 32, Math.max(120, parent.width)); opacity: org.chosen || card.held ? 0 : Math.max(0, org.t * 2 - 1); visible: opacity > 0.01
          readonly property var entry: Store.entryFor(card.modelData.wayland ? card.modelData.wayland.appId : "")
          id: label
          Suit { width: 20; height: 20; y: 3; entry: label.entry; source: label.entry ? Store.iconOf(label.entry) : "" }
          Label { id: name; x: 27; width: Math.min(implicitWidth, label.width - 28); height: 26; text: card.modelData.title || Store.nameOf(card.modelData.wayland ? card.modelData.wayland.appId : ""); color: "#ffffff"; font.pixelSize: 12; font.weight: card.here ? Font.DemiBold : Font.Normal; style: Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.5) }
        }
        Press {
          tip: "close"; x: -9; y: -9; width: 26; height: 26; radius: 13; base: Look.solid; hover: Look.solid; activeFocusOnTab: false
          visible: opacity > 0.01; opacity: card.here && !org.pulled && (touch.containsMouse || hovered) ? Math.max(0, org.t * 2 - 1) : 0
          Behavior on opacity { NumberAnimation { duration: Pace.tint } }
          onClicked: card.modelData.wayland.close()
          Rectangle { anchors.fill: parent; radius: 13; color: "transparent"; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.24) }
          Glyph { anchors.fill: parent; text: "󰅖"; font.pixelSize: 13 }
        }
      }
    }
    Label { visible: org.settled && !org.quick && !org.wins.length; anchors.horizontalCenter: parent.horizontalCenter; y: org.room.y + org.room.height / 2 - 12; opacity: org.t; color: "#ffffff"; font.pixelSize: 15; text: Store.t("org.none") }

    // The workspaces of this monitor, each with what is in it.
    Row {
      id: strip
      anchors.horizontalCenter: parent.horizontalCenter; y: 18 - 60 * (1 - org.t); spacing: 14; opacity: Math.max(0, Math.min(1, org.t * 1.6 - 0.4))
      z: 120
      Repeater {
        id: chips
        model: Store.spotsOf(org.monitor)
        Item {
          id: one
          required property var modelData
          required property int index
          readonly property var ws: { var all = Hyprland.workspaces.values; for (var i = 0; i < all.length; i++) if (all[i].id === modelData.id) return all[i]; return null }
          readonly property bool current: !!org.space && org.space.id === modelData.id
          readonly property real k: org.chip / org.height
          readonly property bool aimed: org.pulled !== null && !current && org.over(one)
          function take(h) { Hyprland.dispatch("hl.dsp.window.move({ workspace = \"" + modelData.key + "\", follow = false, window = \"address:0x" + h.address.replace(/^0x/, "") + "\" })"); again.restart() }
          width: Math.round(org.width * k); height: org.chip + 22
          scale: puff.value * sink.value
          Give { id: sink; touch: chipTouch }
          activeFocusOnTab: org.open
          function go() { if (!current) Hyprland.dispatch("hl.dsp.focus({ workspace = \"" + modelData.key + "\" })"); org.dismissed() }
          // The arrows go along the strip; what is not for it goes on to the windows.
          Keys.onPressed: function(e) {
            var by = e.key === Qt.Key_Right ? 1 : e.key === Qt.Key_Left ? -1 : 0
            if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { if (!e.isAutoRepeat) go() }
            else if (by) { var to = chips.itemAt(index + by); if (to) to.forceActiveFocus(Qt.TabFocusReason) }
            else return
            e.accepted = true
          }
          Halo { on: one.activeFocus; anchors.fill: pane; gap: 7; radius: 10 }
          Spring { id: puff; target: one.aimed ? 1.09 : 1; kind: Pace.move }
          Rectangle { anchors.fill: pane; anchors.margins: -4; radius: 14; color: "transparent"; border.width: 2.5; border.color: one.aimed ? Look.accent : "#ffffff"; opacity: one.current || one.aimed ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Pace.fade } } }
          ClippingRectangle {
            id: pane
            width: parent.width; height: org.chip; radius: 10; color: "#101014"
            Image { anchors.fill: parent; asynchronous: true; fillMode: Image.PreserveAspectCrop; source: Look.paper; sourceSize.width: 480 }
            Repeater {
              model: org.visible && one.ws ? one.ws.toplevels.values.filter(function(h) { return h.wayland && org.info(h).at }).sort(function(a, b) { return org.info(b).focusHistoryID - org.info(a).focusHistoryID }) : []
              ClippingRectangle {
                id: bit
                required property var modelData
                readonly property rect r: org.place(modelData)
                x: r.x * one.k; y: r.y * one.k; width: Math.max(2, r.width * one.k); height: Math.max(2, r.height * one.k); radius: 3; color: Look.solid
                ScreencopyView { y: org.crown(bit.modelData) * one.k; width: parent.width; height: parent.height - y; captureSource: bit.modelData.wayland; live: false; constraintSize: Qt.size(width, height) }
              }
            }
            Rectangle { anchors.fill: parent; radius: 10; color: chipTouch.containsPress ? Qt.rgba(0, 0, 0, 0.16) : chipTouch.containsMouse && !one.current ? Qt.rgba(1, 1, 1, 0.12) : "transparent"; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.2); Behavior on color { ColorAnimation { duration: Pace.tint } } }
          }
          Label { anchors.horizontalCenter: parent.horizontalCenter; y: org.chip + 5; height: 18; text: one.modelData.name; color: "#ffffff"; opacity: one.current ? 1 : 0.75; font.pixelSize: 12; font.weight: one.current ? Font.DemiBold : Font.Normal }
          MouseArea { id: chipTouch; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: one.go() }
        }
      }
    }

    // The layouts, and how the workspace behaves from here on.
    Item {
      id: tray
      width: inner.width + 28; height: 92; anchors.horizontalCenter: parent.horizontalCenter
      readonly property real rest: parent.height - height - (org.quick ? org.height - org.free.y - org.free.height - 8 + 16 : 22)
      y: rest + 60 * (1 - slip.value); opacity: Math.max(0, Math.min(1, slip.value * 1.6 - 0.4)); z: 120
      HoverHandler { id: onTray }
      Glass { anchors.fill: parent; radius: 28; tint: Look.solid; deep: true; lens: false }
      MouseArea { anchors.fill: parent }
      Row {
        id: inner
        x: 14; y: 10; spacing: 4
        Repeater {
          id: tiles
          model: org.layouts
          Item {
            id: tile
            required property var modelData
            required property int index
            readonly property bool on: org.layout === modelData.id
            // The place under a window that is being dragged.
            readonly property int cell: {
              if (!org.over(board)) return -1
              var p = board.mapFromItem(keys, org.hand.x, org.hand.y)
              return modelData.zones.findIndex(function(z) { return p.x >= z[0] * board.width && p.x < (z[0] + z[2]) * board.width && p.y >= z[1] * board.height && p.y < (z[1] + z[3]) * board.height })
            }
            width: 88; height: 72; scale: tileSink.value
            Give { id: tileSink; touch: tileTouch }
            // With the keyboard it does what the pointer over it does: it is tried on the windows before it is chosen.
            activeFocusOnTab: org.open && !org.quick
            onActiveFocusChanged: if (org.open && !org.quick && !landing.running) { if (activeFocus) org.layout = modelData.id; else if (org.layout === modelData.id) org.layout = "" }
            Keys.onPressed: function(e) {
              var by = e.key === Qt.Key_Right ? 1 : e.key === Qt.Key_Left ? -1 : 0
              if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { if (!e.isAutoRepeat) org.lay(org.layout || modelData.id) }
              else if (by) { var to = tiles.itemAt(index + by); if (to) to.forceActiveFocus(Qt.TabFocusReason) }
              else return
              e.accepted = true
            }
            Halo { on: tile.activeFocus; anchors.fill: parent; gap: 0; radius: 16 }
            Rectangle { anchors.fill: parent; radius: 16; color: tile.on || tileTouch.containsMouse ? Look.fillHover : "transparent"; Behavior on color { ColorAnimation { duration: Pace.tint } } }
            Item {
              id: board
              x: 14; y: 8; width: 60; height: 36
              Repeater {
                model: tile.modelData.zones
                Rectangle {
                  required property var modelData
                  required property int index
                  x: modelData[0] * board.width + 1; y: modelData[1] * board.height + 1; width: modelData[2] * board.width - 2; height: modelData[3] * board.height - 2; radius: 4
                  color: tile.cell === index ? Look.accent : tile.on || tileTouch.containsMouse ? Qt.alpha(Look.accent, index === 0 ? 0.95 : 0.6) : Qt.alpha(Look.text, index === 0 ? 0.5 : 0.3)
                  Behavior on color { ColorAnimation { duration: Pace.tint } }
                }
              }
            }
            Label { anchors.horizontalCenter: parent.horizontalCenter; y: 49; height: 18; text: Store.t("org." + tile.modelData.id); font.pixelSize: 11; color: tile.on || tileTouch.containsMouse ? Look.text : Look.dim }
            MouseArea { id: tileTouch; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onContainsMouseChanged: if (org.open && !org.quick && !landing.running) { if (containsMouse) org.layout = tile.modelData.id; else if (org.layout === tile.modelData.id) org.layout = "" } onClicked: if (org.quick) org.use(tile.modelData.id); else org.lay(tile.modelData.id) }
          }
        }
        Repeater {
          model: org.quick ? [["󰕌", "org.back"], ["󰕰", "org.see"]] : []
          Item {
            id: extra
            required property var modelData
            width: 88; height: 72; scale: extraSink.value
            Give { id: extraSink; touch: extraTouch }
            Rectangle { anchors.fill: parent; radius: 16; color: extraTouch.containsMouse ? Look.fillHover : "transparent"; Behavior on color { ColorAnimation { duration: Pace.tint } } }
            Glyph { x: 14; y: 8; width: 60; height: 36; text: extra.modelData[0]; font.pixelSize: 22; color: extraTouch.containsMouse ? Look.accent : Qt.alpha(Look.text, 0.65) }
            Label { anchors.horizontalCenter: parent.horizontalCenter; y: 49; height: 18; text: Store.t(extra.modelData[1]); font.pixelSize: 11; color: extraTouch.containsMouse ? Look.text : Look.dim }
            MouseArea { id: extraTouch; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (extra.modelData[1] === "org.back") org.undo(); else org.begin() }
          }
        }
        Rectangle { width: 1; height: 48; y: 12; color: Look.line }
        Item { width: 6; height: 1 }
        Column {
          y: 9; spacing: 4
          Segments { size: 12; pad: 20; cell: 26; options: [["floating", Store.t("arrange.float")], ["dwindle", Store.t("arrange.tile")], ["scrolling", Store.t("arrange.strip")]]; value: org.space ? Store.modeOf(org.space.id) : ""; onChosen: function(to) { org.mode(to) } }
          Label { anchors.horizontalCenter: parent.horizontalCenter; height: 16; text: Store.t("org.mode"); font.pixelSize: 11; color: Look.dim }
        }
      }
    }
  }
}
