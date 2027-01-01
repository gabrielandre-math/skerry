import QtQuick
import "."

// A glass card that slides out of a pill while the pointer rests on it, and
// flows to the next pill instead of closing in between.
Item {
  id: peek
  property string edge: "right"
  property Item pill: null
  property bool blocked: false
  // The pill in this window, and the room there is.
  property rect spot
  property size room
  property real gap: 8
  readonly property bool over: hover.hovered
  readonly property bool flat: edge === "top" || edge === "bottom"
  readonly property Component content: pill ? pill.peek : null
  property bool open: false
  readonly property alias card: pane
  readonly property bool showing: grow.value > 0.02
  // The tallest a card can be here; a taller one scrolls.
  readonly property real most: flat ? (edge === "top" ? room.height - spot.y - spot.height : spot.y) - gap - 12 : room.height - 16
  readonly property real tall: Math.min(body.height, most)

  function offer(item, on) {
    if (on) { leaving.stop(); if (open) pill = item; else { waiting.item = item; waiting.restart() } }
    // The next pill is entered before the last one is left.
    else { if (waiting.item === item) waiting.stop(); if (pill === item) leaving.restart() }
  }
  function close() { waiting.stop(); leaving.stop(); open = false }
  onBlockedChanged: if (blocked) close()
  Connections { target: Store; function onParting() { peek.close() } }
  readonly property Item holder: open ? pill : null
  property Item before: null
  onHolderChanged: { if (before) before.shownCard = null; before = holder; if (holder) holder.shownCard = pane }
  onOverChanged: if (over) leaving.stop(); else if (open) leaving.restart()
  Timer { id: waiting; property Item item: null; interval: 170; onTriggered: if (!peek.blocked && item && item.peek) { peek.pill = item; body.snap = true; peek.open = true } }
  Timer { id: leaving; interval: 240; onTriggered: if (!peek.over && !(peek.pill && peek.pill.hovered)) peek.open = false }

  Spring { id: grow; target: peek.open ? 1 : 0; kind: peek.open ? Pace.open : Pace.close }
  readonly property real goalX: flat ? Math.max(8, Math.min(room.width - body.width - 8, spot.x + spot.width / 2 - body.width / 2)) : edge === "right" ? spot.x - gap - body.width : spot.x + spot.width + gap
  readonly property real goalY: flat ? (edge === "top" ? spot.y + spot.height + gap : spot.y - gap - tall) : Math.max(8, Math.min(room.height - tall - 8, spot.y + spot.height / 2 - tall / 2))
  component Glide: Spring { kind: Pace.move; rest: 0.05; onTargetChanged: if (body.snap) jump(target) }
  Glide { id: glideX; target: peek.goalX }
  Glide { id: glideY; target: peek.goalY }
  Glide { id: glideW; target: body.width }
  Glide { id: glideH; target: peek.tall }

  Item {
    id: pane
    // It grows from the middle of its pill.
    readonly property real slide: (1 - grow.value) * 6
    visible: grow.value > 0.01
    x: glideX.value + (peek.edge === "right" ? slide : peek.edge === "left" ? -slide : 0)
    y: glideY.value + (peek.edge === "top" ? -slide : peek.edge === "bottom" ? slide : 0)
    width: Math.max(1, glideW.value); height: Math.max(1, glideH.value)
    opacity: { var m = Math.min(1, Math.max(0, grow.value * 1.9)); return m < 0.34 ? m * m / 0.34 : m }
    transform: Scale {
      xScale: 0.5 + 0.5 * grow.value; yScale: xScale
      origin.x: peek.flat ? Math.max(0, Math.min(pane.width, peek.spot.x + peek.spot.width / 2 - glideX.value)) : peek.edge === "right" ? pane.width + peek.gap : -peek.gap
      origin.y: peek.flat ? (peek.edge === "top" ? -peek.gap : pane.height + peek.gap) : Math.max(0, Math.min(pane.height, peek.spot.y + peek.spot.height / 2 - glideY.value))
    }
    HoverHandler { id: hover; margin: peek.gap + 2; enabled: peek.open }
    Glass { anchors.fill: parent; radius: 22; tint: Look.panel; deep: true }
    Soft {
      anchors.fill: parent; clip: true
      amount: 1 - grow.value; opacity: Math.max(0, Math.min(1, grow.value * 1.6 - 0.35))
      Flickable {
        id: roll
        Reel { flick: roll }
        anchors.fill: parent
        contentWidth: width; contentHeight: body.height
        interactive: body.height > peek.most + 0.5
        boundsBehavior: Flickable.StopAtBounds
        // What just opened at the end comes into view.
        onContentHeightChanged: contentY = interactive && !body.snap ? contentHeight - peek.most : 0
      Loader {
        id: body
        property bool snap: true
        active: peek.open || grow.value > 0.01
        sourceComponent: peek.content
        width: item ? item.implicitWidth : 280; height: item ? item.implicitHeight : 120
        onItemChanged: if (item) { fade.restart(); Qt.callLater(function() { body.snap = false }) }
        NumberAnimation { id: fade; target: body; property: "opacity"; from: 0; to: 1; duration: Pace.fade }
      }
      }
    }
  }
}
