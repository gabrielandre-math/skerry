import QtQuick
import "Parse.js" as Parse
import "."

Item {
  id: gadget
  implicitHeight: 158
  property bool preview: false
  property int minutes: 25
  readonly property var timer: preview ? null : Store.timer
  function by(n) { minutes = Math.max(5, Math.min(120, minutes + n)) }
  // ---- waiting
  Item {
    anchors.fill: parent; visible: opacity > 0; opacity: gadget.timer ? 0 : 1; Behavior on opacity { NumberAnimation { duration: 180 } }
    Label { x: 18; y: 15; width: parent.width - 36; text: Store.t("g.timer"); font.pixelSize: 13; font.weight: Font.DemiBold }
    Label { anchors.horizontalCenter: parent.horizontalCenter; y: 44; text: gadget.minutes; font.family: Look.display; font.pixelSize: 38; font.weight: Font.Light; font.features: ({ tnum: 1 }) }
    Press { x: 14; y: 52; width: 30; height: 30; radius: 15; activeFocusOnTab: false; onClicked: gadget.by(-5); Glyph { anchors.fill: parent; text: "\u{f0374}"; font.pixelSize: 16; color: Look.dim } }
    Press { x: parent.width - 44; y: 52; width: 30; height: 30; radius: 15; activeFocusOnTab: false; onClicked: gadget.by(5); Glyph { anchors.fill: parent; text: "\u{f0415}"; font.pixelSize: 16; color: Look.dim } }
    Press { x: 14; y: parent.height - 48; width: parent.width - 28; height: 34; radius: 17; activeFocusOnTab: false; base: Look.accent; hover: Qt.lighter(Look.accent, 1.08); onClicked: Store.startTimer(gadget.minutes, true); Label { anchors.centerIn: parent; text: Store.t("g.timer.go"); font.weight: Font.DemiBold; color: Look.accentText } }
  }
  // ---- running
  Item {
    anchors.fill: parent; visible: opacity > 0; opacity: gadget.timer ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 180 } }
    Ring { anchors.centerIn: parent; width: 122; height: 122; thickness: 7; value: gadget.timer ? Store.left / gadget.timer.total : 0 }
    Label { anchors.horizontalCenter: parent.horizontalCenter; y: 54; text: Parse.clock(Math.ceil(Store.left)); font.family: Look.display; font.pixelSize: 26; font.weight: Font.Medium; font.features: ({ tnum: 1 }) }
    Press { anchors.horizontalCenter: parent.horizontalCenter; y: 88; width: stop.implicitWidth + 20; height: 24; radius: 12; activeFocusOnTab: false; onClicked: Store.stopTimer(); Label { id: stop; anchors.centerIn: parent; font.pixelSize: 12; color: Look.dim; text: Store.t("timer.stop") } }
  }
}
