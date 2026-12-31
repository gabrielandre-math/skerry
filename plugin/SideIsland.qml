import QtQuick
import "."

// One glass pill of the information group. Upright on the left and right
// edges, lying down at the top and bottom. Its length springs after its content.
Item {
  id: island
  required property var host
  readonly property bool flat: host.flat
  readonly property bool bare: host.bare === true
  // Its panel is open: the one moment something shows behind the icons of a menu bar.
  property bool lit: false
  // The part of the menu bar it lies on: left, middle or right.
  property int zone: 2
  readonly property color ink: bare ? Look.inkOn(host.screen, zone) : Look.text
  readonly property color inkDim: bare ? ink : Look.dim
  property real pad: 12
  readonly property real inset: bare ? 8 : pad
  readonly property real gap: bare ? 0 : 8
  // What the card that slides out on hover shows.
  property Component peek: null
  // That card, while it is out.
  property Item shownCard: null
  property alias glass: pane
  readonly property bool hovered: area.containsMouse
  default property alias body: content.data
  property real spacing: 6
  signal clicked(var mouse)
  // Takes in something that flew here.
  function gulp() { squeeze.velocity = 5; squeeze.running = true }
  signal wheel(var event)

  width: flat ? Math.max(0, size.value) : Look.sideWidth
  height: bare ? Look.menuHeight : flat ? Look.islandHeight : Math.max(0, size.value)
  Spring { id: size; target: (island.flat ? content.implicitWidth : content.implicitHeight) + island.inset * 2 + island.gap; frequency: 22; damping: 0.82; rest: 0.05 }

  // Comes in over the edge. The one closest to where the group was called from goes first and swings most.
  transform: Translate { x: island.flat ? 0 : (island.host.edge === "right" ? 1 : -1) * (1 - rise.value) * 80; y: island.flat ? (island.host.edge === "top" ? -1 : 1) * (1 - rise.value) * 70 : 0 }
  function arrive(far) { rise.damping = 0.5 + Math.min(0.32, far / 1100); rise.jump(0); later.interval = 30 + Math.min(420, far * 0.55); later.restart() }
  Spring { id: rise; target: 1; frequency: 13; damping: 0.62; Component.onCompleted: { jump(0); running = false } }
  Timer { id: later; interval: 200; running: true; onTriggered: rise.running = true }

  Item {
    id: pane
    x: island.flat ? island.gap / 2 : 0
    y: island.bare ? 3 : island.flat ? 0 : island.gap / 2
    width: Math.max(0, parent.width - (island.flat ? island.gap : 0))
    height: Math.max(0, parent.height - (island.bare ? 6 : island.flat ? 0 : island.gap))
    scale: (0.7 + 0.3 * rise.value) * squeeze.value
    Spring { id: squeeze; target: area.pressed ? 0.95 : 1; frequency: 34; damping: 0.5 }

    Loader { anchors.fill: parent; active: !island.bare; sourceComponent: Glass { radius: Math.min(height, width) / 2 } }
    Rectangle {
      anchors.fill: parent; radius: Math.min(height, width) / 2; color: island.ink
      opacity: island.bare ? (island.lit ? 0.24 : area.containsMouse ? 0.12 : 0) : area.containsMouse ? 0.06 : 0
      Behavior on opacity { NumberAnimation { duration: 140 } }
    }
    Splash { id: splash; anchors.fill: parent; radius: Math.min(height, width) / 2 }
    MouseArea {
      id: area
      property point from
      property bool dragged: false
      anchors.fill: parent
      hoverEnabled: true
      acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
      cursorShape: dragged ? Qt.ClosedHandCursor : Qt.PointingHandCursor
      // Pulled far enough, the whole group is carried to another edge.
      onPressed: function(mouse) { from = Qt.point(mouse.x, mouse.y); dragged = false; splash.at(mouse.x, mouse.y) }
      onPositionChanged: function(mouse) {
        if (!(pressedButtons & Qt.LeftButton)) return
        if (!dragged && Math.hypot(mouse.x - from.x, mouse.y - from.y) > 14) dragged = true
        if (dragged) island.host.carry(mapToItem(null, mouse.x, mouse.y))
      }
      onReleased: if (dragged) island.host.drop(true)
      onCanceled: if (dragged) { dragged = false; island.host.drop(false) }
      onClicked: function(mouse) { if (dragged) dragged = false; else island.clicked(mouse) }
      onWheel: function(event) { island.wheel(event) }
      onContainsMouseChanged: island.host.hint(island, containsMouse)
    }
    Item {
      anchors.fill: parent
      clip: true
      Line { id: content; flat: island.flat; anchors.centerIn: parent; spacing: island.spacing }
    }
  }
}
