import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import qs.Commons
import "../io.github.gabrielandre-math.skerry/plugin"

// A picture just taken, on its way to the information group.
PanelWindow {
  id: air
  property string file: ""
  property bool flying: false
  signal landed()

  function start(path, display) {
    if (Style.reduceMotion || Look.prefs.calm) { landed(); return }
    for (var i = 0; i < Quickshell.screens.length; i++) if (Quickshell.screens[i].name === display) screen = Quickshell.screens[i]
    way.jump(0); file = ""; file = path; flying = true; late.restart()
  }
  function finish() { if (!flying) return; late.stop(); flying = false; file = ""; landed() }
  // Whatever happens to the picture, the card is not kept waiting.
  Timer { id: late; interval: 1600; onTriggered: air.finish() }

  visible: flying
  color: "transparent"
  anchors { top: true; bottom: true; left: true; right: true }
  exclusionMode: ExclusionMode.Ignore
  mask: Region {}
  WlrLayershell.namespace: "skerry-flight"
  WlrLayershell.layer: WlrLayer.Overlay

  readonly property point home: {
    var e = Store.edge, w = width, h = height
    return e === "top" ? Qt.point(w / 2, 27) : e === "left" ? Qt.point(31, h / 2) : e === "bottom" ? Qt.point(w / 2, h - 74) : Qt.point(w - 31, h / 2)
  }
  readonly property real fit: photo.implicitWidth > 0 ? Math.min(1 / (screen ? screen.devicePixelRatio || 1 : 1), width * 0.62 / photo.implicitWidth, height * 0.62 / photo.implicitHeight) : 0
  readonly property real t: way.value
  Spring { id: way; target: 1; frequency: 7.2; damping: 0.92; onValueChanged: if (air.flying && value > 0.97) Qt.callLater(air.finish) }

  Item {
    id: card
    readonly property real small: Math.min(1, 34 / Math.max(1, photo.implicitWidth * air.fit, photo.implicitHeight * air.fit))
    // Up first, then in: the path bends towards the group.
    readonly property real across: Math.pow(air.t, 1.5)
    width: photo.implicitWidth * air.fit; height: photo.implicitHeight * air.fit
    x: air.width / 2 + (air.home.x - air.width / 2) * across - width / 2
    y: air.height / 2 + (air.home.y - air.height / 2) * air.t - height / 2
    scale: 1 + (small - 1) * Math.min(1, air.t * 1.02)
    opacity: Math.min(1, (1 - air.t) * 9)
    visible: photo.status === Image.Ready
    RectangularShadow { anchors.fill: parent; radius: 14; blur: 30; offset.y: 10; color: Qt.rgba(0, 0, 0, 0.45) }
    Image { id: photo; anchors.fill: parent; source: air.file ? Util.fileUrl(air.file) : ""; asynchronous: true; mipmap: true; sourceSize.width: 1400; onStatusChanged: { if (status === Image.Ready) { way.jump(0); hold.restart() } if (status === Image.Error) air.finish() } }
    Rectangle { anchors.fill: parent; color: "transparent"; border.width: 1.5 / Math.max(0.05, card.scale); border.color: Qt.rgba(1, 1, 1, 0.5) }
  }
  Timer { id: hold; interval: 110; onTriggered: way.running = true }
}
