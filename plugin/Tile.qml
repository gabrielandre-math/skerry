import QtQuick
import "."

// Something that is on or off: the circle turns it, the rest opens where it is set.
Press {
  id: tile
  property string glyph: ""
  property string name: ""
  property string detail: ""
  property bool on: false
  // With no room for it, the arrow goes and the words take its place.
  property bool tight: false
  signal toggled()
  height: 60; radius: 30; hover: Look.fillHover
  // Lit at once by the hand; if what it turns does not answer, it goes back.
  property bool wish: on
  onOnChanged: { wish = on; waiting.stop() }
  Timer { id: waiting; interval: 6000; onTriggered: tile.wish = tile.on }
  // Some have more than two places, or only open where they are set: those wait for what they say.
  property bool flips: true
  Rectangle {
    x: 11; anchors.verticalCenter: parent.verticalCenter; width: 38; height: 38; radius: 19; color: tile.wish ? Look.lit : Look.fillHover; scale: give.value
    Behavior on color { ColorAnimation { duration: Pace.tint } }
    Rectangle { anchors.fill: parent; radius: 19; color: tile.wish ? Look.litText : Look.text; opacity: dot.containsPress ? 0.14 : dot.containsMouse ? 0.07 : 0; Behavior on opacity { id: veil; NumberAnimation { duration: veil.targetValue > 0 ? Pace.lit : Pace.unlit } } }
    Pop { anchors.fill: parent; text: tile.glyph; font.pixelSize: 18; color: tile.wish ? Look.litText : Look.text; Behavior on color { ColorAnimation { duration: Pace.tint } } }
  }
  Spring { id: give; target: dot.containsPress ? 0.88 : 1; kind: Pace.press }
  // Over the one that Press has for the whole of it, which would take the click.
  data: MouseArea { id: dot; x: 11; y: 11; width: 38; height: 38; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { if (tile.flips) { tile.wish = !tile.on; waiting.restart() } tile.toggled() } }
  Label { x: 58; y: 12; width: parent.width - (tile.tight ? 70 : 86); text: tile.name; font.weight: Font.DemiBold }
  Shift { x: 58; y: 30; width: parent.width - (tile.tight ? 70 : 86); text: tile.detail; font.pixelSize: 12; color: Look.dim }
  Glyph { visible: !tile.tight; anchors.right: parent.right; anchors.rightMargin: 10; width: 14; height: parent.height; text: "󰅂"; font.pixelSize: 15; color: Look.faint }
}
