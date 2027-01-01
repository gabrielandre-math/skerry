import QtQuick
import "../io.github.gabrielandre-math.skerry/plugin"

// One thing at the foot of the locked screen.
Item {
  id: tile
  property string head: ""
  property real rise: 1
  default property alias body: inner.data
  height: 96
  opacity: rise; scale: 0.94 + 0.06 * rise
  transform: Translate { y: (1 - tile.rise) * 18 }
  Glass { anchors.fill: parent; radius: 24; tint: Look.block; deep: true }
  Label { x: 18; y: 14; text: tile.head; font.pixelSize: 12; color: Look.dim }
  Item { id: inner; x: 18; y: 36; width: parent.width - 36; height: parent.height - 48 }
}
