import QtQuick
import QtQuick.Shapes
import Quickshell
import "."

// The top edge of a window of ours: the Mac's three buttons and a strip to hold the window by, all on the window's
// own glass. Goes under everything else, so what stands on it keeps its clicks.
Item {
  id: edge
  required property var window
  // The line the buttons are centered on.
  property real middle: 26
  readonly property bool front: Window.active
  width: parent.width; height: middle * 2

  function zoom() { Quickshell.execDetached(["hyprctl", "dispatch", 'hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" })']) }
  function put(what) {
    if (what === "close") Qt.quit()
    else if (what === "minimize") Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/skerry", "minimize"])
    else zoom()
  }

  DragHandler { target: null; acceptedButtons: Qt.LeftButton; onActiveChanged: if (active) edge.window.startSystemMove() }
  TapHandler { acceptedButtons: Qt.LeftButton; onDoubleTapped: edge.zoom() }

  Row {
    x: 12; y: edge.middle - height / 2; spacing: 8
    HoverHandler { id: near; margin: 4 }
    Repeater {
      model: [["close", "#ff5f57"], ["minimize", "#febc2e"], ["maximize", "#28c840"]]
      Item {
        id: dot
        required property var modelData
        readonly property string kind: modelData[0]
        width: 13; height: 13
        Rectangle {
          anchors.fill: parent; radius: width / 2; antialiasing: true
          color: !edge.front && !near.hovered ? "#998f95a4" : area.containsPress ? Qt.darker(dot.modelData[1], 1.35) : dot.modelData[1]
          Behavior on color { id: tone; enabled: !(tone.targetValue && Qt.colorEqual(tone.targetValue, Qt.darker(dot.modelData[1], 1.35))); ColorAnimation { duration: Pace.tint } }
        }
        Shape {
          anchors.fill: parent; opacity: near.hovered ? 0.65 : 0; preferredRendererType: Shape.CurveRenderer
          Behavior on opacity { NumberAnimation { duration: Pace.tint } }
          ShapePath {
            strokeWidth: dot.kind === "maximize" ? 0 : 1.5; strokeColor: dot.kind === "maximize" ? "transparent" : "#000000"; fillColor: dot.kind === "maximize" ? "#000000" : "transparent"; capStyle: ShapePath.RoundCap
            PathMultiline {
              paths: dot.kind === "close" ? [[Qt.point(4.2, 4.2), Qt.point(8.8, 8.8)], [Qt.point(8.8, 4.2), Qt.point(4.2, 8.8)]]
                : dot.kind === "minimize" ? [[Qt.point(3.4, 6.5), Qt.point(9.6, 6.5)]]
                : [[Qt.point(3.8, 3.8), Qt.point(8, 3.8), Qt.point(3.8, 8), Qt.point(3.8, 3.8)], [Qt.point(9.2, 9.2), Qt.point(5, 9.2), Qt.point(9.2, 5), Qt.point(9.2, 9.2)]]
            }
          }
        }
        MouseArea { id: area; anchors.fill: parent; anchors.margins: -4; onClicked: edge.put(dot.kind) }
      }
    }
  }
}
