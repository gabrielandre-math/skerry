import QtQuick
import "."

// Something the assistant put together and keeps up to date, when it was asked to.
Item {
  id: gadget
  property string board: ""
  property bool preview: false
  readonly property var one: Keep.boards.find(function(b) { return b.id === gadget.board }) || null
  readonly property bool shown: !!one
  // A routine of the same name is what renews it.
  readonly property var routine: one ? Services.routines.find(function(r) { return Keep.flat(r.words) === Keep.flat(gadget.one.title) }) || null : null
  readonly property int age: one ? Math.max(0, Math.floor((Store.now.getTime() / 1000 - one.at) / 60)) : 0
  readonly property bool old: !!routine && routine.every > 0 && age > routine.every * 2 + 10
  implicitHeight: body.height + 58
  readonly property var offers: [["󰑐", Store.t("g.board.renew"), renew], ["󰅖", Store.t("g.board.erase"), function() { Keep.dropBoard(gadget.board) }]]
  function renew() { if (routine) Services.run(["assistant", "now", "routine", routine.id]); else if (one) Services.send(Store.t("g.board.ask").replace("%1", one.title)) }
  Label { x: 18; y: 15; width: parent.width - 36 - since.width - 10; text: gadget.one ? gadget.one.title : ""; font.pixelSize: 14; font.weight: Font.DemiBold }
  Label { id: since; anchors.right: parent.right; anchors.rightMargin: 18; y: 17; font.pixelSize: 11; color: gadget.old ? Look.warn : Look.dim; text: gadget.age < 2 ? Store.t("g.link.now") : Hints.span(gadget.age > 1440 ? 0 : gadget.age).replace(/^0 min$/, Math.floor(gadget.age / 1440) + " d") }
  Column {
    id: body
    x: 18; y: 42; width: parent.width - 36; spacing: 8
    Label { visible: text !== ""; width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 6; lineHeight: 1.15; text: gadget.one ? gadget.one.text : "" }
    Repeater { model: gadget.one ? gadget.one.shows : []; Item { required property var modelData; width: body.width; height: pic.height - 20; Figure { id: pic; x: -16; y: -10; width: parent.width + 32; one: parent.modelData; color: "transparent" } } }
  }
}
