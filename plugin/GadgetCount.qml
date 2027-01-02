import QtQuick
import "."

// How many days are left. With more than one, a touch goes on to the next.
Item {
  id: gadget
  implicitHeight: 158
  property bool preview: false
  property int at: 0
  property bool writing: false
  readonly property bool typing: add.input.activeFocus
  signal wantsKeys()
  readonly property var all: Keep.ahead
  readonly property var one: all.length ? all[at % all.length] : null
  readonly property int togo: one ? Keep.daysTo(one.day) : 0
  readonly property bool blank: !one || writing
  function pressed() { if (!one) write(); else if (all.length > 1) at = (at + 1) % all.length }
  function write() { writing = true; wantsKeys(); add.input.forceActiveFocus() }
  readonly property var offers: [["󰐕", Store.t("g.count.new"), write]].concat(one ? [["󰅖", Store.t("g.count.drop"), function() { Keep.dropCount(gadget.one.id) }]] : [])
  onTogoChanged: turn.jump(0.6)
  onOneChanged: { turn.jump(0.6); turn.running = true }
  Spring { id: turn; target: 1; kind: Pace.move }
  Label { x: 18; y: 15; width: parent.width - 36; text: gadget.blank ? Store.t("g.is.count") : gadget.one.title; font.pixelSize: 13; font.weight: Font.DemiBold }
  Item {
    visible: !gadget.blank; anchors.fill: parent; opacity: turn.value; scale: 0.94 + 0.06 * turn.value
    Label { x: 17; y: 38; width: parent.width - 34; text: gadget.togo === 0 ? Store.t("g.agenda.today") : gadget.togo; font.family: Look.display; font.pixelSize: gadget.togo === 0 ? 34 : 52; font.weight: Font.Light; font.features: ({ tnum: 1 }); color: gadget.togo <= 3 ? Look.accent : Look.text }
    Label { visible: gadget.togo > 0; x: 18; y: 99; text: Store.t(gadget.togo === 1 ? "g.count.day" : "g.count.days"); font.pixelSize: 13; font.weight: Font.Medium }
    Label { x: 18; y: 123; width: parent.width - 36 - dots.width; text: gadget.one ? Store.locale.toString(new Date(gadget.one.day + "T12:00"), gadget.one.day.slice(0, 4) === Store.today.slice(0, 4) ? Store.dayForm : Store.brief(Store.t("cal.full"))) : ""; font.pixelSize: 12; color: Look.dim }
  }
  Row { id: dots; visible: !gadget.blank && gadget.all.length > 1; anchors.right: parent.right; anchors.rightMargin: 18; y: 129; spacing: 4; Repeater { model: Math.min(5, gadget.all.length); Rectangle { required property int index; width: 5; height: 5; radius: 2.5; color: index === gadget.at % gadget.all.length ? Look.text : Look.faint } } }
  Label { visible: gadget.blank; x: 18; y: 40; width: parent.width - 36; height: 52; wrapMode: Text.WordWrap; verticalAlignment: Text.AlignTop; maximumLineCount: 3; text: Store.t("g.count.hint"); font.pixelSize: 12; color: Look.dim }
  Field {
    id: add
    visible: gadget.blank; x: 12; y: 108; width: parent.width - 24; height: 36; size: 13; hint: Store.t("g.count.sample")
    onAccepted: if (Keep.addCount(text, "")) { text = ""; gadget.writing = false; gadget.at = 0; input.focus = false }
    input.Keys.onEscapePressed: { gadget.writing = false; input.focus = false }
    MouseArea { anchors.fill: parent; visible: !gadget.typing && !gadget.preview; cursorShape: Qt.IBeamCursor; onClicked: gadget.write() }
  }
}
