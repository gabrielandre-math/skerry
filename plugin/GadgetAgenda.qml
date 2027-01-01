import QtQuick
import "."

// What is marked for today and the next days: what was written in the calendar here, and what the assistant brought from the one of the person.
Item {
  id: gadget
  readonly property string panel: "calendar"
  property bool preview: false
  readonly property bool typing: add.input.activeFocus
  signal wantsKeys()
  readonly property var list: Sense.coming.slice(0, 4).map(function(e) {
    var near = Sense.until(e), p = e.day.split("-")
    return { near: near !== "", when: near || (!e.day ? e.said : e.day === Store.today ? e.time || Store.t("g.agenda.today") : Store.locale.toString(new Date(Number(p[0]), Number(p[1]) - 1, Number(p[2])), "ddd d") + (e.time ? "  " + e.time : "")), title: e.title, own: e.own, id: e.id, clash: !!Sense.clash && (e.title === Sense.clash.title && e.day === Sense.clash.day) }
  })
  implicitHeight: 48 + (list.length ? list.length * 32 : 40) + 56
  Label { x: 18; y: 15; text: Store.t("g.agenda"); font.pixelSize: 14; font.weight: Font.DemiBold }
  Label { anchors.right: parent.right; anchors.rightMargin: 18; y: 17; font.pixelSize: 12; color: Sense.clash ? Sense.hot : Look.dim; text: Sense.clash ? Store.t("g.agenda.clash").replace("%1", Sense.clash.time) : Store.locale.toString(Store.now, "ddd d MMM") }
  Label { visible: !gadget.list.length; x: 18; y: 44; height: 40; width: parent.width - 36; text: Store.t("g.agenda.none"); color: Look.dim }
  Column {
    x: 18; y: 46; width: parent.width - 36
    Repeater {
      model: gadget.list.length
      Item {
        id: row
        required property int index
        readonly property var one: gadget.list[index] || ({ when: "", title: "" })
        width: parent.width; height: 32
        Rectangle { y: 7; width: 3; height: 18; radius: 1.5; color: row.one.own ? Look.accent : Look.dim }
        Label { x: 14; height: parent.height; width: 92; text: row.one.when; font.pixelSize: 12; font.weight: row.one.near ? Font.DemiBold : Font.Normal; color: row.one.clash ? Sense.hot : row.one.near ? Look.accent : Look.dim; font.features: ({ tnum: 1 }) }
        Label { x: 110; height: parent.height; width: parent.width - x - (off.visible ? 28 : 0); text: row.one.title }
        HoverHandler { id: over }
        Press { tip: "remove"; id: off; visible: !!row.one.own; opacity: over.hovered || activeFocus ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Pace.tint } } anchors.right: parent.right; y: 4; width: 24; height: 24; radius: 12; activeFocusOnTab: !gadget.preview; onClicked: Store.removeEvent(row.one.id); Glyph { anchors.fill: parent; text: "󰅖"; font.pixelSize: 12; color: Look.dim } }
      }
    }
  }
  Field {
    id: add
    x: 14; y: parent.height - 48; width: parent.width - 28; height: 36; size: 13; icon: "󰐕"; hint: Store.t("g.agenda.hint")
    onAccepted: if (Store.addEvent(text, Store.today)) text = ""
    input.Keys.onEscapePressed: input.focus = false
    MouseArea { anchors.fill: parent; visible: !gadget.typing && !gadget.preview; cursorShape: Qt.IBeamCursor; onClicked: { gadget.wantsKeys(); add.input.forceActiveFocus() } }
  }
}
