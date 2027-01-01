import QtQuick
import "."

// How the others make room, or close it: as `displaced:` and `move:` of a list, or `move:` of a column or a flow.
Transition {
  NumberAnimation { properties: "x,y"; duration: Pace.turn; easing.type: Easing.OutCubic }
  // One that was still coming in when the others moved does not stay halfway.
  NumberAnimation { properties: "opacity,scale"; to: 1; duration: Pace.tint }
}
