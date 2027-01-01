import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import "."

// A panel that comes out of what was clicked and goes back into it. The whole
// piece grows from one point, contents and all, so nothing is ever cut.
PanelWindow {
  id: sheet

  required property Item anchorItem
  // What was clicked, when it is only a part of the island.
  property Item seed: null
  property var bar: null
  property bool open: false
  property bool modal: true
  // No card behind the blocks: each one is its own piece of glass.
  property bool loose: false
  // Where the island lives when it is not in the bottom bar: left, right, top, bottom.
  property string edge: ""
  property real panelWidth: 400
  property real panelHeight: 400
  property Item focusItem: null
  property bool primed: false
  property real margin: 10
  // How much light goes into the glass with the touch that opens it, and whether some of it stays.
  property real air: 0.42
  property bool airStays: false
  default property alias body: holder.data
  signal dismissed()

  readonly property string dock: bar ? bar.position : "bottom"
  readonly property bool atBottom: dock !== "top"
  // The edge what was clicked lives on, when it is not a bar lying down.
  property bool inner: false
  readonly property string side: guest ? (inner ? "right" : "left") : edge || (dock === "left" || dock === "right" ? dock : "")
  readonly property real barHeight: bar && (dock === "top" || dock === "bottom") ? bar.barSize : 0
  readonly property real strip: edge === "top" || edge === "bottom" ? (edge === "top" ? Store.band : Look.islandHeight + Look.sideMargin) : 0
  readonly property real roomHeight: (screen ? screen.height : 1080) - barHeight - strip - margin * 2
  readonly property real t: grow.value
  readonly property bool hovered: hover.hovered
  readonly property real size: 0.14 + 0.86 * t
  readonly property bool moving: grow.running || mist.running || wave < 1
  property rect from: Qt.rect(0, 0, 100, 38)
  property point heart: Qt.point(0, 0)
  // The point that stays still: the edge of the panel nearest to what was clicked.
  readonly property point pivot: Qt.point(Math.max(to.x - 6, Math.min(to.x + to.width + 6, heart.x)), Math.max(to.y - 6, Math.min(to.y + to.height + 6, heart.y)))
  readonly property rect to: {
    var w = panelWidth, h = Math.min(panelHeight, roomHeight)
    if (side === "left" || side === "right") {
      var top = Math.max(margin + (guest ? strip : 0), Math.min(from.y + from.height / 2 - h / 2, height - barHeight - margin / 2 - h))
      return Qt.rect(Math.round(side === "right" ? (guest ? Math.min(from.x, Store.shore) : from.x) - margin - w : (guest ? Math.max(from.x + from.width, Store.shore) : from.x + from.width) + margin), Math.round(top), w, h)
    }
    var x = Math.max(margin, Math.min(from.x + from.width / 2 - w / 2, width - w - margin))
    if (edge) return Qt.rect(Math.round(x), Math.round(edge === "top" ? from.y + from.height + margin : from.y - margin - h), w, h)
    return Qt.rect(Math.round(x), Math.round(atBottom ? height - barHeight - margin / 2 - h : barHeight + margin / 2), w, h)
  }

  // The card of the desktop it was asked from. It comes out beside it.
  property Item guest: null
  function place() {
    guest = Store.inviting; Store.inviting = null
    if (guest) {
      var g = Store.rectOf(guest)
      if (g.width > 0) { Store.visiting = guest; inner = g.x + g.width / 2 > (screen ? screen.width : width) * 0.6; from = g; heart = Qt.point(g.x + g.width / 2, g.y + g.height / 2); return }
      guest = null
    }
    if (!anchorItem || !anchorItem.QsWindow.window) return
    var p = spot(anchorItem, 0, 0), part = seed && seed.width > 0 ? seed : anchorItem
    from = Qt.rect(p.x, p.y, anchorItem.width, anchorItem.height)
    heart = spot(part, part.width / 2, part.height / 2)
  }
  // Where a point of something in the bar is on the screen, which this window covers from corner to corner.
  function spot(item, x, y) {
    var win = item.QsWindow.window, p = item.mapToItem(win.contentItem, x, y)
    var tall = screen ? screen.height : height, wide = screen ? screen.width : width
    // The island beside the dock keeps clear of it; the dock's own window is flush with the screen.
    var kept = function(where) { return edge && !Look.prefs.hide && dock === where && bar ? bar.barSize : 0 }
    return Qt.point(p.x + (side === "right" ? wide - kept("right") - win.width : kept("left")), p.y + (side === "bottom" || !side && atBottom ? tall - kept("bottom") - win.height : kept("top")))
  }
  // The press that opened it is still down, and goes on to what is in here. A window that asks for the keyboard is handed
  // the pointer too, and every button is let go for it: that would cut the gesture in two, so it waits for the button.
  property bool held: false
  onHeldChanged: if (!held && open) { primed = false; prime.restart() }
  // 0 to 1 for the piece number n: they arrive one after the other, and leave together with the panel.
  property real wave: 1
  // A menu is asked for all day: the same arrival, in less time.
  property bool brisk: false
  readonly property real span: brisk ? 180 : 300
  function due(n) { var x = Math.max(0, Math.min(1, (wave * span - n * (brisk ? 11 : 21)) / (brisk ? 90 : 180))); return 1 - Math.pow(1 - x, 3) }
  NumberAnimation { id: waving; target: sheet; property: "wave"; from: 0; to: 1; duration: sheet.span / Look.prefs.speed }
  // Columns whose blocks rise into place one after the other.
  property list<Item> cascades
  Component { id: riser; Translate { property int n: 0; y: (1 - sheet.due(n)) * 16 } }
  Component.onCompleted: {
    for (var c = 0; c < cascades.length; c++) for (var i = 0; i < cascades[c].children.length; i++) (function(item, n) {
      item.transform = [riser.createObject(item, { n: n })]
      item.opacity = Qt.binding(function() { return sheet.due(n) })
    })(cascades[c].children[i], i + c)
  }

  // The first frame of a new window is slow; the movement waits for it instead of starting halfway.
  property bool away: false
  function go() { away = true; if (!loose && !brisk) breath.puff(); if (Style.reduceMotion) wave = 1; else waving.restart() }
  FrameAnimation {
    property int seen: 0
    running: sheet.open && !sheet.away
    onRunningChanged: seen = 0
    onTriggered: if (++seen > 14 || sheet.backingWindowVisible) sheet.go()
  }

  onOpenChanged: {
    if (open) {
      place()
      if (grow.value > 0.01) away = true
      else { wave = 0; if (Style.reduceMotion) go() }
      primed = false
      prime.restart()
      fresh.restart()
      if (focusItem) Qt.callLater(function() { if (sheet.open && sheet.focusItem) sheet.focusItem.forceActiveFocus() })
    } else { away = false; if (guest && Store.visiting === guest) Store.visiting = null }
  }

  screen: anchorItem && anchorItem.QsWindow.window ? anchorItem.QsWindow.window.screen : null
  visible: open || grow.value > 0.01
  color: "transparent"
  exclusionMode: ExclusionMode.Ignore
  anchors { top: true; bottom: true; left: true; right: true }
  WlrLayershell.namespace: "skerry"
  WlrLayershell.layer: WlrLayer.Overlay
  // Exclusive only long enough to take the keyboard; held, it would also
  // keep the pointer from every other monitor.
  WlrLayershell.keyboardFocus: !open || !modal || held ? WlrKeyboardFocus.None : primed ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
  readonly property var spots: { var s = screen ? Store.lands[screen.name] : null; return ["dock", "side", "middle"].map(function(n) { return s && s[n] || Qt.rect(0, 0, 0, 0) }) }
  component Hole: Region { property rect box; intersection: Intersection.Subtract; x: sheet.modal ? box.x : 0; y: sheet.modal ? box.y : 0; width: sheet.modal ? box.width : 0; height: sheet.modal ? box.height : 0 }
  mask: Region { item: !sheet.open ? null : sheet.modal ? everything : card; Hole { box: sheet.spots[0] } Hole { box: sheet.spots[1] } Hole { box: sheet.spots[2] } }
  // A click anywhere else closes it, on the other monitors too.
  HyprlandFocusGrab {
    active: sheet.open && sheet.modal && sheet.primed && !sheet.held
    // The dock comes in a moment later: a grab that starts with both may hand the keyboard to the dock, and then nothing
    // typed reaches the search while the pointer rests on the button that opened it.
    windows: sheet.joined ? [sheet].concat(sheet.near) : [sheet]
    // A panel that is still leaving can take the grab of the one that replaced it.
    onCleared: if (sheet.open) { if (fresh.running) { sheet.primed = false; prime.restart() } else sheet.dismissed() }
  }
  // A window that opens is what the person wants to see now: the panel makes way for it.
  Connections { target: Store; function onWindowCame(name) { if (sheet.open && sheet.modal && sheet.screen && sheet.screen.name === name) sheet.dismissed() } }
  readonly property var near: { var w = anchorItem ? anchorItem.QsWindow.window : null; return w ? [w] : [] }

  property bool joined: false
  onPrimedChanged: if (primed) join.restart(); else { join.stop(); joined = false }
  Timer { id: join; interval: 90; onTriggered: sheet.joined = true }
  Timer { id: fresh; interval: 700 }
  // Exclusive until the keyboard is really here: a window that takes long to come up used to let go before it had it.
  Timer { id: prime; property int tries: 0; interval: 60; repeat: true; onRunningChanged: tries = 0; onTriggered: if (sheet.held) tries = 0; else if ((++tries > 1 && here.Window.active) || tries > 25) { stop(); sheet.primed = true } }
  Item { id: here }
  Spring { id: grow; target: sheet.away ? 1 : 0; kind: !sheet.open ? Pace.close : sheet.brisk ? Pace.quick : Pace.open }
  // Seen before it is big, gone before it is small.
  Spring { id: mist; target: sheet.away ? 1 : 0; kind: sheet.open ? Pace.swap : Pace.close }

  Item {
    id: everything
    anchors.fill: parent
    MouseArea { anchors.fill: parent; enabled: sheet.modal; onPressed: sheet.dismissed() }
  }

  Item {
    id: card
    x: sheet.pivot.x + (sheet.to.x - sheet.pivot.x) * sheet.size
    y: sheet.pivot.y + (sheet.to.y - sheet.pivot.y) * sheet.size
    width: Math.max(1, sheet.to.width * sheet.size)
    height: Math.max(1, sheet.to.height * sheet.size)
    // Under a third the blur behind is gone and only a ghost is left: out quickly.
    // While it opens it is there from the very first frame, so that whoever asked sees at once that it was heard.
    opacity: { var m = Math.max(0, Math.min(1, mist.value)); return sheet.open && !sheet.loose ? Math.max(0.34, m) : m < 0.34 ? m * m / 0.34 : m }
    HoverHandler { id: hover }
    Tips {}
    // Whatever inside has the keyboard, an Esc that nothing took closes the panel.
    Keys.onEscapePressed: sheet.dismissed()

    Glass {
      anchors.fill: parent
      radius: Math.min(height / 2, Look.panelRadius * Math.max(sheet.size, 0.4))
      tint: Look.panel
      deep: true
      visible: !sheet.loose
    }
    MouseArea { anchors.fill: parent }
    // One picture while it moves, with room around it for the shadows of loose blocks.
    Item {
      id: picture
      readonly property real room: sheet.loose ? 36 : 0
      x: -room * sheet.size; y: -room * sheet.size
      width: sheet.panelWidth + room * 2; height: sheet.to.height + room * 2
      transformOrigin: Item.TopLeft; scale: sheet.size
      // Gone before the glass is too thin for the blur, which would leave spots.
      opacity: sheet.loose ? 1 : Math.max(0, Math.min(1, (mist.value - 0.3) / 0.7))
      layer.enabled: sheet.moving && !Style.reduceMotion
      layer.smooth: true; layer.mipmap: true
      layer.effect: MultiEffect { autoPaddingEnabled: false; blurEnabled: true; blurMax: 40; blur: Math.max(0, Math.min(1, (1 - sheet.t) * 1.15)) }
      Breath {
        id: breath
        width: sheet.panelWidth; height: sheet.to.height
        open: sheet.open; keeps: sheet.airStays; power: sheet.air; span: sheet.airStays ? 1700 : 1300
        origin: Qt.point(sheet.heart.x - sheet.to.x, sheet.heart.y - sheet.to.y)
      }
      // Loose blocks that do not fit on a low screen scroll.
      Rectangle {
        id: veil
        visible: false; layer.enabled: scroll.interactive
        width: scroll.width; height: scroll.height
        gradient: Gradient {
          GradientStop { position: 0; color: scroll.atYBeginning ? "white" : "transparent" }
          GradientStop { position: 0.08; color: "white" }
          GradientStop { position: 0.9; color: "white" }
          GradientStop { position: 1; color: scroll.atYEnd ? "white" : "transparent" }
        }
      }
      Flickable {
        id: scroll
        layer.enabled: interactive
        layer.effect: MultiEffect { maskEnabled: true; maskSource: veil; maskThresholdMin: 0.5; maskSpreadAtMin: 1 }
        x: picture.room; y: picture.room
        width: sheet.panelWidth; height: sheet.to.height
        contentWidth: width; contentHeight: holder.height
        interactive: contentHeight > height + 0.5; clip: interactive
        boundsBehavior: Flickable.StopAtBounds
        Reel { flick: scroll }
        Item {
          id: holder
          width: sheet.panelWidth
          height: sheet.loose ? Math.max(sheet.to.height, sheet.panelHeight) : sheet.to.height
        }
      }
    }
  }
}
