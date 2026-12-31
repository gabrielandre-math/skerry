import QtQuick
import Quickshell
import Quickshell.Hyprland
import "."

// Keeps an island group out of the way while there are windows in front of the
// user. Touching the screen's edge brings it back; leaving it lets it go again.
Item {
  id: tuck
  visible: false
  property var screen: null
  // The pointer is on the group or at its edge.
  property bool near: false
  // Something of it is open.
  property bool held: false
  readonly property bool on: Look.prefs.hide
  readonly property var monitor: screen ? Hyprland.monitorFor(screen) : null
  readonly property bool crowded: { var w = monitor ? monitor.activeWorkspace : null; return !!w && w.toplevels.values.length > 0 }
  property bool wanted: true
  readonly property bool away: on && crowded && !wanted
  // 0 in place, 1 gone.
  readonly property real gone: shift.value
  onNearChanged: weigh()
  onHeldChanged: weigh()
  onOnChanged: weigh()
  onCrowdedChanged: weigh()
  function weigh() { if (near || held) { leaving.stop(); wanted = true } else leaving.restart() }
  Timer { id: leaving; interval: 520; running: true; onTriggered: tuck.wanted = false }
  Spring { id: shift; target: tuck.away ? 1 : 0; frequency: tuck.away ? 17 : 21; damping: tuck.away ? 0.95 : 0.66 }
}
