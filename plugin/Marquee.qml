import QtQuick
import qs.Commons
import "."

// One line that walks to its end and back when it does not fit.
Item {
  id: line
  property string text: ""
  property int size: 13
  property int weight: Font.Normal
  property color color: Look.text
  property bool walking: true
  implicitHeight: words.implicitHeight; implicitWidth: words.implicitWidth
  clip: true
  readonly property real extra: Math.max(0, words.implicitWidth - width)
  readonly property bool walks: walking && visible && extra > 2 && !Style.reduceMotion && !Look.prefs.calm
  // A new line comes up where the other was.
  property string here: ""
  property string gone: ""
  onTextChanged: { if (here !== "" && visible && !Style.reduceMotion) { gone = here; pass.jump(0); pass.running = true } here = text; words.x = 0; if (walks) walk.restart() }
  Spring { id: pass; value: 1; target: 1; kind: Pace.swap; onRunningChanged: if (!running) line.gone = "" }
  Label { visible: line.gone !== ""; width: line.width; height: line.height; text: line.gone; color: line.color; font: words.font; opacity: Math.max(0, 1 - pass.value * 2); y: -8 * pass.value }
  onWalksChanged: if (!walks) words.x = 0
  Label { id: words; width: line.walks ? implicitWidth : line.width; height: line.height; text: line.text; color: line.color; font.pixelSize: line.size; font.weight: line.weight; opacity: line.gone === "" ? 1 : Math.max(0, pass.value * 1.5 - 0.5); y: line.gone === "" ? 0 : 8 * (1 - pass.value) }
  SequentialAnimation {
    id: walk
    running: line.walks; loops: Animation.Infinite
    PauseAnimation { duration: 1800 }
    NumberAnimation { target: words; property: "x"; to: -line.extra; duration: 500 + line.extra * 24; easing.type: Easing.InOutSine }
    PauseAnimation { duration: 1400 }
    NumberAnimation { target: words; property: "x"; to: 0; duration: 420 + line.extra * 8; easing.type: Easing.InOutSine }
  }
}
