import QtQuick
import Quickshell
import Quickshell.Wayland
import "."

// Where a dragged window will land, in glass. The drag itself is followed by skerry/snap.lua.
PanelWindow {
  id: zone
  property rect goal: Qt.rect(0, 0, 100, 100)
  property bool on: false
  Connections {
    target: Store
    function onZoning(monitor, box) {
      if (!zone.screen || monitor !== zone.screen.name) { zone.on = false; return }
      if (!zone.on && glow.value < 0.05) [[left, box.x + box.width * 0.06], [top, box.y + box.height * 0.06], [wide, box.width * 0.88], [tall, box.height * 0.88]].forEach(function(s) { s[0].jump(s[1]) })
      zone.goal = box; zone.on = true
    }
  }

  visible: on || glow.value > 0.01
  color: "transparent"
  anchors { top: true; bottom: true; left: true; right: true }
  exclusionMode: ExclusionMode.Ignore
  // No blur behind it: the window in the hand has to be seen through it.
  WlrLayershell.namespace: "skerry-flight"
  WlrLayershell.layer: WlrLayer.Overlay
  mask: Region {}

  Spring { id: glow; target: zone.on ? 1 : 0; frequency: zone.on ? 26 : 30; damping: 0.95 }
  component Glide: Spring { frequency: 22; damping: 0.8; rest: 0.1 }
  Glide { id: left; target: zone.goal.x }
  Glide { id: top; target: zone.goal.y }
  Glide { id: wide; target: zone.goal.width }
  Glide { id: tall; target: zone.goal.height }
  Item {
    x: left.value; y: top.value; width: Math.max(1, wide.value); height: Math.max(1, tall.value)
    opacity: Math.max(0, Math.min(1, glow.value))
    Glass { anchors.fill: parent; radius: 20; tint: Qt.rgba(1, 1, 1, 0.22); deep: true; lens: false }
    Rectangle { anchors.fill: parent; radius: 20; color: Qt.alpha(Look.accent, 0.12); border.width: 1.5; border.color: Qt.rgba(1, 1, 1, 0.5) }
  }
}
