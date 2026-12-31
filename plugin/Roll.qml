import QtQuick
import qs.Commons
import "."

// Text whose characters roll when they change, each on its own.
Item {
  id: roll
  property string text: ""
  property color color: Look.text
  property int size: 13
  property int weight: Font.DemiBold
  readonly property real amount: { var m = /-?\d+(?:[.,:]\d+)?/.exec(text); return m ? Number(m[0].replace(/[,:]/, ".")) : 0 }
  property real before: 0
  property bool rising: true
  onAmountChanged: { rising = amount >= before; before = amount }
  implicitWidth: row.implicitWidth
  implicitHeight: probe.implicitHeight
  Label { id: probe; visible: false; text: "0"; font.pixelSize: roll.size; font.weight: roll.weight }
  Row {
    id: row
    layoutDirection: Qt.RightToLeft
    Repeater {
      model: roll.text.length
      Item {
        id: cell
        required property int index
        readonly property string sign: roll.text.charAt(roll.text.length - 1 - index)
        property string old: ""
        property string fresh: ""
        width: next.implicitWidth; height: roll.implicitHeight
        onSignChanged: {
          if (sign === fresh) return
          old = fresh; fresh = sign
          if (old === "" || Style.reduceMotion || Look.prefs.calm) pass.jump(1)
          else { pass.jump(0); pass.running = true }
        }
        Component.onCompleted: { fresh = sign; pass.jump(1) }
        Spring { id: pass; target: 1; frequency: 19; damping: 0.78 }
        Label { visible: pass.value < 0.98; y: (roll.rising ? -1 : 1) * pass.value * roll.implicitHeight * 0.7; opacity: Math.max(0, 1 - pass.value * 1.6); text: cell.old; color: roll.color; font.pixelSize: roll.size; font.weight: roll.weight; font.features: ({ tnum: 1 }) }
        Label { id: next; y: (roll.rising ? 1 : -1) * (1 - pass.value) * roll.implicitHeight * 0.7; opacity: Math.min(1, pass.value * 1.3); text: cell.fresh; color: roll.color; font.pixelSize: roll.size; font.weight: roll.weight; font.features: ({ tnum: 1 }) }
      }
    }
  }
}
