import QtQuick
import "."

Item {
  id: gadget
  property bool preview: false
  readonly property bool typing: add.input.activeFocus
  signal wantsKeys()
  readonly property var list: Sense.todos.slice(0, 5)
  readonly property int open: Store.todos.filter(function(t) { return !t.done }).length
  implicitHeight: 44 + (list.length ? list.length * 30 : 34) + 56
  readonly property int hidden: open - list.filter(function(t) { return !t.done }).length
  readonly property var offers: (Store.todos.some(function(t) { return t.done }) ? [["󰄬", Store.t("g.todos.clear"), Keep.clearTodos]] : []).concat(Services.on && open > 1 ? [["󰒺", Store.t("g.todos.sort"), function() { Services.send(Store.t("g.todos.sort.ask")) }]] : [])
  Label { x: 18; y: 15; text: Store.t("g.todos"); font.pixelSize: 14; font.weight: Font.DemiBold }
  Roll { anchors.right: parent.right; anchors.rightMargin: 18; y: 17; text: gadget.open || ""; size: 12; weight: Font.Normal; color: Look.dim }
  Label { visible: !gadget.list.length; x: 18; y: 44; height: 34; text: Store.t("empty.todos"); color: Look.dim }
  Column {
    x: 10; y: 42; width: parent.width - 20
    add: Arrive {}
    move: Room {}
    Repeater {
      model: Steady { objectProp: "id"; list: gadget.list }
      Press {
        id: row
        required property var modelData
        readonly property var one: modelData
        width: parent.width; height: 30; radius: 10; activeFocusOnTab: !gadget.preview; onClicked: Keep.turnTodo(one.id)
        Check { x: 9; anchors.verticalCenter: parent.verticalCenter; near: row.hovered; on: row.one.done }
        Label { id: due; anchors.right: parent.right; anchors.rightMargin: 10; height: parent.height; text: Sense.dueText(row.one.due); font.pixelSize: 11; font.features: ({ tnum: 1 }); font.weight: row.one.due && (row.one.due.late || row.one.due.today) ? Font.DemiBold : Font.Normal; color: !row.one.due ? Look.dim : row.one.due.late ? Sense.hot : row.one.due.today ? Look.accent : Look.dim }
        Label { x: 35; width: parent.width - 45 - (due.text ? due.implicitWidth + 8 : 0); height: parent.height; text: row.one.text; color: row.one.done ? Look.faint : Look.text; font.strikeout: row.one.done }
      }
    }
  }
  Field {
    id: add
    x: 14; y: parent.height - 50; width: parent.width - 28; height: 36; size: 13; icon: "󰐕"; hint: gadget.hidden > 0 ? Store.t("g.todos.more").replace("%1", gadget.hidden) : Store.t("g.todos.hint")
    onAccepted: if (Keep.addTodo(text)) text = ""
    input.Keys.onEscapePressed: input.focus = false
    MouseArea { anchors.fill: parent; visible: !gadget.typing; cursorShape: Qt.IBeamCursor; onClicked: { gadget.wantsKeys(); add.input.forceActiveFocus() } }
  }
}
