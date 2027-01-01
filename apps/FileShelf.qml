import QtQuick
import QtQuick.Controls.Basic as C
import qs.Commons as Commons
import "Kit"

// The files of a folder, in a grid or in a list, with or without groups. Only what is on screen exists, whatever the size of the
// folder: a few cards that show one file after another. Whoever changes place glides there.
Item {
  id: view
  required property var app
  readonly property var items: app.shown
  property var parts: app.query === "" ? app.parts : []
  property bool grid: app.grid
  property real zoom: app.zoom
  // By the window: an index, or -1 for the empty part.
  signal asked(real x, real y, int at)
  signal grab()
  // The last choice came from the keyboard, so the one under it shows a line.
  property bool byKey: false

  // ---- where each one lies
  readonly property real edge: 8
  readonly property int across: grid ? Math.max(1, Math.floor((width - edge * 2) / (zoom + 46))) : 1
  readonly property real cw: grid ? Math.floor((width - edge * 2) / across) : width - edge * 2
  readonly property real ch: grid ? Math.round(zoom + 58) : 32
  property var secs: []
  property var index: ({})
  property real total: 0
  function arrange() {
    var out = [], y = edge, at = 0, p = parts.length ? parts : [["", items.length]]
    for (var i = 0; i < p.length; i++) {
      var n = Math.min(p[i][1], items.length - at), head = parts.length ? 36 : 0, rows = Math.ceil(n / across)
      out.push({ key: p[i][0], start: at, n: n, y: y, top: y + head, rows: rows })
      y += head + rows * ch + (head ? 8 : 0); at += n
    }
    secs = out; total = y + edge
  }
  function sec(i) { var a = 0, b = secs.length - 1; while (a < b) { var m = (a + b + 1) >> 1; if (secs[m].start <= i) a = m; else b = m - 1 } return a }
  function spot(i) { var s = secs[sec(i)], n = i - s.start; return [edge + (n % across) * cw, s.top + Math.floor(n / across) * ch] }
  // The first and the last of those that touch this band of the page.
  function span(y0, y1) {
    var a = -1, b = -1
    for (var k = 0; k < secs.length; k++) {
      var s = secs[k]
      if (!s.n || s.top + s.rows * ch <= y0 || s.top >= y1) continue
      var r0 = Math.max(0, Math.floor((y0 - s.top) / ch)), r1 = Math.min(s.rows - 1, Math.ceil((y1 - s.top) / ch) - 1)
      if (r1 < r0) continue
      if (a < 0) a = s.start + r0 * across
      b = Math.min(s.start + s.n - 1, s.start + (r1 + 1) * across - 1)
    }
    return [a, b]
  }
  function indexAt(x, y) {
    if (x < edge || x >= edge + across * cw) return -1
    for (var k = 0; k < secs.length; k++) { var s = secs[k]; if (y >= s.top && y < s.top + s.rows * ch) { var i = s.start + Math.floor((y - s.top) / ch) * across + Math.floor((x - edge) / cw); return i < s.start + s.n ? i : -1 } }
    return -1
  }
  // One step of the arrows, also from one group to the next.
  function beside(i, dx, dy) {
    if (i < 0) return dx + dy < 0 ? items.length - 1 : 0
    if (!dy) return Math.max(0, Math.min(items.length - 1, i + dx))
    var k = sec(i), s = secs[k], n = i - s.start, col = n % across, row = Math.floor(n / across) + dy
    while (row < 0 && k > 0) { s = secs[--k]; row += s.rows }
    while (row >= s.rows && k < secs.length - 1) { row -= s.rows; s = secs[++k] }
    if (row < 0) return i
    if (row >= s.rows) return dy === 1 && Math.floor(n / across) === s.rows - 1 ? i : s.start + s.n - 1
    return Math.min(s.start + s.n - 1, s.start + row * across + col)
  }
  readonly property int page: Math.max(1, Math.floor(roll.height / ch) - 1)

  // ---- the columns of the list
  readonly property var cols: {
    var w = width - edge * 2, list = app.columns.slice(), out = [], x = w
    // The narrow window keeps the name readable.
    while (list.length && w - list.reduce(function(s, c) { return s + c[1] }, 0) < 200) list.splice(list.length > 1 ? list.length - 2 : 0, 1)
    for (var i = list.length - 1; i >= 0; i--) { x -= list[i][1]; out.unshift({ id: list[i][0], x: x, w: list[i][1] }) }
    return [{ id: "name", x: 0, w: x }].concat(out)
  }

  // ---- the cards
  property var cards: []
  property int firstSeen: 0
  Component { id: make; FileTile {} }
  function lay(why) {
    var y0 = roll.contentY, y1 = y0 + roll.height, r = span(y0 - ch, y1 + ch), want = {}, free = [], i, c, p
    if (why === "enter") firstSeen = Math.max(0, span(y0, y1)[0])
    if (r[0] >= 0) for (i = r[0]; i <= r[1]; i++) want[items[i].path] = i
    for (i = 0; i < cards.length; i++) {
      c = cards[i]
      if (!c.entry) { free.push(c); continue }
      if (c.leaving) continue
      var n = want[c.entry.path]
      if (n !== undefined && why !== "enter") { p = spot(n); c.go(items[n], n, p[0], p[1], why !== "scroll" && why !== "size"); delete want[c.entry.path] }
      else if (why === "change" && index[c.entry.path] === undefined) c.leave()
      else { c.drop(); free.push(c) }
    }
    for (var k in want) {
      i = want[k]; p = spot(i); c = free.pop()
      if (!c) { c = make.createObject(page_, { view: view }); cards.push(c) }
      c.take(items[i], i, p[0], p[1], why === "change" && seen[k] === undefined || why === "shape")
    }
  }
  property var seen: ({})
  property string folder: ""
  property bool pending: false
  function refresh() {
    var now = {}, i
    for (i = 0; i < items.length; i++) now[items[i].path] = i
    arrange(); index = now
    if (pending) {
      pending = false; come.jump(0); come.running = true; jump(app.scrollOf()); lay("enter")
      if (Commons.Style.reduceMotion) come.jump(1)
    } else { settle(); lay(app.query !== "" ? "shape" : "change") }
    seen = now
  }
  onItemsChanged: Qt.callLater(refresh)
  onPartsChanged: Qt.callLater(refresh)
  function shape(why) { arrange(); settle(); lay(why) }
  onAcrossChanged: shape("glide")
  onCwChanged: shape("size")
  onChChanged: shape("size")
  // From the grid to the list everyone walks to the new place, and what was being looked at stays in sight.
  property int keepAt: -1
  onGridChanged: {
    var i = app.cursor >= 0 && inSight(app.cursor) ? app.cursor : span(roll.contentY, roll.contentY + roll.height)[0]
    Qt.callLater(function() { arrange(); if (i >= 0) { jump(spot(i)[1] - roll.height / 3) } lay("glide") })
  }
  function inSight(i) { var s = spot(i); return s[1] + ch > roll.contentY && s[1] < roll.contentY + roll.height }

  // They come one after the other, from below or from the side the person went to.
  property real side: 0
  readonly property bool settled: come.value >= 1
  function due(n) { if (come.value >= 1) return 1; n -= firstSeen; return n > 48 ? Math.min(1, come.value * 1.6) : Math.max(0, Math.min(1, come.value * 3.2 - Math.max(0, n) * (grid ? 0.045 : 0.05))) }
  Spring { id: come; target: 1; value: 1; kind: Pace.drift; rest: 0.002 }

  // ---- going up and down
  function bound(y) { return Math.max(0, Math.min(Math.max(0, total - roll.height), y)) }
  // Where it is going, or where it is.
  function goal() { return wheel.spring.running ? wheel.spring.target : roll.contentY }
  function to(y) { wheel.to(bound(y)) }
  function jump(y) { wheel.spring.running = false; roll.contentY = bound(y) }
  // The folder became shorter than where one was.
  function settle() { var y = goal(); if (y > bound(y)) to(y) }
  readonly property alias contentY: roll.contentY
  // Brings one into sight, whole.
  function reveal(i, now) { if (i < 0 || i >= items.length || !secs.length) return; var y = spot(i)[1], top = y - 6, low = y + ch + 6 - roll.height, t = goal(), head = parts.length && secs[sec(i)].top === y ? 36 : 0; if (top - head < t) t = top - head; else if (low > t) t = low; else return; if (now) jump(t); else to(t) }

  Flickable {
    id: roll
    anchors.fill: parent; anchors.topMargin: view.grid ? 0 : 30
    contentWidth: width; contentHeight: Math.max(height, view.total); clip: true; interactive: false
    onContentYChanged: view.lay("scroll")
    onHeightChanged: view.shape("size")
    Reel { id: wheel; flick: roll; step: 130 }
    C.ScrollBar.vertical: Rail {}

    Item {
      id: page_
      width: roll.width; height: roll.contentHeight
      WheelHandler { acceptedModifiers: Qt.ControlModifier; acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad; onWheel: function(w) { if (w.angleDelta.y) view.app.enlarge(w.angleDelta.y > 0 ? 1 : -1) } }
      // The empty part: lets go of what was chosen, and a rectangle pulled from it chooses what it touches.
      MouseArea {
        id: ground
        property point from
        property point last
        property var had: ({})
        anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton; z: -2
        onPressed: function(m) { view.grab(); from = Qt.point(m.x, m.y); had = m.modifiers & (Qt.ControlModifier | Qt.ShiftModifier) ? view.app.chosen : ({}); if (!(m.modifiers & (Qt.ControlModifier | Qt.ShiftModifier))) view.app.chosen = ({}); if (m.button === Qt.RightButton) { var p = mapToItem(null, m.x, m.y); view.app.finger = this; view.asked(p.x, p.y, -1) } }
        onPositionChanged: function(m) { if (!(pressedButtons & Qt.LeftButton)) return; last = Qt.point(m.x, m.y); if (view.pulling || Math.hypot(m.x - from.x, m.y - from.y) > 5) { view.pulling = true; sweep() } }
        onReleased: view.pulling = false
        onCanceled: view.pulling = false
        onDoubleClicked: function(m) { if (m.button === Qt.LeftButton) view.app.goUp() }
        function sweep() {
          var x = Math.max(2, Math.min(width - 2, last.x)), y = Math.max(0, Math.min(height, last.y)), a = Math.min(from.x, x), b = Math.max(from.x, x), t = Math.min(from.y, y), l = Math.max(from.y, y)
          band.area = Qt.rect(a, t, b - a, l - t)
          var c = Object.assign({}, had), r = view.span(t, l), pad = view.grid ? 10 : 0
          if (r[0] >= 0) for (var i = r[0]; i <= r[1]; i++) { var s = view.spot(i); if (s[0] + pad < b && s[0] + view.cw - pad > a && s[1] + pad / 2 < l && s[1] + view.ch - pad / 2 > t) c[view.items[i].path] = true }
          view.app.sweep(c)
        }
      }
      Repeater {
        model: view.parts.length ? view.secs.length : 0
        Item {
          required property int index
          readonly property var s: view.secs[index] || { y: 0, n: 0, key: "" }
          x: view.edge + 6; y: s.y; width: view.width - x * 2; height: 36; visible: s.n > 0; opacity: Math.min(1, come.value * 2)
          Behavior on y { enabled: view.settled; NumberAnimation { duration: Pace.turn; easing.type: Easing.OutCubic } }
          Label { id: what; height: parent.height; text: view.app.groupName(parent.s.key); font.weight: Font.DemiBold; font.pixelSize: 13 }
          Label { x: what.implicitWidth + 9; height: parent.height; text: view.app.count(parent.s.n); font.pixelSize: 12; color: Look.faint }
          Rectangle { x: what.implicitWidth + 50; width: Math.max(0, parent.width - x); anchors.verticalCenter: parent.verticalCenter; height: 1; color: Look.line }
        }
      }
      Rectangle {
        id: band
        property rect area: Qt.rect(0, 0, 0, 0)
        x: area.x; y: area.y; width: area.width; height: area.height; z: 5; radius: Math.min(10, width / 2, height / 2)
        opacity: view.pulling ? 1 : 0; visible: opacity > 0
        Behavior on opacity { id: veil; NumberAnimation { duration: veil.targetValue > 0 ? Pace.lit : Pace.fade } }
        color: Qt.alpha(Look.accent, 0.18); border.width: 1; border.color: Look.accent
      }
      // The name being written, over the card it belongs to.
      Loader {
        id: pen
        readonly property int at: view.app.renaming === "" ? -1 : view.index[view.app.renaming] === undefined ? -1 : view.index[view.app.renaming]
        readonly property var s: at >= 0 && view.secs.length ? view.spot(at) : [0, 0]
        active: at >= 0; z: 6
        x: view.grid ? s[0] + 4 : s[0] + 38; y: view.grid ? s[1] + view.zoom + 13 : s[1] + 3; width: view.grid ? view.cw - 8 : Math.max(180, view.cols[0].w - 50); height: 26
        sourceComponent: Rectangle {
          id: paper
          readonly property var entry: view.items[pen.at] || null
          property string path: ""
          // Another one in this folder already has it.
          readonly property bool taken: !!entry && write.text !== entry.name && view.items.some(function(e) { return e.name === write.text })
          readonly property bool bad: taken || write.text.trim() === "" || write.text.indexOf("/") >= 0 || write.text === "." || write.text === ".."
          radius: 8; color: Look.pale ? "#ffffff" : Commons.Color.background; border.width: 1.5; border.color: bad ? Look.crit : Look.accent
          transform: Translate { x: no.value }
          Spring { id: no; kind: Pace.shake; rest: 0.05; function shake() { velocity = 420; running = true } }
          TextInput {
            id: write
            anchors.fill: parent; anchors.leftMargin: 7; anchors.rightMargin: 7; clip: true
            color: Look.text; selectionColor: Look.accent; selectedTextColor: Look.accentText; font.family: Look.font; font.pixelSize: view.grid ? 12 : 13
            horizontalAlignment: view.grid && contentWidth < width ? TextInput.AlignHCenter : TextInput.AlignLeft; verticalAlignment: TextInput.AlignVCenter
            Component.onCompleted: { paper.path = view.app.renaming; text = paper.entry.name; forceActiveFocus(); var d = paper.entry.dir ? -1 : /\.tar\.\w+$/.test(text) ? text.lastIndexOf(".tar.") : text.lastIndexOf("."); if (d > 0) select(0, d); else selectAll() }
            EditMenu { anchors.fill: parent; edit: write }
            // Taken here whole: a field lets Enter go on, and the window would open the file.
            Keys.onReturnPressed: commit()
            Keys.onEnterPressed: commit()
            function commit() { if (paper.bad) no.shake(); else done(true) }
            function done(keep) { var p = paper.path, n = text, old = paper.entry; if (view.app.renaming !== p) return; view.app.renaming = ""; view.grab(); if (keep && !paper.bad && old && n !== old.name) view.app.rename(p, n) }
            Keys.onEscapePressed: done(false)
            // Tab goes on to the name of the next one.
            Keys.onTabPressed: { var i = pen.at; if (paper.bad) { no.shake(); return } var next = view.items[i + 1]; done(true); if (next) view.app.renameNext(next.path) }
            onActiveFocusChanged: if (!activeFocus && !view.app.menuUp) done(true)
          }
          Label { visible: paper.taken; y: parent.height + 4; x: 2; text: view.app.t("fm.taken"); font.pixelSize: 11; color: Look.crit; style: Text.Outline; styleColor: Look.solid }
        }
      }
    }
  }
  property bool pulling: false
  // Pulled past the edge, the folder follows.
  Timer {
    interval: 16; repeat: true
    readonly property real spotY: ground.last.y - roll.contentY
    readonly property real push: spotY < 24 ? spotY - 24 : spotY > roll.height - 24 ? spotY - roll.height + 24 : 0
    running: view.pulling && push !== 0
    onTriggered: { var d = view.bound(roll.contentY + Math.max(-26, Math.min(26, push * 0.4))) - roll.contentY; if (!d) return; ground.last = Qt.point(ground.last.x, ground.last.y + d); view.jump(roll.contentY + d); ground.sweep() }
  }

  // ---- the titles of the columns
  Item {
    id: heads
    visible: !view.grid
    x: view.edge; width: parent.width - view.edge * 2; height: 30
    Repeater {
      model: view.cols.length
      Item {
        id: head
        required property int index
        readonly property var col: view.cols[index] || { id: "", x: 0, w: 0 }
        readonly property bool on: view.app.sort === (col.id === "name" ? "name" : col.id === "time" ? "date" : col.id === "kind" ? "type" : col.id)
        x: col.x; width: col.w; height: 30
        Press {
          x: head.index ? -8 : 34; width: parent.width - x - (head.index ? 2 : 8); height: 26; y: 2; radius: 8; activeFocusOnTab: false; acceptedButtons: Qt.LeftButton | Qt.RightButton
          onClicked: function(m) { if (m.button === Qt.RightButton) { view.app.finger = finger; view.app.headMenu(mapToItem(null, m.x, m.y)) } else view.app.sortBy(head.col.id === "time" ? "date" : head.col.id === "kind" ? "type" : head.col.id) }
          Label {
            id: said
            x: head.col.id === "size" ? parent.width - width - 12 : 8; height: parent.height; width: Math.min(implicitWidth, parent.width - 28)
            text: view.app.t(head.col.id === "name" ? "sort.name" : "fm.col." + head.col.id); font.pixelSize: 11; font.weight: head.on ? Font.DemiBold : Font.Medium; color: head.on ? Look.text : Look.dim
          }
          Glyph { x: head.col.id === "size" ? said.x - 18 : said.x + said.width + 3; width: 14; height: parent.height; text: "󰅃"; font.pixelSize: 12; color: Look.dim; opacity: head.on ? 1 : 0; rotation: view.app.reversed !== (head.col.id === "time" || head.col.id === "size" || head.col.id === "gone") ? 180 : 0; Behavior on rotation { NumberAnimation { duration: Pace.still(180); easing.type: Easing.OutCubic } } Behavior on opacity { NumberAnimation { duration: Pace.tint } } }
        }
        // The line between two columns is pulled to change them.
        MouseArea {
          visible: head.index > 0; x: -14; width: 11; height: parent.height; cursorShape: Qt.SplitHCursor; hoverEnabled: true; preventStealing: true
          property real from: 0
          property real was: 0
          onPressed: function(m) { from = mapToItem(heads, m.x, 0).x; was = head.col.w }
          onPositionChanged: function(m) { if (pressed) view.app.widen(head.col.id, Math.max(64, Math.min(420, was + from - mapToItem(heads, m.x, 0).x))) }
          onReleased: view.app.keepColumns()
          Rectangle { anchors.centerIn: parent; width: parent.containsMouse || parent.pressed ? 2 : 1; height: 14; radius: 1; color: parent.containsMouse || parent.pressed ? Look.accent : Look.line }
        }
      }
    }
    Rectangle { y: 29; x: -view.edge; width: view.width; height: 1; color: Look.line }
  }

  function faceOf(path) { var i = index[path]; if (i === undefined || !secs.length || !inSight(i)) return null; for (var n = 0; n < cards.length; n++) if (cards[n].entry && cards[n].entry.path === path) return cards[n].face; return null }

  // ---- carrying files away
  property bool carried: false
  Item {
    id: load
    property int sent: 0
    Drag.dragType: Drag.Automatic
    Drag.supportedActions: Qt.CopyAction | Qt.MoveAction
    Drag.proposedAction: Qt.CopyAction
    Drag.hotSpot: Qt.point(40, 44)
    Drag.onDragFinished: { Drag.active = false; view.carried = false; view.app.carrying = [] }
    Drag.mimeData: { var l = view.app.carrying.map(view.app.uri).join("\r\n"); return { "text/uri-list": l, "text/plain": view.app.carrying.join("\n"), "application/x-skerry-files": "1" } }
  }
  function lift(hand) {
    app.carrying = app.paths.slice()
    ghost.list = items.filter(function(e) { return app.chosen[e.path] }).slice(0, 3)
    Qt.callLater(function() { ghost.grabToImage(function(r) { if (!hand.pressed) { app.carrying = []; return } load.Drag.imageSource = r.url; view.carried = true; load.Drag.active = true }, Qt.size(ghost.width, ghost.height)) })
  }
  // What goes with the pointer: up to three of them, and how many there are.
  Item {
    id: ghost
    property var list: []
    x: -4000; width: 190; height: 92
    Repeater {
      model: ghost.list.length
      FileFace { required property int index; readonly property int back: ghost.list.length - 1 - index; x: 8 + back * 7; y: 8 + back * 4; width: 64; height: 64; rotation: back * 5; opacity: 1 - back * 0.22; pixels: 96; entry: ghost.list[back] || null; home: view.app.home }
    }
    Rectangle { visible: view.app.carrying.length > 1; x: 58; y: 2; width: Math.max(22, many.implicitWidth + 12); height: 22; radius: 11; color: Look.accent; Label { id: many; anchors.centerIn: parent; text: view.app.count(view.app.carrying.length); font.pixelSize: 12; font.weight: Font.DemiBold; color: Look.accentText } }
    Rectangle { visible: view.app.carrying.length === 1; x: 78; y: 30; width: Math.min(108, one.implicitWidth + 18); height: 24; radius: 12; color: Look.solid; border.width: 1; border.color: Look.line; Label { id: one; x: 9; height: parent.height; width: parent.width - 18; elide: Text.ElideMiddle; font.pixelSize: 11; text: ghost.list[0] ? ghost.list[0].name : "" } }
  }

  // ---- and what comes down here
  property string target: ""
  DropArea {
    id: drop
    anchors.fill: roll; keys: ["text/uri-list"]; enabled: !view.app.sheetUp
    property real py: 0
    function look(d) {
      py = d.y
      var i = view.indexAt(d.x, d.y + roll.contentY), e = i >= 0 ? view.items[i] : null, p = e && e.dir && !(view.app.carrying.indexOf(e.path) >= 0) && !view.app.inTrash ? e.path : ""
      if (p !== view.target) { view.target = p; stay.stop(); if (p) stay.start() }
      view.app.aim(p || view.app.path, d)
    }
    onEntered: function(d) { look(d) }
    onPositionChanged: function(d) { look(d) }
    onExited: clear()
    onDropped: function(d) { var t = view.target || view.app.path; clear(); view.app.land(d, t) }
    function clear() { view.target = ""; stay.stop(); view.app.aim("", null) }
  }
  // A folder one waits over opens, and the files can go deeper.
  Timer { id: stay; interval: 850; onTriggered: if (view.target) { var p = view.target; view.target = ""; view.app.go(p) } }
  Timer {
    interval: 16; repeat: true; running: drop.containsDrag && (drop.py < 34 || drop.py > drop.height - 34)
    onTriggered: view.jump(roll.contentY + (drop.py < 34 ? (drop.py - 34) * 0.4 : (drop.py - drop.height + 34) * 0.4))
  }
}
