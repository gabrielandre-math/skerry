import QtQuick
import "."

// One answer to a question.
Press {
  id: key
  property string text: ""
  property bool main: false
  property bool crit: false
  property bool can: true
  enabled: can; opacity: can ? 1 : 0.4
  width: Math.max(84, word.implicitWidth + 32); height: 34; radius: 17
  base: crit ? Look.crit : main ? Look.accent : Look.fill
  hover: crit ? Qt.darker(Look.crit, 1.12) : main ? Qt.darker(Look.accent, 1.1) : Look.fillHover
  Behavior on opacity { NumberAnimation { duration: Pace.tint } }
  Label { id: word; anchors.centerIn: parent; text: key.text; font.weight: key.main || key.crit ? Font.DemiBold : Font.Medium; color: key.crit ? "#ffffff" : key.main ? Look.accentText : Look.text }
}
