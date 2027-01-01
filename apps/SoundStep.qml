import QtQuick
import "Kit"

// A control in whole steps: its name, what it does, and a rail with one mark for each place it can be.
Item {
  id: step
  property string title: ""
  property string note: ""
  property real from: -5
  property real to: 5
  property real value: 0
  property var say: function(v) { return String(v) }
  property bool able: true
  property real held: value
  readonly property alias dragging: area.pressed
  readonly property int count: Math.round(to - from) + 1
  readonly property real zero: from < 0 ? -from / (to - from) : 0
  signal moved(real to)
  signal dropped()
  onValueChanged: if (!dragging) held = value
  implicitHeight: 56
  opacity: able ? 1 : 0.45; enabled: able
  activeFocusOnTab: true
  function nudge(by) { var v = Math.max(from, Math.min(to, held + by)); if (v === held) return; held = v; moved(v); dropped() }
  Keys.onLeftPressed: nudge(-1)
  Keys.onRightPressed: nudge(1)
  Keys.onPressed: function(e) { var by = ({ [Qt.Key_Up]: 1, [Qt.Key_Down]: -1, [Qt.Key_Home]: from - held, [Qt.Key_End]: to - held })[e.key]; if (by === undefined) return; nudge(by); e.accepted = true }

  Label { id: name; y: 2; width: parent.width - number.width - 8; text: step.title; font.pixelSize: 13 }
  Label { id: number; anchors.right: parent.right; y: 2; width: 74; horizontalAlignment: Text.AlignRight; font.features: ({ tnum: 1 }); text: step.say(step.held); color: step.held === 0 ? Look.dim : Look.text; Behavior on color { ColorAnimation { duration: Pace.tint } } }
  Item {
    id: rail
    y: 20; width: parent.width; height: 20
    readonly property real span: width - 16
    function at(v) { return 8 + (v - step.from) / (step.to - step.from) * span }
    Rectangle { x: 6; width: parent.width - 12; height: 4; radius: 2; anchors.verticalCenter: parent.verticalCenter; color: Qt.alpha(Look.text, 0.13) }
    Repeater {
      model: step.count
      Rectangle { required property int index; readonly property bool rest: step.from + index === 0; width: rest ? 2 : 3; height: rest ? 12 : 3; radius: 1.5; x: rail.at(step.from + index) - width / 2; y: 10 - height / 2; color: Qt.alpha(Look.text, rest ? 0.42 : 0.3) }
    }
    Rectangle {
      readonly property real a: rail.at(step.from + step.zero * (step.to - step.from))
      readonly property real b: 8 + slip.value * rail.span
      x: Math.min(a, b); width: Math.abs(b - a); height: 4; radius: 2; anchors.verticalCenter: parent.verticalCenter; color: Look.pale ? Look.accent : "#f4f4f6"
    }
    Rectangle {
      width: 16; height: 16; radius: 8; x: 8 + slip.value * rail.span - 8; anchors.verticalCenter: parent.verticalCenter; scale: grow.value
      color: "#ffffff"; border.width: step.activeFocus ? 2 : Look.pale ? 1 : 0; border.color: step.activeFocus ? Look.accent : Qt.rgba(0, 0, 0, 0.16)
    }
    Spring { id: slip; target: (step.held - step.from) / (step.to - step.from); kind: Pace.quick; rest: 0.001 }
    Spring { id: grow; target: area.pressed ? 1.16 : area.containsMouse ? 1.06 : 0.92; kind: Pace.quick }
  }
  Label { y: 40; width: parent.width; text: step.note; font.pixelSize: 11; color: Look.dim; visible: text !== "" }
  MouseArea {
    id: area
    x: 0; y: 16; width: parent.width; height: 26; hoverEnabled: true; preventStealing: true; cursorShape: Qt.PointingHandCursor
    function go(x) { var v = Math.round(step.from + Math.max(0, Math.min(1, (x - 8) / rail.span)) * (step.to - step.from)); if (v === step.held) return; step.held = v; step.moved(v) }
    onPressed: function(m) { step.forceActiveFocus(); go(m.x) }
    onPositionChanged: function(m) { if (pressed) go(m.x) }
    onReleased: step.dropped()
    onCanceled: step.dropped()
  }
}
