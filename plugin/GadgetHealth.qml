import QtQuick
import "."

Item {
  id: gadget
  implicitHeight: 158
  property bool seen: true
  readonly property string run: "skerry-tasks health"
  readonly property int score: Services.past.score
  readonly property var found: Services.past.found
  Component.onCompleted: Services.recall()
  Timer { interval: 600000; repeat: true; running: gadget.seen; onTriggered: Services.recall() }
  Ring { x: (parent.width - width) / 2; y: 16; width: 82; height: 82; thickness: 7; value: Math.max(0, gadget.score) / 100; color: gadget.score < 60 ? Look.crit : gadget.score < 80 ? Look.warn : Look.accent
    Label { anchors.centerIn: parent; text: gadget.score < 0 ? "" : gadget.score; font.family: Look.display; font.pixelSize: 28; font.weight: Font.Medium; font.features: ({ tnum: 1 }) } }
  Label { x: 12; y: 106; width: parent.width - 24; height: 38; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; wrapMode: Text.WordWrap; maximumLineCount: 2; font.pixelSize: 12; font.weight: Font.Medium; color: gadget.found ? Look.text : Look.dim; text: gadget.found ? gadget.found.title : gadget.score < 0 ? "" : Store.t("g.health.fine") }
}
