import QtQuick
import "."

// The trash as it is: empty, or with what was thrown into it.
Item {
  id: face
  Crisp { anchors.fill: parent; source: Qt.resolvedUrl("icons/places/trash.svg") }
  Crisp { anchors.fill: parent; source: Qt.resolvedUrl("icons/places/trash-full.svg"); opacity: Math.max(0, Math.min(1, fill.value)) }
  Spring { id: fill; target: Pail.full ? 1 : 0; kind: Pace.swap; fades: true }
}
