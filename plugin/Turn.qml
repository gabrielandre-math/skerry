import QtQuick
import qs.Commons
import "."

// One page of a window: it rises into place, and leaves quickly when another comes.
Item {
  id: turn
  property bool on: false
  property real travel: 16
  visible: on || come.value > 0.01
  opacity: Math.max(0, Math.min(1, on ? come.value * 1.4 : come.value * 1.4 - 0.4))
  enabled: on
  transform: Translate { y: turn.on ? (1 - come.value) * turn.travel : 0 }
  Spring { id: come; target: turn.on ? 1 : 0; frequency: turn.on ? 20 : 46; damping: turn.on ? 0.82 : 0.98 }
}
