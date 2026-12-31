import QtQuick
import Quickshell
import Quickshell.Wayland
import "."

// While the group is dragged: the outline of the place where it will land.
PanelWindow {
  id: carry
  property bool active: false
  property string target: "right"
  property point at: Qt.point(0, 0)
  // What the dock takes from an edge.
  property var taken: function(edge) { return 0 }
  property real length: 400
  readonly property bool flat: target === "top" || target === "bottom"
  readonly property real w: flat ? length : Look.sideWidth
  readonly property bool bare: target === "top" && Look.prefs.menubar !== false
  readonly property real h: bare ? Look.menuHeight : flat ? Look.islandHeight : length

  visible: active || ghost.opacity > 0.01
  color: "transparent"
  exclusionMode: ExclusionMode.Ignore
  anchors { top: true; bottom: true; left: true; right: true }
  WlrLayershell.namespace: "skerry"
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
  mask: Region {}

  Spring { id: px; target: carry.target === "left" ? taken("left") + Look.sideMargin : carry.target === "right" ? carry.width - taken("right") - carry.w - Look.sideMargin : carry.bare ? carry.width - carry.w - 6 : (carry.width - carry.w) / 2; frequency: 26; damping: 0.82; rest: 0.1 }
  Spring { id: py; target: carry.target === "top" ? taken("top") + (carry.bare ? 0 : Look.sideMargin) : carry.target === "bottom" ? carry.height - taken("bottom") - carry.h : (carry.height - carry.h) / 2; frequency: 26; damping: 0.82; rest: 0.1 }
  Spring { id: pw; target: carry.w; frequency: 26; damping: 0.86; rest: 0.1 }
  Spring { id: ph; target: carry.h; frequency: 26; damping: 0.86; rest: 0.1 }

  Rectangle {
    id: ghost
    x: px.value; y: py.value; width: Math.max(1, pw.value); height: Math.max(1, ph.value)
    radius: Math.min(width, height) / 2
    color: Qt.alpha(Look.accent, 0.5)
    border.width: 2; border.color: Look.accent
    opacity: carry.active ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 130 } }
  }
  Rectangle {
    x: carry.at.x - 9; y: carry.at.y - 9; width: 18; height: 18; radius: 9
    color: Look.accent; opacity: ghost.opacity
  }
}
