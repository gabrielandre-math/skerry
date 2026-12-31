import QtQuick
import "."

// A program's icon at the size of a rounded square: one that already is a square fills it, one with a shape of
// its own stands free, and one that the glass would swallow sits on a plate.
// The item itself is the square; what an icon file leaves around the drawing is cut away.
Item {
  id: suit
  property var entry: null
  property string source: entry ? Store.iconOf(entry) : ""
  property bool plain: !Look.tiles
  property int pixels: 128
  readonly property int status: picture.item ? picture.item.status : Image.Null
  readonly property var shape: plain || !entry ? null : Store.freeOf(entry)
  readonly property bool whole: !shape && entry !== null && Store.suitOf(entry) !== ""
  readonly property real air: plain || whole || shape || !entry ? -1 : Store.airOf(entry)
  readonly property bool full: air >= 0

  Loader { anchors.fill: parent; active: suit.source !== "" && !suit.plain && !suit.whole && !suit.full && !suit.shape; sourceComponent: Plate {} }
  Loader {
    id: picture
    // A free shape is drawn a little past the square, or it would look smaller than the squares next to it.
    readonly property real side: suit.shape ? suit.width * 1.05 / Math.max(suit.shape[5], suit.shape[6]) : suit.width * (suit.whole ? 1.1428 : suit.plain || suit.full ? 1 : 0.714)
    width: side; height: side
    x: suit.shape ? suit.width / 2 - (suit.shape[3] + suit.shape[5] / 2) * side : (suit.width - side) / 2
    y: suit.shape ? suit.height / 2 - (suit.shape[4] + suit.shape[6] / 2) * side : (suit.height - side) / 2
    sourceComponent: suit.full ? cut : bare
  }
  Component { id: bare; Image { source: suit.source; sourceSize.width: suit.pixels; sourceSize.height: suit.pixels; smooth: true; mipmap: true; antialiasing: true; asynchronous: true } }
  Component { id: cut; RoundImage { radius: width * 0.235; source: suit.source; pixels: suit.pixels; trim: suit.air } }
}
