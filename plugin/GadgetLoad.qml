import QtQuick
import "."

// The computer in four rings.
Item {
  id: gadget
  implicitHeight: 118 + (Sense.load ? 24 : 0)
  Label { visible: Sense.load !== ""; x: 18; y: 112; width: parent.width - 36; height: 18; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 12; font.weight: Font.Medium; text: Sense.load }
  readonly property string run: "skerry-tasks"
  function tone(v, high, top) { return v >= top ? Look.crit : v >= high ? Look.warn : Look.accent }
  readonly property var rings: [
    { mark: "cpu", name: "g.load.cpu", v: Store.cpu / 100, text: Math.round(Store.cpu) + "%", ink: tone(Store.cpu, 85, 96) },
    { mark: "memory", name: "g.load.memory", v: Store.memUsed / Store.memTotal, text: Math.round(Store.memUsed / Store.memTotal * 100) + "%", ink: tone(Store.memUsed / Store.memTotal * 100, 82, 93) },
    { mark: "disk", name: "g.load.disk", v: 1 - Store.diskFree / Store.diskTotal, text: Math.round((1 - Store.diskFree / Store.diskTotal) * 100) + "%", ink: tone((1 - Store.diskFree / Store.diskTotal) * 100, 88, 95) },
    { mark: "", name: "g.load.heat", v: Store.cpuTemp / 100, text: Math.round(Store.cpuTemp) + "°", ink: tone(Store.cpuTemp, 80, 92) }
  ]
  Row {
    x: 12; y: 18; width: parent.width - 24
    Repeater {
      model: 4
      Column {
        id: one
        required property int index
        readonly property var d: gadget.rings[index]
        width: parent.width / 4; spacing: 7
        Ring { width: 56; height: 56; thickness: 5.5; anchors.horizontalCenter: parent.horizontalCenter; value: one.d.v; color: one.d.ink; Roll { anchors.centerIn: parent; text: one.d.text; size: 13 } }
        Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: Store.t(one.d.name); font.pixelSize: 11; font.weight: Font.Medium; color: Look.dim }
      }
    }
  }
}
