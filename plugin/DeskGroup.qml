import QtQuick
import Quickshell
import Quickshell.Wayland
import "."

// One group of gadgets. Its cards are kept from the corner it grows from, so that nothing moves when the window takes another size.
PanelWindow {
  id: win
  required property var desk
  property string group: "tl"
  readonly property bool low: group[0] === "b"
  readonly property string side: group[1]
  readonly property point corner: desk.anchor(group)
  readonly property rect hull: desk.plan.sets[group] || Qt.rect(corner.x, corner.y, 0, 0)
  readonly property real pad: 20
  screen: desk.screen
  visible: desk.shown
  color: "transparent"
  exclusionMode: ExclusionMode.Ignore
  anchors { top: !win.low; bottom: win.low; left: win.side === "l"; right: win.side === "r" }
  margins { left: win.side === "l" ? win.corner.x - win.pad : 0; right: win.side === "r" ? desk.wide - win.corner.x - win.pad : 0; top: win.low ? 0 : win.corner.y - win.pad; bottom: win.low ? desk.tall - win.corner.y - win.pad : 0 }
  // In steps: every new size is a new set of buffers, and a card that grows would ask for one on each frame.
  // It does not shrink while one of its cards is in the hand, because the hand is followed from here.
  readonly property real needW: Math.max(desk.broad, hull.width) + pad * 2 + 24
  readonly property real needH: Math.min(desk.tall - desk.top, Math.ceil((Math.max(hull.height, low ? corner.y - hull.y : 0) + 72) / 160) * 160)
  property size held: Qt.size(0, 0)
  readonly property string carried: desk.carried
  onCarriedChanged: held = carried ? Qt.size(needW, needH) : Qt.size(0, 0)
  implicitWidth: Math.max(needW, held.width); implicitHeight: Math.max(needH, held.height)
  readonly property point origin: Qt.point(side === "l" ? margins.left : side === "r" ? desk.wide - margins.right - width : Math.round((desk.wide - width) / 2), low ? desk.tall - margins.bottom - height : margins.top)
  WlrLayershell.namespace: "skerry-desk"
  WlrLayershell.layer: WlrLayer.Bottom
  // Only while something is being written on a gadget, or while the keyboard goes along them; it is taken at once and then only kept.
  property bool typing: false
  WlrLayershell.keyboardFocus: !typing ? WlrKeyboardFocus.None : primed.done ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
  Timer { id: primed; property bool done: false; interval: 140; onTriggered: done = true }
  function keys() { primed.done = false; typing = true; primed.restart() }
  // The keyboard comes in from the group before, or from the one after.
  property int due: 0
  function enter(by) { keys(); due = by; if (awake) arrive() }
  readonly property bool awake: all.Window.active
  readonly property Item keen: all.Window.activeFocusItem
  // What the keyboard meets first coming from that side; nothing, when none of its cards has anything to touch.
  function first(by) { var i = (by > 0 ? head : tail).nextItemInFocusChain(by > 0); return i && i !== head && i !== tail && within(i) ? i : null }
  function arrive() { var i = first(due); due = 0; if (i) i.forceActiveFocus(Qt.TabFocusReason); else rest() }
  function rest() { due = 0; typing = false; all.forceActiveFocus() }
  function within(i) { for (; i; i = i.parent) if (i === all) return true; return false }
  onAwakeChanged: if (awake) { if (due) arrive() } else if (primed.done) rest()
  // Nothing of it has the keyboard any more: it goes back to whoever had it.
  onKeenChanged: if (typing && awake && !due) Qt.callLater(function() { if (!win.due && (!win.keen || win.keen === all || !win.within(win.keen))) win.typing = false })
  Component.onCompleted: desk.halls[group] = win
  Component.onDestruction: if (desk.halls[group] === win) delete desk.halls[group]
  // Only the cards themselves: what lies between them is the desktop, for the rectangle and for its menu.
  property list<Region> patches
  function patched() { var l = []; for (var i = 0; i < deck.count; i++) { var c = deck.itemAt(i); if (c) l.push(c.patch) } patches = l }
  // What a field shows over the cards.
  property Item over: null
  mask: Region { item: win.over; regions: win.patches }
  // A moment later: what a card shows while it is seen changes how tall it is, and that is what this comes from.
  property bool bare: false
  onClearChanged: settles.restart()
  Timer { id: settles; interval: 30; running: true; onTriggered: win.bare = win.clear }
  readonly property bool clear: { var s = desk.plan.spots.assistant; return desk.bare(s && desk.groupOf("assistant") === group ? s : hull) }

  Tips {}

  // The last row and column stay empty. While the window grows, the picture it still has is drawn in the new size with its
  // edge repeated, and a card cut by that edge would run down the screen in stripes.
  Item { id: port; width: win.width - 1; height: win.height - 1; clip: true }
  Item {
    id: all
    parent: port
    x: win.side === "l" ? win.pad : win.side === "r" ? win.width - win.pad : Math.round(win.width / 2)
    y: win.low ? win.height - win.pad : win.pad
    Keys.onEscapePressed: win.rest()
    // At either end the keyboard goes on to the next group.
    Item { id: head; activeFocusOnTab: true; onActiveFocusChanged: if (activeFocus) win.desk.hop(win, -1) }
    Repeater {
      id: deck
      onItemAdded: Qt.callLater(win.patched); onItemRemoved: Qt.callLater(win.patched)
      model: ScriptModel { values: Gadgets.list.filter(function(id) { return win.desk.groupOf(id, Look.prefs.places || ({})) === win.group }) }
      Slab {
        id: card
        required property string modelData
        required property int index
        readonly property string id_: modelData
        readonly property var kind: Gadgets.of(modelData)
        readonly property Region patch: Region { item: card.shown ? card : null }
        readonly property bool wide: kind.wide
        readonly property var in_: body_.item
        readonly property bool shown: in_ !== null && in_.shown !== false
        readonly property var offers: in_ && in_.offers ? in_.offers : []
        readonly property real goal: in_ ? in_.implicitHeight : 158
        readonly property var spot: win.desk.plan.spots[modelData] || Qt.rect(win.corner.x, win.corner.y, 0, 0)
        // Where it is on the screen, whatever moves it.
        readonly property real px: lifted ? win.desk.hand.x : spot.x + sx.value
        readonly property real py: lifted ? win.desk.hand.y : spot.y + sy.value
        readonly property bool mine: win.desk.carried === modelData
        function slide(fx, fy) { if (Math.abs(fx - spot.x) < 0.5 && Math.abs(fy - spot.y) < 0.5) return; sx.jump(fx - spot.x); sy.jump(fy - spot.y); sx.running = true; sy.running = true }
        // To another column, because one above it opened or folded: it travels there.
        property var lain: null
        onSpotChanged: { if (lain && win.desk.cards[modelData] === card && Math.abs(spot.x - lain.x) > 1 && !lifted && !mine) slide(lain.x + sx.value, lain.y + sy.value); lain = spot }
        Spring { id: sx; target: 0; kind: Pace.open; rest: 0.2 }
        Spring { id: sy; target: 0; kind: Pace.open; rest: 0.2 }
        Spring { id: tall; target: card.goal; kind: Pace.open; rest: 0.2 }
        Component.onCompleted: win.desk.enlist(modelData, card)
        Component.onDestruction: win.desk.strike(modelData, card)
        leads: shown && (modelData === "assistant" || in_ !== null && !!(in_.pressed || in_.panel || in_.run))
        Keys.onMenuPressed: Store.deskAsked(win.desk.screenName, px + width / 2, py + height / 2)
        order: index; visible: shown; z: lifted ? 5 : 0
        there: win.desk.settling && mine; unseen: win.desk.flying && mine
        width: wide ? win.desk.broad : win.desk.unit; height: tall.value
        x: px - win.corner.x; y: py - win.corner.y
        held: modelData === "assistant" ? Services.talking && Store.seated === card : Store.visiting === card
        onNear: if (in_ && in_.panel) Store.nearing(in_.panel); else if (modelData === "assistant") Store.nearing("assistant")
        onClicked: {
          if (modelData === "assistant") Store.talk(card)
          else if (in_ && in_.pressed) in_.pressed()
          else if (in_ && in_.panel) win.desk.ask(in_.panel, card)
          else if (in_ && in_.run) Store.run("uwsm-app -- $HOME/.local/bin/" + in_.run)
        }
        onLiftedChanged: if (lifted) win.desk.lift(card)
        onPulledTo: function(x, y) { win.desk.carry(Math.max(4, Math.min(win.desk.wide - width - 4, x + win.corner.x)), Math.max(4, Math.min(win.desk.tall - height - 4, y + win.corner.y))) }
        onPutDown: win.desk.put()
        Loader {
          id: body_
          anchors.fill: parent
          source: card.kind.file
          onLoaded: { tall.jump(item.implicitHeight); if (item.seen !== undefined) item.seen = Qt.binding(function() { return win.bare }); if (card.kind.link) item.link = card.kind.link; if (card.kind.board) item.board = card.kind.board; if (card.modelData === "assistant") item.held = Qt.binding(function() { return card.held }) }
        }
        Connections { target: card.in_; ignoreUnknownSignals: true; function onWanted() { Store.talk(card) } function onWantsKeys() { win.keys() } }
      }
    }
    Item { id: tail; activeFocusOnTab: true; onActiveFocusChanged: if (activeFocus) win.desk.hop(win, 1) }
  }
}
