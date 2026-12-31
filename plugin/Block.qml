import QtQuick
import "."

// A piece of glass with several things on it, inside a loose panel.
Item {
  default property alias body: inside.data
  Glass { anchors.fill: parent; radius: 24; tint: Look.block; deep: true }
  Item { id: inside; anchors.fill: parent }
}
