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
  onTextChanged: { words.x = 0; if (walks) walk.restart() }
  onWalksChanged: if (!walks) words.x = 0
  Label { id: words; width: line.walks ? implicitWidth : line.width; height: line.height; text: line.text; color: line.color; font.pixelSize: line.size; font.weight: line.weight }
  SequentialAnimation {
    id: walk
    running: line.walks; loops: Animation.Infinite
    PauseAnimation { duration: 1800 }
    NumberAnimation { target: words; property: "x"; to: -line.extra; duration: 500 + line.extra * 24; easing.type: Easing.InOutSine }
    PauseAnimation { duration: 1400 }
    NumberAnimation { target: words; property: "x"; to: 0; duration: 420 + line.extra * 8; easing.type: Easing.InOutSine }
  }
}
