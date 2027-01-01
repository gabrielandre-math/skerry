import QtQuick
import "."

// How a new line comes into a list: as `add:` of a list, a column or a flow.
Transition {
  NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Pace.fade; easing.type: Easing.OutCubic }
  NumberAnimation { property: "scale"; from: 0.92; to: 1; duration: Pace.turn; easing.type: Easing.OutCubic }
}
