import QtQuick
import "."

Item {
  id: gadget
  property bool preview: false
  readonly property bool typing: add.input.activeFocus
  signal wantsKeys()
  readonly property var list: Store.todos.filter(function(t) { return !t.done }).concat(Store.todos.filter(function(t) { return t.done })).slice(0, 5)
  readonly property int open: Store.todos.filter(function(t) { return !t.done }).length
  implicitHeight: 44 + (list.length ? list.length * 30 : 34) + 56
  function turn(id) { Store.todos = Store.todos.map(function(t) { return t.id === id ? { id: t.id, text: t.text, done: !t.done } : t }); Store.save() }
  Label { x: 18; y: 15; text: Store.t("g.todos"); font.pixelSize: 14; font.weight: Font.DemiBold }
  Label { anchors.right: parent.right; anchors.rightMargin: 18; y: 17; text: gadget.open || ""; font.pixelSize: 12; color: Look.dim; font.features: ({ tnum: 1 }) }
  Label { visible: !gadget.list.length; x: 18; y: 44; height: 34; text: Store.t("empty.todos"); color: Look.dim }
  Column {
    x: 10; y: 42; width: parent.width - 20
    Repeater {
      model: gadget.list.length
      Press {
        id: row
        required property int index
        readonly property var one: gadget.list[index] || ({ text: "", done: false })
        width: parent.width; height: 30; radius: 10; activeFocusOnTab: false; onClicked: gadget.turn(one.id)
        Rectangle { x: 9; anchors.verticalCenter: parent.verticalCenter; width: 16; height: 16; radius: 8; color: row.one.done ? Look.accent : "transparent"; border.width: row.one.done ? 0 : 1.6; border.color: Look.dim; Behavior on color { ColorAnimation { duration: 140 } } Glyph { visible: row.one.done; anchors.centerIn: parent; text: "󰄬"; font.pixelSize: 11; color: Look.accentText } }
        Label { x: 35; width: parent.width - 45; height: parent.height; text: row.one.text; color: row.one.done ? Look.faint : Look.text; font.strikeout: row.one.done }
      }
    }
  }
  Field {
    id: add
    x: 14; y: parent.height - 50; width: parent.width - 28; height: 36; size: 13; icon: "󰐕"; hint: Store.t("todo.add")
    onAccepted: { if (text.trim()) { Store.todos = [{ id: Date.now(), text: text.trim().slice(0, 200), done: false }].concat(Store.todos); Store.save(); text = "" } }
    input.Keys.onEscapePressed: input.focus = false
    MouseArea { anchors.fill: parent; visible: !gadget.typing; cursorShape: Qt.IBeamCursor; onClicked: { gadget.wantsKeys(); add.input.forceActiveFocus() } }
  }
}
