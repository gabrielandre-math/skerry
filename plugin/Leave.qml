import QtQuick
import "."

// How a line leaves a list: as `remove:` of it, shorter than it came.
Transition {
  NumberAnimation { property: "opacity"; to: 0; duration: Pace.tint; easing.type: Easing.OutCubic }
  NumberAnimation { property: "scale"; to: 0.94; duration: Pace.tint; easing.type: Easing.OutCubic }
}
