import QtQuick
import Quickshell
import "."

// What the assistant has for the person, at a glance: on the desktop, and under the pointer in the bar. It says first, in a
// sentence, how things are; then come the things themselves, each one to be opened or put away right here.
Item {
  id: aide
  property int most: 3
  // It speaks: the sentence comes in larger letters and the things with a line about each.
  property bool spoken: false
  // The height there is for it: with less, fewer things show.
  property real room: 9999
  // In the bar its things stand on a block, as in the other cards there.
  property bool block: false
  readonly property int edge: block ? 4 : 0
  signal wanted()
  // The conversation that came out of here is open.
  property bool open: false
  function pick(one) { Services.chosen = one; wanted() }
  function t(k) { return Store.t("as." + k) }
  readonly property var things: Services.matters
  readonly property int fits: Math.max(1, Math.min(most, Math.floor((room - 250) / 66)))
  readonly property var shown: things.slice(0, fits)
  readonly property var speech: Services.speech
  readonly property bool going: speech.kind === "busy"
  implicitHeight: all.height + 30

  Column {
    id: all
    x: 18; y: 15; width: parent.width - 36; spacing: 10
    Item {
      width: parent.width; height: 34
      Sigil { id: logo; anchors.verticalCenter: parent.verticalCenter; size: 27; busy: Services.busy > 0; calling: Services.fresh > 0 || Services.waiting > 0 }
      Column {
        x: 40; anchors.verticalCenter: parent.verticalCenter; width: parent.width - x; spacing: 1
        Label { width: parent.width; text: Services.name; font.pixelSize: 14; font.weight: Font.DemiBold }
        Label {
          width: parent.width; font.pixelSize: 11; color: Look.dim
          text: aide.open ? aide.t("out") : Services.busy ? aide.t(Services.busy === 1 ? "busy.one" : "busy").replace("%1", Services.busy) : aide.speech.kind === "answer" ? aide.t("say.answer") : aide.speech.at ? aide.t("say.at").replace("%1", Services.when(aide.speech.at)) : aide.t("ready")
        }
      }
    }

    // ---- what it says
    Item {
      width: parent.width; height: voice.height + (aide.going ? 0 : 2)
      Behavior on height { NumberAnimation { duration: Pace.turn; easing.type: Easing.OutCubic } }
      Beat { id: beat; visible: aide.going; on: aide.going; y: 8 }
      Label {
        id: voice
        property string next: aide.speech.text
        x: aide.going ? beat.width + 10 : 0; width: parent.width - x
        wrapMode: Text.Wrap; maximumLineCount: aide.spoken ? 6 : 4; lineHeight: 1.18; verticalAlignment: Text.AlignTop
        font.pixelSize: aide.spoken ? 14 : 13; font.weight: Font.Medium
        color: aide.speech.kind === "asks" ? Look.accent : Look.text
        // One sentence gives way to the next.
        Component.onCompleted: text = next
        onNextChanged: if (visible && text !== "" && text !== next) turn.restart(); else text = next
        SequentialAnimation {
          id: turn
          NumberAnimation { target: voice; property: "opacity"; to: 0; duration: Pace.ms(110) }
          ScriptAction { script: voice.text = voice.next }
          NumberAnimation { target: voice; property: "opacity"; to: 1; duration: Pace.turn; easing.type: Easing.OutCubic }
        }
      }
      MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: aide.wanted() }
    }

    // ---- the things themselves
    ListView {
      id: list
      width: parent.width + (aide.block ? 8 : 20); x: aide.block ? -4 : -10; topMargin: aide.block ? 6 : 0; bottomMargin: topMargin; height: count > 0 ? contentHeight + 2 * topMargin : 0; interactive: false
      Rectangle { parent: list; z: -1; anchors.fill: parent; visible: aide.block; radius: 18; color: Look.fill }
      visible: count > 0 || height > 1
      Behavior on height { NumberAnimation { duration: Pace.turn; easing.type: Easing.OutCubic } }
      model: ScriptModel { values: aide.shown.map(function(i) { return Services.keyOf(i) }) }
      delegate: Item {
        id: row
        required property string modelData
        readonly property var found: aide.things.find(function(i) { return Services.keyOf(i) === row.modelData }) || null
        property var kept: ({})
        onFoundChanged: if (found) kept = found
        width: list.width; height: thing.height
        Matter {
          id: thing
          x: 10; width: parent.width - 20; brief: true; spoken: aide.spoken; one: row.found || row.kept
          lit: aide.open && !!Services.chosen && Services.keyOf(Services.chosen) === row.modelData
          opacity: aide.open && !lit ? 0.55 : 1
          onPicked: aide.pick(one)
        }
      }
      remove: Transition { ParallelAnimation { NumberAnimation { property: "opacity"; to: 0; duration: Pace.tint } NumberAnimation { property: "x"; to: 46; duration: Pace.fade; easing.type: Easing.InCubic } } }
      displaced: Room {}
      add: Arrive {}
    }
    Link { visible: aide.things.length > aide.shown.length; text: aide.t("say.more").replace("%1", aide.things.length - aide.shown.length); onClicked: aide.wanted() }

    // ---- talking to it. With the conversation open, here is what it is at.
    Press {
      x: -aide.edge; width: parent.width + 2 * aide.edge; height: aide.block ? 40 : 36; radius: height / 2; base: Look.fill; onClicked: aide.wanted()
      Label { x: 14; height: parent.height; width: parent.width - 28 - marks.width; font.pixelSize: 12; color: Look.dim; text: aide.t("say"); opacity: aide.open ? 0 : 1; Behavior on opacity { NumberAnimation { duration: Pace.fade } } }
      Row {
        id: marks
        opacity: aide.open ? 0 : 1; Behavior on opacity { NumberAnimation { duration: Pace.fade } }
        anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 7
        Repeater { model: Services.links.filter(function(l, i, all) { return l.state === "on" && Services.conf.links[l.key + " " + l.id] && all.findIndex(function(o) { return o.id === l.id && Services.conf.links[o.key + " " + o.id] }) === i }).slice(0, 5); ServiceMark { required property var modelData; service: modelData.id; size: 14 } }
      }
      Item {
        anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14
        opacity: aide.open ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Pace.fade } }
        readonly property bool busy: Services.task !== ""
        Label { id: now; height: parent.height; width: parent.width - (parent.busy ? 34 : ok.visible ? 24 : 0); font.pixelSize: 12; text: parent.busy ? Services.task : Services.last ? Services.last.ask : aide.t("there"); color: parent.busy ? Look.text : Look.dim }
        Beat { visible: parent.busy && aide.open; on: visible; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter }
        Glyph { id: ok; visible: !parent.busy && !!Services.last && !Services.going(Services.last); anchors.right: parent.right; height: parent.height; text: "\u{f012c}"; font.pixelSize: 14; color: Look.accent }
      }
    }
  }
}
