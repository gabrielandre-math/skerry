import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "."

// A window's picture carried by the pointer, over every monitor. Let go, the
// window comes to the workspace in front there.
Item {
  id: haul
  property var win: null
  // Where the pointer is, in the coordinates of the whole desktop.
  property point at: Qt.point(0, 0)
  readonly property bool active: win !== null
  readonly property var under: Quickshell.screens.filter(function(s) { return at.x >= s.x && at.x < s.x + s.width && at.y >= s.y && at.y < s.y + s.height })[0] || null
  visible: false
  // Given back, it goes to where it was taken from before it goes away.
  property point from: Qt.point(0, 0)
  property point parted: Qt.point(0, 0)
  readonly property bool homing: home.running
  function take(w, x, y) { home.stop(); from = at = Qt.point(x, y); win = w }
  function giveBack() { if (!win || homing) return; parted = at; home.restart() }
  NumberAnimation { id: home; property real way: 0; target: home; property: "way"; from: 0; to: 1; duration: Pace.ms(200); easing.type: Easing.OutCubic; onFinished: haul.win = null }
  Connections { target: home; function onWayChanged() { if (haul.homing) haul.at = Qt.point(haul.parted.x + (haul.from.x - haul.parted.x) * home.way, haul.parted.y + (haul.from.y - haul.parted.y) * home.way) } }
  Connections { target: Store; function onEscaped() { haul.giveBack() } }
  function drop(keep) {
    if (homing || !win) return
    if (!keep) { giveBack(); return }
    var w = win, m = under ? Hyprland.monitorFor(under) : null
    win = null
    if (w && m && m.activeWorkspace) Store.bring(w, m.activeWorkspace)
  }

  Variants {
    model: haul.active ? Quickshell.screens : []
    PanelWindow {
      id: air
      required property var modelData
      readonly property bool here: haul.under === modelData
      screen: modelData
      color: "transparent"
      exclusionMode: ExclusionMode.Ignore
      anchors { left: true; right: true; top: true; bottom: true }
      mask: Region {}
      WlrLayershell.namespace: "skerry-flight"
      WlrLayershell.layer: WlrLayer.Overlay
      Rectangle {
        anchors.fill: parent; anchors.margins: 10; radius: 18
        color: Qt.alpha(Look.accent, 0.08); border.width: 2; border.color: Qt.alpha(Look.accent, 0.7)
        opacity: air.here && !haul.homing ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Pace.fade } }
      }
      Item {
        x: haul.at.x - air.modelData.x - width / 2; y: haul.at.y - air.modelData.y - height / 2
        width: 250 * grab.value * (1 - 0.35 * (haul.homing ? home.way : 0)); opacity: haul.homing ? 1 - home.way * home.way : 1; height: width / Store.shape(haul.win)
        rotation: tilt.value
        ScreencopyView { anchors.fill: parent; captureSource: haul.win; live: true; constraintSize: Qt.size(parent.width, parent.height) }
        Rectangle { anchors.fill: parent; color: "transparent"; border.width: 1; border.color: Look.shine; radius: 8 }
      }
      Spring { id: grab; target: 1; kind: Pace.open; Component.onCompleted: { jump(0.7); running = true } }
    }
  }
  // It leans into the movement.
  property real last: 0
  onAtChanged: { tilt.target = Math.max(-7, Math.min(7, (at.x - last) * 0.5)); last = at.x; still.restart() }
  onActiveChanged: { last = at.x; tilt.jump(0) }
  Timer { id: still; interval: 70; onTriggered: tilt.target = 0 }
  Spring { id: tilt; target: 0; kind: Pace.arrive; rest: 0.02 }
}
