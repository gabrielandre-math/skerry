import QtQuick
import "."

// The one thing that deserves a look now, and what comes right after it.
Item {
  id: gadget
  property bool preview: false
  readonly property var all: preview ? [] : Hints.all
  readonly property var first: all[0] || Hints.calm
  readonly property var others: all.slice(1, 4)
  implicitHeight: 92 + (others.length ? others.length * 30 + 10 : 0)
  function pressed() { if (first.go) first.go(gadget) }
  Label { x: 18; y: 14; text: Store.t("g.now"); font.pixelSize: 12; font.weight: Font.Medium; color: Look.dim }
  Item {
    id: lead
    readonly property string said: gadget.first.title + gadget.first.line
    property string was: said
    onSaidChanged: { if (was !== said) { turn.jump(0); turn.running = true } was = said }
    Spring { id: turn; target: 1; kind: Pace.open }
    x: 18; width: parent.width - 36; y: 34 + 8 * (1 - turn.value); opacity: Math.min(1, turn.value * 1.2)
    Label { width: parent.width; height: 22; text: gadget.first.title; font.pixelSize: 17; font.weight: Font.DemiBold }
    Label { y: 24; width: parent.width; height: 18; text: gadget.first.line; font.pixelSize: 13; color: gadget.first.hot ? Sense.hot : Look.dim; font.features: ({ tnum: 1 }) }
  }
  Rectangle { visible: gadget.others.length > 0; x: 18; y: 88; width: parent.width - 36; height: 1; color: Look.line }
  Column {
    x: 10; y: 93; width: parent.width - 20
    Repeater {
      model: gadget.others.length
      Press {
        id: row
        required property int index
        readonly property var one: gadget.others[index] || ({ title: "", line: "" })
        width: parent.width; height: 30; radius: 10; activeFocusOnTab: !gadget.preview; onClicked: if (one.go) one.go(gadget)
        Label { id: about; x: 8; height: parent.height; width: Math.min(implicitWidth, parent.width * 0.5); text: row.one.title }
        Label { x: about.x + about.width + 12; width: parent.width - x - 8; height: parent.height; horizontalAlignment: Text.AlignRight; text: row.one.line; font.pixelSize: 12; color: row.one.hot ? Sense.hot : Look.dim; font.features: ({ tnum: 1 }) }
      }
    }
  }
}
