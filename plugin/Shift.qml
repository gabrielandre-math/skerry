import QtQuick
import qs.Commons
import "."

// Words that take the place of others where they stood: the old ones leave while the new ones come from the other side.
Item {
  id: shift
  property string text: ""
  property color color: Look.text
  property font font
  font.family: Look.font
  font.pixelSize: 13
  property int horizontalAlignment: Text.AlignLeft
  property int elide: Text.ElideRight
  // Where the new ones come from: 1 is below, or from the right when it goes sideways.
  property int way: 1
  property bool sideways: false
  property real travel: 8
  // Not for what changes while nobody asked and is long: then it only fades.
  property bool moves: true
  property string here: ""
  property string gone: ""
  implicitWidth: now.implicitWidth; implicitHeight: now.implicitHeight
  Component.onCompleted: { here = text; pass.jump(1) }
  onTextChanged: {
    if (text === here) return
    if (here === "" || !visible) { here = text; gone = ""; pass.jump(1); return }
    gone = here; here = text; pass.jump(0); pass.running = true
  }
  Spring { id: pass; fades: true; target: 1; kind: Pace.swap; onRunningChanged: if (!running) shift.gone = "" }
  readonly property real slip: moves && !Style.reduceMotion ? travel * way : 0
  component Line_: Label { width: shift.width; height: shift.height; color: shift.color; font: shift.font; horizontalAlignment: shift.horizontalAlignment; elide: shift.elide }
  Line_ { visible: shift.gone !== ""; text: shift.gone; opacity: Math.max(0, 1 - pass.value * 2); x: shift.sideways ? -shift.slip * pass.value : 0; y: shift.sideways ? 0 : -shift.slip * pass.value }
  Line_ { id: now; text: shift.here; opacity: shift.gone === "" ? 1 : Math.max(0, pass.value * 1.5 - 0.5); x: shift.sideways ? shift.slip * (1 - pass.value) : 0; y: shift.sideways ? 0 : shift.slip * (1 - pass.value) }
}
