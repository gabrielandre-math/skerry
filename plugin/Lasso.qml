import QtQuick
import "."

// The empty part of the desktop: pulling on it opens a rectangle that grows with the pointer, in the colour of the theme.
MouseArea {
  id: ground
  property point from
  property bool pulling: false
  readonly property alias area: band.area
  signal began(int modifiers)
  signal swept(rect area)
  signal ended()
  acceptedButtons: Qt.LeftButton
  onPressed: function(m) { from = Qt.point(m.x, m.y); pulling = false; began(m.modifiers) }
  onPositionChanged: function(m) {
    if (!pulling && Math.hypot(m.x - from.x, m.y - from.y) < 5) return
    var x = Math.max(0, Math.min(width, m.x)), y = Math.max(0, Math.min(height, m.y))
    band.area = Qt.rect(Math.min(from.x, x), Math.min(from.y, y), Math.abs(x - from.x), Math.abs(y - from.y)); pulling = true
    swept(band.area)
  }
  onReleased: { pulling = false; ended() }
  onCanceled: { pulling = false; ended() }
  // Omarchy opens the wallpapers this way, and this surface takes its clicks.
  onDoubleClicked: Store.run("uwsm-app -- $HOME/.local/bin/skerry-wallpapers")

  Item {
    id: band
    property rect area: Qt.rect(0, 0, 0, 0)
    readonly property real round: Math.min(14, width / 2, height / 2)
    x: area.x; y: area.y; width: area.width; height: area.height; z: 9
    visible: opacity > 0; opacity: ground.pulling ? 1 : 0; scale: ground.pulling ? 1 : 0.985
    Behavior on opacity { id: veil; NumberAnimation { duration: veil.targetValue > 0 ? 90 : 200; easing.type: Easing.OutCubic } }
    Behavior on scale { id: size; enabled: size.targetValue < 1; NumberAnimation { duration: Pace.turn; easing.type: Easing.OutCubic } }
    Rectangle {
      anchors.fill: parent; radius: band.round; border.width: 1.5; border.color: Look.accent
      gradient: Gradient { GradientStop { position: 0; color: Qt.alpha(Look.accent, 0.3) } GradientStop { position: 1; color: Qt.alpha(Look.accent, 0.16) } }
    }
    // The light edge of our glass, inside the line.
    Rectangle { anchors.fill: parent; anchors.margins: 1.5; radius: Math.max(0, band.round - 1.5); color: "transparent"; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.3); visible: band.width > 6 && band.height > 6 }
  }
}
