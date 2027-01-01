import QtQuick
import "."

// The hour where other people are.
Item {
  id: gadget
  property bool preview: false
  property bool writing: false
  readonly property bool typing: add.input.activeFocus
  signal wantsKeys()
  readonly property var list: Keep.zones
  readonly property bool field: writing || !list.length
  readonly property int here: -Store.now.getTimezoneOffset()
  implicitHeight: list.length && field ? 156 : 104
  function write() { writing = true; wantsKeys(); add.input.forceActiveFocus() }
  readonly property var offers: (list.length < 4 ? [["󰐕", Store.t("g.world.new"), write]] : []).concat(list.map(function(z) { return ["󰅖", Store.t("g.drop.one").replace("%1", z.name), function() { Keep.dropZone(z.name) }] }))
  function shifted(z) { var s = Keep.shifts[z.zone]; return s === undefined ? null : new Date(Store.now.getTime() + (s - here) * 60000) }
  // Sleeping hours are told by the ink.
  function asleep(d) { return d.getHours() < 7 || d.getHours() >= 23 }
  function apart(z) { var m = Keep.shifts[z.zone] - here, h = Math.round(Math.abs(m) / 6) / 10, d = shifted(z), other = d.getDate() !== Store.now.getDate(); return (m === 0 ? Store.t("g.world.same") : (m > 0 ? "+" : "−") + Store.locale.toString(h, "f", h % 1 ? 1 : 0) + " h") + (other ? ", " + Store.locale.toString(d, "ddd") : "") }
  Row {
    x: 8; y: 14; width: parent.width - 16
    Repeater {
      model: gadget.list.length
      Column {
        id: place
        required property int index
        readonly property var one: gadget.list[index] || ({ name: "", zone: "" })
        readonly property var at: gadget.shifted(one)
        width: parent.width / Math.max(1, gadget.list.length); spacing: 2
        Label { width: parent.width - 8; x: 4; horizontalAlignment: Text.AlignHCenter; text: place.one.name; font.pixelSize: 12; font.weight: Font.DemiBold }
        Item { width: parent.width; height: 36; Roll { anchors.centerIn: parent; text: place.at ? Qt.formatTime(place.at, "HH:mm") : ""; family: Look.display; size: gadget.list.length > 3 ? 24 : 30; weight: Font.Light; color: place.at && gadget.asleep(place.at) ? Look.dim : Look.text } }
        Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: place.at ? gadget.apart(place.one) : ""; font.pixelSize: 11; color: Look.dim }
      }
    }
  }
  Label { visible: !gadget.list.length; x: 18; y: 15; text: Store.t("g.is.world"); font.pixelSize: 14; font.weight: Font.DemiBold }
  Field {
    id: add
    visible: gadget.field; x: 14; y: parent.height - 50; width: parent.width - 28; height: 36; size: 13; icon: "󰐕"; hint: Keep.lost ? Store.t("g.world.lost").replace("%1", Keep.lost) : Store.t("g.world.hint")
    onAccepted: { if (Keep.addZone(text, "")) { gadget.writing = false; input.focus = false } text = "" }
    input.Keys.onEscapePressed: { gadget.writing = false; input.focus = false }
    MouseArea { anchors.fill: parent; visible: !gadget.typing && !gadget.preview; cursorShape: Qt.IBeamCursor; onClicked: gadget.write() }
  }
}
