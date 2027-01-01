import QtQuick
import "Kit"

// A question or a card over the window. It comes up with what it holds, and what it holds stays until it has left.
FocusScope {
  id: sheet
  property bool open: false
  property real wide: 420
  property real tall: 200
  default property alias body: inside.data
  signal dismissed()
  // What had the keyboard before.
  property Item before: null
  // Who takes it first.
  property Item first: null
  anchors.fill: parent
  z: 40; visible: dark.opacity > 0
  onOpenChanged: {
    if (open) { before = Window.activeFocusItem; sheet.forceActiveFocus(); Qt.callLater(function() { if (sheet.open) (sheet.first || card).forceActiveFocus() }) }
    else if (before) { var b = before; before = null; if (b.visible) b.forceActiveFocus() }
  }
  Keys.onPressed: function(e) { if (e.key === Qt.Key_Escape) sheet.dismissed(); e.accepted = true }
  Rectangle { id: dark; anchors.fill: parent; color: Qt.rgba(0, 0, 0, Look.pale ? 0.22 : 0.42); opacity: sheet.open ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Pace.fade } } }
  MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onClicked: sheet.dismissed(); onWheel: function(w) { w.accepted = true } }
  Item {
    id: card
    anchors.horizontalCenter: parent.horizontalCenter
    y: Math.round((parent.height - height) / 2 + (1 - rise.value) * 14)
    width: Math.min(sheet.wide, sheet.width - 32); height: Math.min(grow.value, sheet.height - 32)
    scale: 0.94 + 0.06 * rise.value; opacity: dark.opacity
    Spring { id: rise; target: sheet.open ? 1 : 0; kind: sheet.open ? Pace.open : Pace.close }
    Spring { id: grow; target: sheet.tall; kind: Pace.unfold; rest: 0.2 }
    Connections { target: sheet; function onOpenChanged() { if (sheet.open) grow.jump(sheet.tall) } }
    Glass { anchors.fill: parent; radius: 22; lens: false; deep: true; tint: Look.solid }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
    Item { id: inside; anchors.fill: parent; clip: grow.running }
  }

  component Key: Press {
    id: key
    property string text: ""
    property bool main: false
    property bool crit: false
    property bool can: true
    enabled: can; opacity: can ? 1 : 0.4
    width: Math.max(84, word.implicitWidth + 32); height: 34; radius: 17
    base: crit ? Look.crit : main ? Look.accent : Look.fill
    hover: crit ? Qt.darker(Look.crit, 1.12) : main ? Qt.darker(Look.accent, 1.1) : Look.fillHover
    Behavior on opacity { NumberAnimation { duration: Pace.tint } }
    Label { id: word; anchors.centerIn: parent; text: key.text; font.weight: key.main || key.crit ? Font.DemiBold : Font.Medium; color: key.crit ? "#ffffff" : key.main ? Look.accentText : Look.text }
  }
  // Two or more ways of one thing, with the mark gliding between them.
  component Ways: Rectangle {
    id: ways
    property var names: []
    property int at: 0
    signal chosen(int i)
    height: 32; radius: 10; color: Look.fill
    Rectangle { x: 3 + glide.value * (ways.width - 6) / Math.max(1, ways.names.length); y: 3; width: (ways.width - 6) / Math.max(1, ways.names.length); height: parent.height - 6; radius: 8; color: Look.pale ? "#ffffff" : Look.fillHover; border.width: Look.pale ? 1 : 0; border.color: Look.line; Spring { id: glide; target: ways.at; kind: Pace.quick; rest: 0.005 } }
    Row {
      x: 3; y: 3
      Repeater {
        model: ways.names
        Press { required property string modelData; required property int index; width: (ways.width - 6) / ways.names.length; height: ways.height - 6; radius: 8; hover: "transparent"; onClicked: ways.chosen(index); Label { anchors.fill: parent; horizontalAlignment: Text.AlignHCenter; text: modelData; font.pixelSize: 12; color: ways.at === index ? Look.text : Look.dim } }
      }
    }
  }
}
