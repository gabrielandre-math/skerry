import QtQuick
import qs.Commons
import "."

// A sentence that is said: its words come in one after the other. Another sentence takes its place the same way.
Flow {
  id: speech
  property string text: ""
  property real size: 24
  // Milliseconds between two words.
  property int pace: 38
  readonly property int lasts: 360 + words.length * pace
  readonly property bool speaking: saying.running || change.running
  // Until then it holds its breath.
  property bool going: true
  property string held: ""
  property real said: 0
  readonly property var words: held.split(/\s+/).filter(Boolean).slice(0, 60)
  spacing: 0
  Accessible.role: Accessible.StaticText; Accessible.name: held
  function begin() { held = text; if (Style.reduceMotion) { said = 1; return } said = 0; saying.restart() }
  onGoingChanged: if (going) begin(); else { saying.stop(); said = 0 }
  onTextChanged: if (!going || held === "") held = text; else if (text !== held) change.restart()
  Component.onCompleted: { held = text; if (going) begin() }
  NumberAnimation { id: saying; target: speech; property: "said"; from: 0; to: 1; duration: speech.lasts }
  SequentialAnimation {
    id: change
    NumberAnimation { target: speech; property: "opacity"; to: 0; duration: Pace.fade }
    ScriptAction { script: { speech.said = 0; speech.opacity = 1; speech.begin() } }
  }
  FontMetrics { id: type; font.family: Look.display; font.pixelSize: speech.size; font.weight: Font.Medium }
  Repeater {
    model: speech.words
    Text {
      id: word
      required property string modelData
      required property int index
      readonly property real here: { var x = Math.max(0, Math.min(1, (speech.said * speech.lasts - index * speech.pace) / 360)); return 1 - Math.pow(1 - x, 3) }
      width: implicitWidth + type.advanceWidth(" "); height: Math.round(speech.size * 1.42)
      text: modelData; textFormat: Text.PlainText; color: Look.text; font: type.font; verticalAlignment: Text.AlignVCenter
      opacity: here; transform: Translate { y: (1 - word.here) * speech.size * 0.42 }
    }
  }
}
