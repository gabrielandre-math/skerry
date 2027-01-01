import QtQuick
import "."

// What comes and what goes through the network in use.
Item {
  id: gadget
  implicitHeight: 158
  property bool seen: true
  property bool preview: false
  Traffic { id: flow; seen: gadget.seen }
  Label { x: 18; y: 15; width: parent.width - 36; text: Store.t(flow.off ? "g.net.off" : "g.net"); color: flow.off ? Sense.hot : Look.text; font.pixelSize: 13; font.weight: Font.DemiBold }
  component Way: Row { property string mark: ""; property real rate: 0; property color ink: Look.text; spacing: 8; Glyph { width: 14; height: 18; text: parent.mark; font.pixelSize: 14; color: parent.ink } Label { height: 18; text: flow.written(parent.rate); font.pixelSize: 15; font.weight: Font.Medium; font.features: ({ tnum: 1 }) } }
  Way { x: 18; y: 42; mark: "\u{f0045}"; rate: flow.down; ink: Look.accent }
  Way { x: 18; y: 65; mark: "\u{f005d}"; rate: flow.up; ink: Look.dim }
  Spark { x: 18; y: 98; width: parent.width - 36; height: 42; values: flow.line; ceiling: flow.most; ink: Look.accent }
}
