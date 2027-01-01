import QtQuick
import "."

// The ring around the chosen one of a group: it closes on it, and opens out when another is chosen.
Rectangle {
  id: hoop
  property bool on: false
  property real gap: 4
  property color ink: Look.text
  anchors.fill: parent; anchors.margins: -gap - 5 * (1 - Math.max(0, close.value))
  radius: width / 2; color: "transparent"; border.width: 2; border.color: ink
  opacity: Math.max(0, Math.min(1, close.value)); visible: opacity > 0.01
  Spring { id: close; target: hoop.on ? 1 : 0; kind: hoop.on ? Pace.hop : Pace.close }
}
