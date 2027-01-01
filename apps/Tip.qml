import QtQuick
import QtQuick.Controls.Basic as C
import "Kit"

// The name of a button, in the look of everything else.
C.ToolTip {
  id: tip
  delay: 500; margins: 8; padding: 0
  contentItem: Label { text: tip.text; font.pixelSize: 12; leftPadding: 10; rightPadding: 10; topPadding: 6; bottomPadding: 6 }
  background: Rectangle { radius: 10; color: Qt.tint(Look.solid, Look.fillHover); border.color: Look.line }
  enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Pace.tint } }
  exit: Transition { NumberAnimation { property: "opacity"; to: 0; duration: Pace.ms(90) } }
}
