import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import qs.Commons
import "."

// The windows that go behind a maximized one draw back and fade, in place of going out at once. One per monitor, awake only while they move.
PanelWindow {
  id: air
  property string phase: ""
  property var boxes: []
  property var then: null
  readonly property bool idle: phase === ""

  // They are still on screen: take a picture of it, let them go, and it is the picture that draws back.
  function sink(list, go) {
    if (!idle) finish()
    if (Style.reduceMotion || Look.prefs.calm || !list.length) { go(); return }
    boxes = list; then = go; way = 0; phase = "take"; late.interval = 300; late.restart()
  }
  function release() { var go = then; then = null; if (go) go() }
  function finish() { late.stop(); away.stop(); release(); phase = ""; boxes = [] }
  // Whatever fails, the window that was clicked comes to the front.
  Timer { id: late; onTriggered: air.finish() }

  visible: !idle
  color: "transparent"
  anchors { top: true; bottom: true; left: true; right: true }
  exclusionMode: ExclusionMode.Ignore
  mask: Region {}
  WlrLayershell.namespace: "skerry-flight"
  WlrLayershell.layer: WlrLayer.Top

  property real way: 0
  ScreencopyView {
    id: shot
    anchors.fill: parent
    captureSource: air.idle ? null : air.screen
    live: false; paintCursor: false; opacity: 0
    onHasContentChanged: if (hasContent && air.phase === "take") { late.interval = 1200; late.restart(); air.phase = "go"; steady.restart() }
  }
  Repeater {
    model: air.phase === "go" ? air.boxes : []
    Item {
      id: leaf
      required property var modelData
      x: modelData.x; y: modelData.y + 10 * air.way; width: modelData.width; height: modelData.height
      scale: 1 - 0.07 * air.way
      opacity: 1 - Math.max(0, (air.way - 0.12) / 0.88)
      RectangularShadow { anchors.fill: parent; radius: 20; blur: 42; offset: Qt.vector2d(0, 12); color: "#59000000" }
      ClippingRectangle {
        anchors.fill: parent; radius: 20; color: "transparent"
        ShaderEffectSource { anchors.fill: parent; sourceItem: shot; sourceRect: Qt.rect(leaf.modelData.x, leaf.modelData.y, leaf.width, leaf.height) }
      }
    }
  }
  // Two frames, so the picture is up before the windows go.
  Timer { id: steady; interval: 32; onTriggered: { air.release(); away.restart() } }
  SequentialAnimation {
    id: away
    NumberAnimation { target: air; property: "way"; from: 0; to: 1; duration: 300 / Look.prefs.speed; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.3, 0.1, 0.25, 1, 1, 1] }
    ScriptAction { script: air.finish() }
  }
}
