import QtQuick
import "."

// Asked inside a menu before the trash is emptied. The way back is the one at hand.
Item {
  id: ask
  property bool sure: false
  readonly property var held: Pail.held
  signal answered(bool yes)
  implicitHeight: 128
  function key(e) {
    e.accepted = true
    if (e.key === Qt.Key_Right) sure = true
    else if (e.key === Qt.Key_Left) sure = false
    else if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) sure = !sure
    else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && !e.isAutoRepeat) answered(sure)
    else if (e.key === Qt.Key_Escape) answered(false)
    else e.accepted = false
  }
  Label { x: 11; y: 12; width: parent.width - 22; text: Store.t("desk.empty.ask"); font.pixelSize: 15; font.weight: Font.DemiBold }
  Label { x: 11; y: 36; width: parent.width - 22; wrapMode: Text.Wrap; maximumLineCount: 2; lineHeight: 1.05; font.pixelSize: 12; color: Look.dim; text: { var h = ask.held; return h ? Store.t("desk.empty.what").arg(h.items === 1 ? Store.t("desk.item") : Store.t("desk.items").arg(h.items.toLocaleString(Store.locale, "f", 0))).arg(Store.bytes(h.size)) : "" } }
  Row {
    x: 11; y: 82; spacing: 8
    Repeater {
      model: [false, true]
      Press {
        id: side
        required property bool modelData
        width: (ask.width - 30) / 2; height: 34; radius: 17; activeFocusOnTab: false
        base: modelData ? Look.crit : Look.fill; hover: modelData ? Qt.darker(Look.crit, 1.12) : Look.fillHover
        onClicked: ask.answered(modelData)
        Rectangle { visible: ask.sure === side.modelData; anchors.fill: parent; anchors.margins: -3; radius: 20; color: "transparent"; border.width: 2; border.color: Look.accent }
        Label { anchors.centerIn: parent; text: Store.t(side.modelData ? "desk.empty.yes" : "desk.cancel"); font.weight: Font.DemiBold; color: side.modelData ? "#ffffff" : Look.text }
      }
    }
  }
}
