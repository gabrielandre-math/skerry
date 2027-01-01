import QtQuick
import Quickshell
import qs.Commons as Commons
import "Kit"

// What is going on and what has just been done, over the foot of the files: a card for each long job, and a word that can be
// taken back.
Item {
  id: news
  required property var app
  required property var works
  readonly property var long: works.jobs.filter(function(j) { return j.slow })
  property var note: null
  // { text, bad, undo }
  function say(n) { note = n; page = n; hush.interval = n.bad ? 9000 : n.undo ? 7000 : 3500; hush.restart(); if (!Commons.Style.reduceMotion) { bump.jump(0.96); bump.running = true } }
  property var page: ({ text: "" })
  Timer { id: hush; running: false; onTriggered: if (hover.hovered) restart(); else news.note = null }

  Rectangle {
    id: pill
    anchors.horizontalCenter: parent.horizontalCenter
    readonly property real least: says.implicitWidth + 32 + (back.visible ? back.width + 6 : 0) + (news.page.bad ? 24 : 0)
    y: parent.height - (height + 14) * rise.value - (cards.height > 0 && news.width < 760 ? (cards.height + 8) * rise.value : 0)
    width: Math.min(parent.width - 32, least); height: 38; radius: 19; color: Look.solid; border.width: 1; border.color: Look.line
    visible: rise.value > 0.01; opacity: Math.min(1, rise.value * 1.4); scale: bump.value
    Spring { id: rise; target: news.note && !news.app.aimed ? 1 : 0; kind: target ? Pace.open : Pace.close }
    Spring { id: bump; target: 1; value: 1; kind: Pace.press }
    HoverHandler { id: hover }
    Glyph { visible: news.page.bad === true; x: 14; width: 18; height: parent.height; text: "󰀦"; font.pixelSize: 15; color: Look.warn }
    Label { id: says; x: news.page.bad ? 40 : 16; width: parent.width - x - 16 - (back.visible ? back.width + 2 : 0); height: parent.height; text: news.page.text; elide: Text.ElideMiddle }
    Press { id: back; visible: news.page.undo === true && news.app.canUndo; anchors.right: parent.right; anchors.rightMargin: 5; y: 5; width: word.implicitWidth + 22; height: 28; radius: 14; base: Look.fill; activeFocusOnTab: false; onClicked: { news.note = null; news.app.takeBack() } Label { id: word; anchors.centerIn: parent; text: news.app.t("undo"); font.pixelSize: 12; font.weight: Font.DemiBold } }
  }

  Column {
    id: cards
    anchors.right: parent.right; anchors.rightMargin: 14; anchors.bottom: parent.bottom; anchors.bottomMargin: 14; spacing: 8
    width: Math.min(320, parent.width - 28)
    move: Transition { enabled: !Commons.Style.reduceMotion; NumberAnimation { properties: "y"; duration: Pace.turn; easing.type: Easing.OutCubic } }
    Repeater {
      model: ScriptModel { values: news.long.map(function(j) { return j.id }) }
      Rectangle {
        id: card
        required property int modelData
        property var j: ({ kind: "", at: 0, of: 0, done: 0, all: 0, name: "", rate: 0 })
        readonly property var now: news.works.jobs.find(function(x) { return x.id === modelData })
        onNowChanged: if (now) j = now
        readonly property real part: j.of > 0 ? j.at / j.of : j.all > 0 ? j.done / j.all : 0
        readonly property bool asks: news.works.asks.some(function(a) { return a.job === modelData })
        width: cards.width; height: 84; radius: 18; color: Look.solid; border.width: 1; border.color: Look.line
        opacity: come.value; scale: 0.92 + 0.08 * come.value; transform: Translate { x: (1 - come.value) * 30 }
        Spring { id: come; from: 0; target: 1; kind: Pace.open }
        Label { x: 16; y: 12; width: parent.width - 60; text: news.app.jobWord(card.j); font.weight: Font.Medium; elide: Text.ElideMiddle }
        Label { x: 16; y: 32; width: parent.width - 60; font.pixelSize: 11; color: Look.dim; elide: Text.ElideMiddle; text: card.j.stopping ? news.app.t("fm.stopping") : card.asks ? news.app.t("fm.waits") : card.j.name }
        Press { anchors.right: parent.right; anchors.rightMargin: 10; y: 10; width: 28; height: 28; radius: 10; tip: "stop"; enabled: !card.j.stopping; opacity: enabled ? 1 : 0.4; onClicked: news.works.stop(card.modelData); Glyph { anchors.fill: parent; text: "󰅖"; font.pixelSize: 14; color: Look.dim } }
        Rectangle {
          x: 16; y: 53; width: parent.width - 32; height: 5; radius: 2.5; color: Look.line; clip: true
          Rectangle { height: 5; radius: 2.5; width: Math.max(5, parent.width * fill.value); color: card.asks ? Look.warn : Look.accent; Spring { id: fill; target: card.part; kind: Pace.fill; rest: 0.002 } }
        }
        Label { x: 16; y: 62; width: parent.width - 32; font.pixelSize: 11; color: Look.dim; font.features: ({ tnum: 1 }); text: card.asks ? "" : news.app.jobRest(card.j) }
      }
    }
  }
}
