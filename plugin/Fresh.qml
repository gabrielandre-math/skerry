import QtQuick
import qs.Commons
import "."

// Something whose whole content changed where it stands: it comes in a little from the side it was asked from.
Item {
  id: fresh
  visible: false
  property Item target: parent
  property var on
  property int way: 1
  property bool sideways: true
  property real travel: 18
  property bool set: false
  Component.onCompleted: { target.transform = [slip]; set = true }
  onOnChanged: if (set && target.visible) { come.jump(0); come.running = true }
  Translate { id: slip; x: fresh.sideways ? (1 - come.value) * fresh.travel * fresh.way : 0; y: fresh.sideways ? 0 : (1 - come.value) * fresh.travel * fresh.way }
  Spring { id: come; value: 1; target: 1; kind: Pace.move }
  Binding { target: fresh.target; property: "opacity"; value: Math.max(0, Math.min(1, 0.15 + come.value * 1.1)); when: come.running; restoreMode: Binding.RestoreBindingOrValue }
}
