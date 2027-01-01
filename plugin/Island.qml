import QtQuick
import "."

// One glass pill. Its length springs after its content.
Item {
  id: island
  required property var host
  property bool shown: true
  // Lying down, or standing at the left or right of the screen.
  property bool flat: true
  // Where it comes in from, across its length.
  property int from: 1
  property real inset: 14
  property real gap: 7
  property real tall: Look.islandHeight
  property real grown: 1
  property bool pressable: true
  // What is inside sizes itself and may stand past the glass.
  property bool loose: false
  property string tip: ""
  property alias glass: pane
  // What lives in the glass itself, under what stands on it.
  property alias within: bed.data
  readonly property bool hovered: area.containsMouse
  default property alias body: row.data
  property alias spacing: row.spacing
  signal clicked(var mouse)
  signal wheel(var event)

  readonly property real content: (flat ? row.implicitWidth : row.implicitHeight) + inset * 2 + gap
  readonly property real length: loose && shown ? content : Math.max(0, size.value)
  implicitWidth: flat ? length : tall
  implicitHeight: flat ? 0 : length
  Spring { id: size; target: island.shown ? island.content : 0; kind: Pace.move; rest: 0.05 }

  Spring { id: rise; property bool set: false; target: set ? 1 : 0; kind: Pace.arrive; Component.onCompleted: set = true }

  Item {
    id: pane
    readonly property real slide: (1 - rise.value) * 60 * island.from
    x: island.flat ? island.gap / 2 : (parent.width - width) / 2 + slide
    y: island.flat ? (parent.height - height) / 2 + slide : island.gap / 2
    width: island.flat ? Math.max(0, parent.width - island.gap) : island.tall
    height: island.flat ? island.tall : Math.max(0, parent.height - island.gap)
    opacity: Math.min(1, (island.flat ? width : height) / 40)
    scale: give.value
    Spring { id: give; target: area.containsPress && island.pressable ? 1 - Math.min(0.07, 5 / Math.max(1, pane.width, pane.height)) : 1; kind: Pace.press; rest: 0.0004 }

    readonly property real bow: Math.min(height / 2, width / 2, Look.tiles ? 21 * island.grown : 99)
    Glass { anchors.fill: parent; radius: pane.bow }
    Item { id: bed; anchors.fill: parent }
    Rectangle {
      anchors.fill: parent; radius: pane.bow; color: Look.text
      opacity: !island.pressable ? 0 : area.containsPress ? 0.12 : area.containsMouse ? 0.06 : 0
      Behavior on opacity { id: veil; NumberAnimation { duration: veil.targetValue > 0 ? Pace.lit : Pace.unlit } }
    }
    Splash { id: splash; anchors.fill: parent; radius: pane.bow; held: area.containsPress }
    MouseArea {
      id: area
      anchors.fill: parent
      hoverEnabled: true
      acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
      cursorShape: island.pressable ? Qt.PointingHandCursor : Qt.ArrowCursor
      onPressed: function(mouse) { if (island.pressable) splash.at(mouse.x, mouse.y) }
      onClicked: function(mouse) { island.clicked(mouse) }
      onWheel: function(event) { island.wheel(event) }
      onContainsMouseChanged: {
        if (!island.host.bar) return
        if (containsMouse && island.tip) island.host.bar.showTooltip(island.host, island.tip)
        else island.host.bar.hideTooltip(island.host)
      }
    }
    Item {
      anchors.fill: parent
      clip: !island.loose
      Line { id: row; flat: island.flat; anchors.centerIn: parent; spacing: 8 }
    }
  }
}
