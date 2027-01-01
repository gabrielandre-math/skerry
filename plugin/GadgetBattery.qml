import QtQuick
import "."

// Everything here that runs on a battery, the lowest first. On the desktop it is there only while there is one.
Item {
  id: gadget
  implicitHeight: 158
  property bool preview: false
  readonly property var all: Hints.cells.slice(0, 4)
  readonly property bool shown: all.length > 0
  function ink(c) { return c.charging ? Look.accent : c.level <= 7 ? Look.crit : c.level <= 15 ? Look.warn : Look.accent }
  Label { visible: gadget.all.length !== 1; x: 18; y: 15; text: Store.t("g.is.battery"); font.pixelSize: 13; font.weight: Font.DemiBold }
  Label { visible: !gadget.shown; x: 18; y: 42; width: parent.width - 36; height: 60; verticalAlignment: Text.AlignTop; wrapMode: Text.WordWrap; maximumLineCount: 4; text: Store.t("g.battery.none"); font.pixelSize: 12; color: Look.dim }
  Loader {
    active: gadget.all.length === 1; anchors.fill: parent
    sourceComponent: Item {
      readonly property var one: gadget.all[0] || ({ name: "", level: 0 })
      Ring { x: (parent.width - width) / 2; y: 16; width: 92; height: 92; thickness: 7; value: parent.one.level / 100; color: gadget.ink(parent.one); Roll { anchors.centerIn: parent; text: parent.parent.one.level + "%"; family: Look.display; size: 23; weight: Font.Medium } }
      Label { x: 12; y: 118; width: parent.width - 24; height: 20; horizontalAlignment: Text.AlignHCenter; text: parent.one.name; font.pixelSize: 12; font.weight: Font.Medium }
    }
  }
  Column {
    visible: gadget.all.length > 1; x: 18; y: 40; width: parent.width - 36; spacing: gadget.all.length > 3 ? 4 : 8
    Repeater {
      model: gadget.all.length > 1 ? gadget.all.length : 0
      Item {
        id: cell
        required property int index
        readonly property var one: gadget.all[index] || ({ name: "", level: 0 })
        width: parent.width; height: 23
        Label { width: parent.width - 36; height: 16; text: cell.one.name; font.pixelSize: 11 }
        Roll { anchors.right: parent.right; text: cell.one.level + "%"; size: 11 }
        Rectangle { y: 18; width: parent.width; height: 4; radius: 2; color: Look.line; Rectangle { width: parent.width * full.value; height: 4; radius: 2; color: gadget.ink(cell.one); Spring { id: full; target: cell.one.level / 100; kind: Pace.fill } } }
      }
    }
  }
}
