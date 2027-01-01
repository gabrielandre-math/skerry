import QtQuick
import "Kit"

// One device on the table. When another takes its place the old one steps back out of focus and the new one lands.
Item {
  id: root
  property string kind: "other"
  // What tells one device from another of the same kind.
  property string which: ""
  property real level: 0
  property bool hears: false
  property bool small: false
  property string says: ""
  property real turn: 0.6
  // The side the new one comes from.
  property int side: 1
  property bool still: false
  implicitWidth: 240; implicitHeight: 240

  // From its middle to where it ends, as it is now on the screen.
  readonly property real reach: (now_.item ? now_.item.reach : 76) * width / 240
  property string shown: ""
  property string gone: ""
  readonly property string face: kind + "|" + which
  onFaceChanged: change()
  Component.onCompleted: shown = kind
  function change() {
    if (shown === "") return
    if (still || which === "") { shown = kind; return }
    gone = shown; shown = kind
    pass.jump(0); pass.running = true
  }

  Component { id: mic; Portraits.Mic {} }
  Component { id: phones; Portraits.Phones {} }
  Component { id: headset; Portraits.Headset {} }
  Component { id: speaker; Portraits.Speaker {} }
  Component { id: laptop; Portraits.Laptop {} }
  Component { id: screen; Portraits.Screen {} }
  Component { id: receiver; Portraits.Receiver {} }
  Component { id: camera; Portraits.Camera {} }
  Component { id: other; Portraits.Other {} }
  readonly property var faces: ({ mic: mic, headphones: phones, headset: headset, speaker: speaker, laptop: laptop, monitor: screen, receiver: receiver, camera: camera, other: other })

  component Face: Loader {
    id: face
    property bool quiet: false
    width: 240; height: 240; scale: root.width / 240; transformOrigin: Item.TopLeft
    onLoaded: { item.level = Qt.binding(function() { return face.quiet ? 0 : root.level }); item.hears = root.hears; item.small = root.small; item.says = Qt.binding(function() { return root.says }); item.turn = Qt.binding(function() { return root.turn }) }
  }
  Spring { id: pass; target: 1; kind: Pace.open; rest: 0.002; onRunningChanged: if (!running && value === 1) root.gone = "" }
  Soft {
    visible: root.gone !== ""; width: parent.width; height: parent.height
    amount: Math.min(1, pass.value * 1.2); opacity: Math.max(0, 1 - pass.value * 1.9)
    x: -root.side * 0.22 * width * pass.value; scale: 1 - 0.16 * pass.value
    Face { quiet: true; sourceComponent: root.gone === "" ? null : root.faces[root.gone] || other }
  }
  Item {
    width: parent.width; height: parent.height
    opacity: Math.min(1, Math.max(0, pass.value * 2.2 - 0.5)); transformOrigin: Item.Bottom
    x: root.side * 0.26 * width * (1 - pass.value); scale: 0.84 + 0.16 * pass.value
    Face { id: now_; sourceComponent: root.shown === "" ? null : root.faces[root.shown] || other }
  }
}
