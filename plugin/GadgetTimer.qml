import QtQuick
import "Parse.js" as Parse
import "."

Item {
  id: gadget
  implicitHeight: 158
  property bool preview: false
  property int minutes: Look.prefs.focus || 25
  readonly property var timer: preview ? null : Store.timer
  function by(n) { minutes = Math.max(5, Math.min(120, minutes + n)) }
  // ---- waiting
  Item {
    anchors.fill: parent; visible: opacity > 0; opacity: gadget.timer ? 0 : 1; Behavior on opacity { NumberAnimation { duration: Pace.fade } }
    Label { x: 18; y: 15; width: parent.width - 36 - sum.width; text: Store.t("g.timer"); font.pixelSize: 13; font.weight: Font.DemiBold }
    Label { id: sum; anchors.right: parent.right; anchors.rightMargin: 18; y: 16; text: Keep.focused ? Hints.span(Keep.focused) : ""; font.pixelSize: 12; color: Look.accent; font.features: ({ tnum: 1 }) }
    Roll { anchors.horizontalCenter: parent.horizontalCenter; y: 44; text: gadget.minutes; family: Look.display; size: 38; weight: Font.Light }
    Press { tip: "less"; x: 14; y: 52; width: 30; height: 30; radius: 15; activeFocusOnTab: !gadget.preview; repeats: true; enabled: gadget.minutes > 5; opacity: enabled ? 1 : 0.35; onClicked: function(m) { gadget.by(m.modifiers & Qt.ShiftModifier || Store.shifted ? -50 : -5) } Glyph { anchors.fill: parent; text: "\u{f0374}"; font.pixelSize: 16; color: Look.dim } }
    Press { tip: "more"; x: parent.width - 44; y: 52; width: 30; height: 30; radius: 15; activeFocusOnTab: !gadget.preview; repeats: true; enabled: gadget.minutes < 120; opacity: enabled ? 1 : 0.35; onClicked: function(m) { gadget.by(m.modifiers & Qt.ShiftModifier || Store.shifted ? 50 : 5) } Glyph { anchors.fill: parent; text: "\u{f0415}"; font.pixelSize: 16; color: Look.dim } }
    Act { strong: true; x: 14; y: parent.height - 48; width: parent.width - 28; height: 34; radius: 17; activeFocusOnTab: !gadget.preview; size: 13; weight: Font.DemiBold; text: Store.t("g.timer.go"); onClicked: { if (gadget.minutes !== (Look.prefs.focus || 25)) Look.choose("focus", gadget.minutes); Store.startTimer(gadget.minutes, true) } }
  }
  // ---- running
  Item {
    anchors.fill: parent; visible: opacity > 0; opacity: gadget.timer ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Pace.fade } }
    Ring { anchors.centerIn: parent; width: 122; height: 122; thickness: 7; value: gadget.timer ? Store.left / gadget.timer.total : 0 }
    Roll { anchors.horizontalCenter: parent.horizontalCenter; y: 54; text: Parse.clock(Math.ceil(Store.left)); family: Look.display; size: 26; weight: Font.Medium }
    Act { anchors.horizontalCenter: parent.horizontalCenter; y: 88; pad: 20; height: 24; radius: 12; activeFocusOnTab: !gadget.preview; size: 12; ink: Look.dim; text: Store.t("timer.stop"); onClicked: Store.stopTimer() }
  }
}
