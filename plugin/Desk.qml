import QtQuick
import Quickshell
import Quickshell.Hyprland
import "."

// The gadgets lying on the wallpaper, under every window: the ones the person chose, in groups at the edges of the screen.
// Dragging one shows where the groups are and where it would lie, and the others make room for it.
Scope {
  id: desk
  required property var screen
  property string screenName: ""
  readonly property var whole: desk
  // One monitor is enough: the one of the first workspace, or the first there is.
  readonly property bool here: Store.homeScreen === screenName
  readonly property bool shown: here && Look.prefs.desk !== false
  readonly property real unit: 158
  readonly property real gap: 14
  readonly property real broad: unit * 2 + gap
  readonly property real pitch: broad + gap
  readonly property real wide: screen ? screen.width : 1920
  readonly property real tall: screen ? screen.height : 1080

  // ---- the free part of the screen: 20 from each edge, or from what lies along it
  function kept(edge) { return Math.max(edge === "bottom" ? 0 : Store.docked(screen, edge), Store.edge !== edge || Look.prefs.hide ? 0 : edge === "top" || edge === "bottom" ? Store.band : Look.sideWidth + Look.sideMargin) }
  readonly property real left: 20 + kept("left")
  readonly property real right: wide - 20 - kept("right")
  readonly property real top: 20 + kept("top")
  readonly property var dock: { var s = screen ? Store.lands[screen.name] : null; return s && s.dock && s.dock.width > 0 ? s.dock : null }
  // Down to the edge where the dock is not.
  function ground(x) { return tall - kept("bottom") - (dock && (Store.docked(screen, "bottom") === 0 || x + broad + 24 < dock.x || x - 24 > dock.x + dock.width) ? 20 : 84) }

  // ---- the groups: top or bottom, and left, center or right
  readonly property var groups: ["tl", "tc", "tr", "bl", "bc", "br"]
  property var draft: null
  readonly property var list: draft ? draft.list : Gadgets.list
  readonly property var places: draft ? draft.places : Look.prefs.places || ({})
  function groupOf(id, places) { var g = (places || desk.places)[id]; return groups.indexOf(g) >= 0 ? g : "tl" }
  // The point each group grows from.
  function anchor(g) { return Qt.point(g[1] === "l" ? left : g[1] === "r" ? right : Math.round(wide / 2), g[0] === "t" ? top : ground(g[1] === "c" ? (wide - broad) / 2 : g[1] === "r" ? right - broad : left)) }

  // Every card there is, by name. Their sizes are read here and nowhere else.
  property var cards: ({})
  property int epoch: 0
  function enlist(id, card) { cards[id] = card; epoch++ }
  function strike(id, card) { if (cards[id] === card) { delete cards[id]; epoch++ } }
  readonly property var plan: { epoch; return arranged(list, places) }

  // Where each one lies on the screen: down a column, the small ones two by two, and on to the next column, further in, when
  // there is no more room. The groups at the bottom take what the ones above them left.
  function arranged(list, places) {
    var spots = {}, sets = {}, used = {}
    groups.forEach(function(g) {
      var side = g[1], below = g[0] === "b", mid = side === "c", most = mid ? Math.max(1, Math.floor((desk.wide - 2 * (desk.left + desk.pitch)) / desk.pitch)) : 99
      var cols = [], col = null, full = 0, half = null
      function place(n) { return side === "r" ? desk.right - desk.broad - n * desk.pitch : desk.left + n * desk.pitch }
      function room(n) { var x = mid ? (desk.wide - desk.broad) / 2 : place(n); return desk.ground(x) - desk.top - (below && used[side + n] || 0) }
      function next(need) { do { cols.push(col = { rows: [], low: 0 }); full = 0 } while (!mid && cols.length < 9 && room(cols.length - 1) < need) }
      list.forEach(function(id) {
        var c = desk.cards[id]
        if (!c || !c.shown || c.gone || desk.groupOf(id, places) !== g) return
        if (!c.wide && half) { half.pair = id; half = null; return }
        // By the size each one is going to, so that it is decided once and not on every frame of the way there.
        if (!col || full > 0 && full + c.goal > (mid && cols.length < most ? 200 : room(cols.length - 1))) next(c.goal)
        var row = { id: id, y: col.low, h: c.height, w: c.wide ? desk.broad : desk.unit }
        col.rows.push(row); if (!c.wide) half = row
        col.low += c.height + desk.gap; full += c.goal + desk.gap
      })
      var box = null, start = mid ? Math.round((desk.wide - cols.length * desk.pitch + desk.gap) / 2) : 0
      function lay(id, x, y, w, h) {
        spots[id] = Qt.rect(x, y, w, h)
        box = box ? [Math.min(box[0], x), Math.min(box[1], y), Math.max(box[2], x + w), Math.max(box[3], y + h)] : [x, y, x + w, y + h]
      }
      cols.forEach(function(k, n) {
        if (!k.rows.length) return
        var x = mid ? start + n * desk.pitch : place(n), y = below ? desk.ground(x) - k.low + desk.gap : desk.top
        if (!below) used[side + n] = k.low
        k.rows.forEach(function(r) {
          // A small one on its own keeps to the edge of its group, or to the middle.
          lay(r.id, x + (r.w < desk.broad && !r.pair ? (side === "r" ? desk.broad - r.w : mid ? (desk.broad - r.w) / 2 : 0) : 0), y + r.y, r.w, r.h)
          if (r.pair) lay(r.pair, x + desk.unit + desk.gap, y + r.y, desk.unit, desk.unit)
        })
      })
      sets[g] = box ? Qt.rect(box[0], box[1], box[2] - box[0], box[3] - box[1]) : null
    })
    return { spots: spots, sets: sets }
  }

  // Everybody glides from where they were to where they go.
  function glide(change) {
    var was = []
    for (var id in cards) { var c = cards[id]; if (!c.lifted) was.push([c, c.px, c.py]) }
    change()
    Qt.callLater(function() { was.forEach(function(w) { if (w[0] && w[0].slide) w[0].slide(w[1], w[2]) }) })
  }
  function drop(id) { var c = cards[id]; if (!c) return; glide(function() { c.gone = true }); leaving.id_ = id; leaving.restart() }
  Timer { id: leaving; property string id_: ""; interval: 260; onTriggered: Gadgets.drop(id_) }

  // ---- one in the hand
  property string carried: ""
  // The picture of it has taken over from the card, which waits unseen until it is put down.
  property bool flying: false
  property point hand: Qt.point(0, 0)
  property size load: Qt.size(0, 0)
  property url picture: ""
  property bool settling: false
  // Where it would lie in each group, for the indications.
  property var offers: ({})
  readonly property string aimed: carried ? groupOf(carried) : ""
  property real moved: 0
  function lift(card) {
    if (carried) return
    carried = card.id_; settling = false; picture = ""; flying = false
    load = Qt.size(card.width, card.height); hand = Qt.point(card.px, card.py)
    draft = { list: Gadgets.list.slice(), places: Object.assign({}, Look.prefs.places) }
    offer()
    card.grabToImage(function(r) { if (desk.carried === card.id_) { desk.shot = r; desk.picture = r.url } }, Qt.size(card.width * 2, card.height * 2))
  }
  property var shot: null
  // One that is not here yet, pulled out of the gallery: it is carried like the others, and is only put here when it is let go.
  property var guest: null
  // Where it goes back to when that is not a place of the desktop.
  property var refuge: null
  function adopt(kind, pic, x, y) {
    if (carried || !here) return false
    var id = kind.id, p = Object.assign({}, Look.prefs.places), asleep = Look.prefs.desk === false
    if (asleep) Look.choose("desk", true)
    guest = { id_: id, wide: kind.wide, goal: pic.height, width: pic.width, height: pic.height, px: x, py: y, shown: true, gone: false, asleep: asleep }
    cards[id] = guest; carried = id; settling = false; picture = ""; flying = false; moved = 0
    load = Qt.size(pic.width, pic.height); hand = Qt.point(x, y)
    glide(function() { desk.draft = { list: Gadgets.list.filter(function(i) { return i !== id }).concat([id]), places: p } })
    epoch++; offer()
    pic.grabToImage(function(r) { if (desk.carried === id) { desk.shot = r; desk.picture = r.url } }, Qt.size(pic.width * 2, pic.height * 2))
    return true
  }
  // Nothing happened: everyone back to where they were, and what is in the hand too.
  function giveBack() {
    if (!carried || settling) return
    var id = carried, c = cards[id], g = guest
    if (g) { refuge = Qt.rect(g.px, g.py, g.width, g.height); if (g.asleep) Look.choose("desk", false) }
    glide(function() { if (g) desk.strike(id, g); desk.draft = null })
    settling = true
    if (!g && c) c.letGo()
    if (!flying) { settle(); if (!g && c) c.slide(hand.x, hand.y) }
  }
  Connections { target: Store; function onEscaped() { desk.giveBack() } }
  function offer() {
    var o = {}
    groups.forEach(function(g) {
      var p = Object.assign({}, desk.places), l = desk.list; p[desk.carried] = g
      if (g !== desk.aimed) l = l.filter(function(i) { return i !== desk.carried }).concat([desk.carried])
      var a = desk.arranged(l, p), here = g === desk.aimed
      // Its own place is part of the outline only in the group it is going to.
      o[g] = { spot: a.spots[desk.carried], set: desk.list.some(function(i) { return i !== desk.carried && desk.plan.spots[i] && desk.groupOf(i) === g }) ? here ? a.sets[g] : desk.plan.sets[g] : null }
    })
    offers = o
  }
  function over(r, x, y) { return !!r && x >= r.x && y >= r.y && x < r.x + r.width && y < r.y + r.height }
  // How far a group is: from the middle of the nearest card of it, or of the place it offers.
  function far(g, x, y) {
    var spots = list.filter(function(i) { return i !== desk.carried && desk.groupOf(i) === g }).map(function(i) { return desk.plan.spots[i] })
    if (offers[g]) spots.push(offers[g].spot)
    return spots.reduce(function(m, r) { return r ? Math.min(m, Math.hypot(r.x + r.width / 2 - x, r.y + r.height / 2 - y)) : m }, 1e9)
  }
  Timer { id: again; interval: 170; onTriggered: if (desk.carried && !desk.settling) desk.carry(desk.hand.x, desk.hand.y) }
  function carry(x, y) {
    hand = Qt.point(x, y)
    var cx = x + load.width / 2, cy = y + load.height / 2, now = Date.now(), best = aimed, near = far(aimed, cx, cy) - 30
    // The others are still on their way: looked at again when they are there, even if the hand has stopped.
    if (now - moved < 160) { again.restart(); return }
    groups.forEach(function(g) { var d = desk.far(g, cx, cy); if (d < near) { near = d; best = g } })
    var l = list.slice(), from = l.indexOf(carried), to = -1
    if (best !== aimed) {
      // Into another group: in the place of the one under it, or after the last.
      var p = Object.assign({}, places); p[carried] = best; l.splice(from, 1)
      to = l.findIndex(function(i) { return desk.groupOf(i) === best && desk.over(desk.plan.spots[i], cx, cy) })
      l.splice(to < 0 ? l.length : to, 0, carried)
      moved = now; glide(function() { desk.draft = { list: l, places: p } }); offer(); return
    }
    to = l.findIndex(function(i) { return i !== desk.carried && desk.groupOf(i) === best && desk.over(desk.plan.spots[i], cx, cy) })
    if (to < 0) return
    l.splice(from, 1); l.splice(to, 0, carried)
    moved = now; glide(function() { desk.draft = { list: l, places: desk.places } }); offer()
  }
  function put() {
    if (!carried || settling) return
    var d = draft, id = carried
    settling = true
    if (guest && id === "assistant" && Look.prefs.deskAide === false) Look.choose("deskAide", true)
    if (d) Gadgets.settle(d.list, d.places)
    draft = null
    Knock.play("snap")
    if (!flying) { var c = cards[id]; settle(); if (c) c.slide(hand.x, hand.y) }
  }
  // The picture is where the card lies: one takes the place of the other.
  function settle() { carried = ""; flying = false; settling = false; picture = ""; shot = null; offers = ({}); guest = null; refuge = null }
  LazyLoader { active: desk.carried !== ""; component: DeskCarry { desk: whole } }

  // ---- the keyboard along the gadgets, from one group to the next
  property var halls: ({})
  function hop(from, by) {
    var l = groups.map(function(g) { return desk.halls[g] }).filter(function(h) { return h && h.first(by) })
    if (!shown || !l.length) return
    var n = from ? l.indexOf(from) + by : 0, to = l[(n + l.length) % l.length]
    if (from && to !== from) from.rest()
    to.enter(by)
  }
  Connections { target: Store; enabled: desk.here; function onPanelRequested(panel) { if (panel === "desk") desk.hop(null, 1) } }

  // ---- what the others ask of it
  // The panel comes out past the whole group, so that it does not lie over the card beside a small one.
  function ask(panel, card) {
    var s = plan.spots[card.id_], x = s ? s.x : card.px, inner = x + card.width / 2 > wide * 0.6
    Store.visit(panel, card, screenName, inner ? right - broad - Math.floor((right - x - 1) / pitch) * pitch : Math.max(x + card.width, groupOf(card.id_)[1] === "l" ? left + Math.floor((x - left) / pitch) * pitch + broad : 0))
  }
  // Which gadget is at a point of the screen, for the menu.
  function cardAt(px, py) {
    if (!shown) return null
    for (var id in cards) { var c = cards[id]; if (c.shown && px >= c.px && py >= c.py && px < c.px + c.width && py < c.py + c.height) return { id: id, offers: c.offers, drop: (function(i) { return function() { desk.drop(i) } })(id) } }
    return null
  }
  // Whether a gadget lies on a piece of the screen. The files only move when it was put down.
  property var resting: ({})
  onPlanChanged: if (!draft) resting = plan.spots
  function covers(px, py, w, h) {
    if (!shown) return false
    for (var id in resting) { var s = resting[id]; if (px < s.x + s.width && px + w > s.x && py < s.y + s.height && py + h > s.y) return true }
    return false
  }
  Component.onCompleted: Store.desks[screenName] = desk
  onScreenNameChanged: Store.desks[screenName] = desk

  // Whether the cards are in sight: no window of this workspace lies over the middle of them.
  readonly property var space: { var m = screen ? Hyprland.monitorFor(screen) : null; return m ? m.activeWorkspace : null }
  readonly property int crowd: space ? space.toplevels.values.length : 0
  function bare(r) {
    if (!shown) return false
    if (!crowd) return true
    var l = (screen ? screen.x : 0) + r.x, u = (screen ? screen.y : 0) + r.y
    return !space.toplevels.values.some(function(h) { var o = h.lastIpcObject; return !o || !o.at || o.at[0] < l + desk.broad - 40 && o.at[0] + o.size[0] > l + 40 && o.at[1] < u + 180 && o.at[1] + o.size[1] > u + 24 })
  }
  onSpaceChanged: looks.restart()
  onCrowdChanged: looks.restart()
  Timer { id: looks; interval: 350; onTriggered: if (desk.crowd) Hyprland.refreshToplevels() }
  // Nobody tells when a window is dragged away.
  Timer { interval: 6000; repeat: true; running: desk.shown && desk.crowd > 0; onTriggered: Hyprland.refreshToplevels() }

  // A group is a window of its own, as small as what is in it, and there is none for an empty one.
  Variants {
    model: desk.shown ? desk.groups.filter(function(g) { return Gadgets.list.some(function(id) { return desk.groupOf(id, Look.prefs.places || ({})) === g }) }) : []
    DeskGroup { required property string modelData; group: modelData; desk: whole }
  }
}
