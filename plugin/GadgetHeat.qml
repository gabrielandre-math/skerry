import QtQuick
import "."

Item {
  id: gadget
  implicitHeight: 158
  property bool seen: true
  readonly property string run: "skerry-tasks cooling"
  readonly property var past: Services.past.heat
  readonly property color ink: Store.cpuTemp >= 92 ? Look.crit : Store.cpuTemp >= 80 ? Look.warn : Look.accent
  Component.onCompleted: Services.recall()
  Timer { interval: 600000; repeat: true; running: gadget.seen; onTriggered: Services.recall() }
  Label { x: 18; y: 15; width: parent.width - 36; text: Store.t("g.heat"); font.pixelSize: 13; font.weight: Font.DemiBold }
  Label { x: 17; y: 32; text: Math.round(Store.cpuTemp) + "°"; font.family: Look.display; font.pixelSize: 38; font.weight: Font.Light; font.features: ({ tnum: 1 }) }
  Spark { visible: gadget.past.length > 3; x: 18; y: 88; width: parent.width - 36; height: 34; values: gadget.past; span: Math.max(4, gadget.past.length); ceiling: 100; ink: gadget.ink; pace: 1 }
  Label { x: 18; y: 128; width: parent.width - 36; font.pixelSize: 11; color: Look.dim; text: gadget.past.length > 3 ? Store.t("g.heat.top").replace("%1", Math.round(Math.max.apply(null, gadget.past))) : Store.t("g.heat.soon") }
}
