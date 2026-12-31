import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "."

// The gadgets lying on the wallpaper, under every window: the ones the person chose, in the order they were put.
PanelWindow {
  id: desk
  property string screenName: ""
  // One monitor is enough: the one of the first workspace, or the first there is.
  readonly property bool here: Store.homeScreen === screenName
  readonly property real unit: 158
  readonly property real gap: 14
  readonly property real broad: unit * 2 + gap
  visible: here && Look.prefs.desk !== false
  color: "transparent"
  anchors { top: true; left: true }
  margins { top: 0; left: 0 }
  implicitWidth: plan.columns * (broad + gap) - gap + 64
  // In steps: every new size is a new set of buffers, and a card that grows would ask for one on each frame.
  implicitHeight: Math.min(floor + all.y, Math.ceil((plan.low + 72) / 160) * 160)
  exclusiveZone: 0
  readonly property point pushed: Look.prefs.hide ? Qt.point(0, 0) : Qt.point(Store.edge === "left" ? Look.sideWidth + Look.sideMargin : 0, Store.edge === "top" ? Store.band : 0)
  WlrLayershell.namespace: "skerry-desk"
  WlrLayershell.layer: WlrLayer.Bottom
  // Only while something is being written on a gadget; the keyboard is taken at once and then only kept.
  property bool typing: false
  WlrLayershell.keyboardFocus: !typing ? WlrKeyboardFocus.None : held.done ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
  Timer { id: held; property bool done: false; interval: 140; onTriggered: done = true }
  function keys() { held.done = false; typing = true; held.restart() }
  mask: Region { item: all }
  readonly property point origin: pushed

  // Whether the cards are in sight: no window of this workspace lies over the assistant's, or over the middle of them.
  readonly property var space: { var m = screen ? Hyprland.monitorFor(screen) : null; return m ? m.activeWorkspace : null }
  readonly property int crowd: space ? space.toplevels.values.length : 0
  readonly property var look: plan.spots.assistant || Qt.rect(0, unit + gap, broad, 200)
  readonly property bool bare: {
    if (!visible) return false
    if (!crowd) return true
    var l = (screen ? screen.x : 0) + pushed.x + all.x + look.x, u = (screen ? screen.y : 0) + pushed.y + all.y + look.y
    return !space.toplevels.values.some(function(h) { var o = h.lastIpcObject; return !o || !o.at || o.at[0] < l + broad - 40 && o.at[0] + o.size[0] > l + 40 && o.at[1] < u + 180 && o.at[1] + o.size[1] > u + 24 })
  }
  onSpaceChanged: looks.restart()
  onCrowdChanged: looks.restart()
  Timer { id: looks; interval: 350; onTriggered: if (desk.crowd) Hyprland.refreshToplevels() }
  // Nobody tells when a window is dragged away.
  Timer { interval: 6000; repeat: true; running: desk.visible && desk.crowd > 0; onTriggered: Hyprland.refreshToplevels() }
  // The panel comes out past the whole column, so that it does not lie over the card beside a small one.
  function ask(panel, card) { Store.visit(panel, card, screenName, pushed.x + all.x + (Math.floor(Math.max(0, card.x) / (broad + gap)) + 1) * (broad + gap) - gap) }

  // ---- where each one lies: down a column, the small ones two by two, and on to the next column when the screen ends
  readonly property var list: draft || Gadgets.list
  property var draft: null
  property int epoch: 0
  readonly property real floor: (screen ? screen.height : 1080) - pushed.y - all.y
  // Where the dock begins. A column that ends before it can go down to the edge of the screen.
  readonly property real shore: { var s = screen && Store.edge !== "bottom" ? Store.lands[screen.name] : null; return s && s.dock && s.dock.width > 0 ? s.dock.x - pushed.x - all.x : 0 }
  function room(col) { return floor - (col * (broad + gap) + broad + 24 < shore ? 20 : 84) }
  readonly property var plan: {
    epoch
    var spots = {}, col = 0, y = 0, full = 0, half = null, low = 0, all_ = {}
    for (var n = 0; n < cards.count; n++) { var k = cards.itemAt(n); if (k) all_[k.id_] = k }
    // By the list and not by the cards: when only the order changes, none of them comes or goes.
    for (var i = 0; i < list.length; i++) {
      var c = all_[list[i]]
      if (!c || !c.shown || c.gone) continue
      if (!c.wide && half) { spots[c.id_] = Qt.rect(half.x, half.y, unit, unit); half = null; continue }
      // Counted with everybody open, so that a card that opens moves the ones below it and never sends one to another column.
      if (y > 0 && full + c.most > room(col)) { col++; y = full = 0 }
      var x = col * (broad + gap)
      spots[c.id_] = Qt.rect(x, y, c.width, c.height)
      if (!c.wide) half = Qt.point(x + unit + gap, y)
      y += c.height + gap; full += Math.max(c.most, c.height) + gap; low = Math.max(low, y - gap)
    }
    return { spots: spots, columns: col + 1, low: low }
  }
  // Everybody glides from where they were to where they go.
  function glide(change) {
    var was = []
    for (var i = 0; i < cards.count; i++) { var c = cards.itemAt(i); if (c && !c.lifted) was.push([c, c.x, c.y]) }
    change()
    Qt.callLater(function() { was.forEach(function(w) { if (w[0] && w[0].slide) w[0].slide(w[1], w[2]) }) })
  }
  function drop(id) {
    for (var i = 0; i < cards.count; i++) { var c = cards.itemAt(i); if (c && c.id_ === id) { glide(function() { c.gone = true }); leaving.id_ = id; leaving.restart(); return } }
  }
  Timer { id: leaving; property string id_: ""; interval: 260; onTriggered: Gadgets.drop(id_) }
  // The lifted one takes the place of whoever is under it.
  property real moved: 0
  function over(card, x, y) {
    if (Date.now() - moved < 200) return
    for (var id in plan.spots) {
      var s = plan.spots[id]
      if (id === card.id_ || x < s.x || y < s.y || x > s.x + s.width || y > s.y + s.height) continue
      var from = list.indexOf(card.id_), to = list.indexOf(id); if (from < 0 || to < 0) return
      moved = Date.now()
      glide(function() { var l = desk.list.slice(); l.splice(from, 1); l.splice(to, 0, card.id_); desk.draft = l })
      return
    }
  }
  // Which gadget is at a point of the screen, for the menu.
  function cardAt(px, py) {
    if (!visible) return null
    var x = px - pushed.x - all.x, y = py - pushed.y - all.y
    for (var i = 0; i < cards.count; i++) { var c = cards.itemAt(i); if (c && c.shown && x >= c.x && y >= c.y && x < c.x + c.width && y < c.y + c.height) return { id: c.id_, offers: c.offers, drop: function() { desk.drop(c.id_) } } }
    return null
  }
  // Whether a gadget lies on a piece of the screen.
  function covers(px, py, w, h) {
    if (!visible) return false
    var x = px - pushed.x - all.x, y = py - pushed.y - all.y
    for (var id in plan.spots) { var s = plan.spots[id]; if (x < s.x + s.width && x + w > s.x && y < s.y + s.height && y + h > s.y) return true }
    return false
  }
  Component.onCompleted: Store.desks[screenName] = desk
  onScreenNameChanged: Store.desks[screenName] = desk

  Item {
    id: all
    x: 20; y: 20; width: desk.plan.columns * (desk.broad + desk.gap) - desk.gap; height: desk.plan.low
    Repeater {
      id: cards
      model: ScriptModel { values: desk.list }
      onItemAdded: desk.epoch++
      onItemRemoved: desk.epoch++
      Slab {
        id: card
        required property string modelData
        required property int index
        readonly property string id_: modelData
        readonly property var kind: Gadgets.of(modelData)
        readonly property bool wide: kind.wide
        readonly property var in_: body_.item
        readonly property bool shown: in_ !== null && in_.shown !== false
        readonly property var offers: in_ && in_.offers ? in_.offers : []
        // The most it can grow to, so that a card that opens never sends the others to another column.
        readonly property real most: Math.max(kind.most || 0, height)
        readonly property var spot: desk.plan.spots[modelData] || Qt.rect(0, 0, 0, 0)
        property point pull
        function slide(fx, fy) { if (Math.abs(fx - spot.x) < 0.5 && Math.abs(fy - spot.y) < 0.5) return; sx.jump(fx - spot.x); sy.jump(fy - spot.y); sx.running = true; sy.running = true }
        Spring { id: sx; target: 0; frequency: 19; damping: 0.8; rest: 0.2 }
        Spring { id: sy; target: 0; frequency: 19; damping: 0.8; rest: 0.2 }
        Spring { id: tall; target: card.in_ ? card.in_.implicitHeight : 158; frequency: 15; damping: 0.82; rest: 0.2 }
        order: index; visible: shown; z: lifted ? 5 : 0
        width: wide ? desk.broad : desk.unit; height: tall.value
        x: lifted ? pull.x : spot.x + sx.value; y: lifted ? pull.y : spot.y + sy.value
        held: modelData === "assistant" ? Services.talking && Store.seated === card : Store.visiting === card
        onNear: if (in_ && in_.panel) Store.nearing(in_.panel); else if (modelData === "assistant") Store.nearing("assistant")
        onClicked: {
          if (modelData === "assistant") Store.talk(card)
          else if (in_ && in_.pressed) in_.pressed()
          else if (in_ && in_.panel) desk.ask(in_.panel, card)
          else if (in_ && in_.run) Store.run("uwsm-app -- $HOME/.local/bin/" + in_.run)
        }
        onLiftedChanged: if (lifted) pull = Qt.point(spot.x, spot.y)
        onPulledTo: function(px, py) { pull = Qt.point(Math.max(-6, Math.min(all.width - width + 6, px)), Math.max(-6, Math.min(all.height - height + 6, py))); desk.over(card, pull.x + width / 2, pull.y + height / 2) }
        onPutDown: { slide(pull.x, pull.y); if (desk.draft) { var l = desk.draft; Gadgets.arrange(l); desk.draft = null } }
        Loader {
          id: body_
          anchors.fill: parent
          source: card.kind.file
          onLoaded: { tall.jump(item.implicitHeight); if (item.seen !== undefined) item.seen = Qt.binding(function() { return desk.bare }); if (card.kind.link) item.link = card.kind.link; if (card.modelData === "assistant") item.held = Qt.binding(function() { return card.held }) }
        }
        Connections { target: card.in_; ignoreUnknownSignals: true; function onWanted() { Store.talk(card) } function onWantsKeys() { desk.keys() } function onTypingChanged() { if (!card.in_.typing) desk.typing = false } }
      }
    }
  }
}
