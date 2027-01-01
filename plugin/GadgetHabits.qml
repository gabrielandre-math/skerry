import QtQuick
import "Parse.js" as Parse
import "."

// What the person wants to do every day, with the last seven. A touch marks today.
Item {
  id: gadget
  property bool preview: false
  property bool writing: false
  readonly property bool typing: add.input.activeFocus
  signal wantsKeys()
  readonly property var list: Keep.habits
  readonly property bool field: writing || !list.length
  readonly property var week: { var d = new Date(Store.today + "T12:00"), l = []; for (var i = 6; i >= 0; i--) l.push(Parse.dayKey(Parse.addDays(d, -i))); return l }
  implicitHeight: 48 + list.length * 32 + (field ? 52 : 12)
  function write() { writing = true; wantsKeys(); add.input.forceActiveFocus() }
  readonly property var offers: (list.length < 6 ? [["󰐕", Store.t("g.habits.new"), write]] : []).concat(list.map(function(h) { return ["󰅖", Store.t("g.drop.one").replace("%1", h.title), function() { Keep.dropHabit(h.id) }] }))
  Label { x: 18; y: 15; text: Store.t("g.is.habits"); font.pixelSize: 14; font.weight: Font.DemiBold }
  Row { visible: gadget.list.length > 0; anchors.right: parent.right; anchors.rightMargin: 48; y: 18; Repeater { model: gadget.week; Label { required property string modelData; required property int index; width: 18; horizontalAlignment: Text.AlignHCenter; text: Store.locale.dayName(new Date(modelData + "T12:00").getDay(), Locale.NarrowFormat).toUpperCase(); font.pixelSize: 9; font.weight: Font.DemiBold; color: index === 6 ? Look.text : Look.dim } } }
  Column {
    x: 10; y: 42; width: parent.width - 20
    Repeater {
      model: gadget.list.length
      Press {
        id: row
        required property int index
        readonly property var one: gadget.list[index] || ({ id: 0, title: "", days: [] })
        readonly property int streak: Keep.streak(one)
        width: parent.width; height: 32; radius: 10; activeFocusOnTab: !gadget.preview; onClicked: Keep.markHabit(one.id, Store.today)
        Label { x: 8; height: parent.height; width: parent.width - 38 - 126 - 16; text: row.one.title }
        Row {
          anchors.right: parent.right; anchors.rightMargin: 38; height: parent.height
          Repeater {
            model: gadget.week
            Item {
              required property string modelData
              required property int index
              readonly property bool done: row.one.days.indexOf(modelData) >= 0
              width: 18; height: row.height
              Check { anchors.centerIn: parent; width: parent.index === 6 ? 14 : 10; height: width; tick: false; on: parent.done; near: parent.index === 6 && row.hovered; ring: parent.index === 6 ? Look.dim : Look.line }
            }
          }
        }
        Roll { anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; text: row.streak || ""; size: 12; color: row.streak > 2 ? Look.accent : Look.dim }
      }
    }
  }
  Field {
    id: add
    visible: gadget.field; x: 14; y: parent.height - 48; width: parent.width - 28; height: 36; size: 13; icon: "󰐕"; hint: Store.t("g.habits.hint")
    onAccepted: if (Keep.addHabit(text)) { text = ""; gadget.writing = false; input.focus = false }
    input.Keys.onEscapePressed: { gadget.writing = false; input.focus = false }
    MouseArea { anchors.fill: parent; visible: !gadget.typing && !gadget.preview; cursorShape: Qt.IBeamCursor; onClicked: gadget.write() }
  }
}
