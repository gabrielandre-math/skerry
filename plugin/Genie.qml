import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import "."

// A window poured into its icon, and out of it again. One per monitor, awake only while it moves.
PanelWindow {
  id: air
  // Where the icon of a window is on this screen: function(address) -> point
  property var aim: null
  // The dock stands at the left or right.
  property bool sideways: false
  property string phase: ""
  property string address: ""
  property rect box: Qt.rect(0, 0, 1, 1)
  property point goal: Qt.point(0, 0)
  property var still: null
  property var then: null
  readonly property bool idle: phase === ""
  signal landed(string address)

  // Poured to the side, when it is not the dock that it goes to.
  property var turned: undefined
  readonly property bool lying: turned === undefined ? sideways : turned

  // The window is still on screen: take its picture where it stands, then let it go. Without a place of its own it goes to the dock.
  function tuck(id, rect, go, to, side) {
    if (!idle) finish()
    if (Style.reduceMotion || Look.prefs.calm) { go(); return }
    address = id; box = rect; goal = to || aim(id); turned = to ? side : undefined; then = go; still = null; way = 0
    phase = "take"; late.interval = 350; late.restart()
  }
  // Comes back from its icon to where it was; the window itself only at the end.
  function untuck(id, kept, go, from, side) {
    if (!idle) finish()
    if (Style.reduceMotion || Look.prefs.calm || !kept || !kept.box || !(kept.box.width > 0)) { go(); return }
    address = id; box = Qt.rect(kept.box.x, kept.box.y, kept.box.width, kept.box.height); goal = from || aim(id); turned = from ? side : undefined; then = go; still = kept.still; way = 1
    phase = "back"; late.interval = 1500; late.restart(); rise.restart()
  }
  function release() { var go = then; then = null; if (go) go() }
  function finish() { late.stop(); pour.stop(); rise.stop(); release(); phase = ""; still = null; Store.tidy() }
  // Whatever fails, the window is never left behind.
  Timer { id: late; onTriggered: air.finish() }

  visible: !idle
  color: "transparent"
  anchors { top: true; bottom: true; left: true; right: true }
  exclusionMode: ExclusionMode.Ignore
  mask: Region {}
  WlrLayershell.namespace: "skerry-flight"
  WlrLayershell.layer: WlrLayer.Overlay

  property real way: 0
  ScreencopyView {
    id: shot
    anchors.fill: parent
    captureSource: air.phase === "take" || air.phase === "pour" ? air.screen : null
    live: false; paintCursor: false
    onHasContentChanged: if (hasContent && air.phase === "take") { late.interval = 1500; late.restart(); air.phase = "pour"; steady.restart() }
  }
  ShaderEffectSource {
    id: cut
    x: air.box.x; y: air.box.y; width: air.box.width; height: air.box.height
    sourceItem: shot; sourceRect: air.box; hideSource: true; visible: false
  }
  Image { id: old; visible: false; cache: false; source: air.still ? air.still.url : "" }

  ShaderEffect {
    id: sheet
    anchors.fill: parent
    visible: air.phase === "pour" || air.phase === "back"
    property variant source: air.phase === "back" ? old : cut
    property real way: air.way
    property real mouth: 26
    property real curve: 16
    property vector4d area: Qt.vector4d(air.box.x, air.box.y, air.box.width, air.box.height)
    property vector2d spot: Qt.vector2d(air.goal.x, air.goal.y)
    property real across: air.lying ? 1 : 0
    mesh: GridMesh { resolution: air.lying ? Qt.size(64, 20) : Qt.size(20, 64) }
    vertexShader: Qt.resolvedUrl("shaders/genie.vert.qsb")
    fragmentShader: Qt.resolvedUrl("shaders/genie.frag.qsb")
  }

  // Two frames, so the picture is up before the window goes; the picture stays for the way back.
  Timer {
    id: steady
    interval: 36
    onTriggered: {
      // A notice does not come back, so its picture is not kept.
      if (air.address !== "notice") { Store.kept[air.address] = { box: { x: air.box.x, y: air.box.y, width: air.box.width, height: air.box.height }, still: null }; picture(air.address) }
      air.release()
      pour.restart()
    }
  }
  // The callback lives as long as the picture, so it must not reach what holds the picture: they would keep each other forever.
  function picture(id) { frame.grabToImage(function(r) { if (r && Store.kept[id]) Store.kept[id].still = r }, Qt.size(Math.round(box.width), Math.round(box.height))) }
  // Only for the grab: the same cut, drawn out of sight.
  Item { id: frame; width: air.box.width; height: air.box.height; x: air.width + 10; ShaderEffect { anchors.fill: parent; property variant source: cut } }

  SequentialAnimation {
    id: pour
    NumberAnimation { target: air; property: "way"; from: 0; to: 1; duration: 470 / Look.prefs.speed; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.22, 0.24, 0.74, 0.8, 1, 1] }
    ScriptAction { script: { air.landed(air.address); air.finish() } }
  }
  SequentialAnimation {
    id: rise
    NumberAnimation { target: air; property: "way"; from: 1; to: 0; duration: 430 / Look.prefs.speed; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.2, 0.3, 0.4, 1, 1, 1] }
    ScriptAction { script: air.release() }
    PauseAnimation { duration: 60 }
    NumberAnimation { target: sheet; property: "opacity"; to: 0; duration: 70 }
    ScriptAction { script: { air.finish(); sheet.opacity = 1 } }
  }
}
