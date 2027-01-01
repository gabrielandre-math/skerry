import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import qs.Commons
import "."

// The window under the pointer in the dock, whole and alive, in the place where it
// is or will come back to. Nothing moves and nothing takes the focus until the click.
Item {
  id: glance
  // The window being looked at.
  property var win: null
  property var next: null
  // Clicked: what is seen stays until the window itself is there.
  property bool chosen: false
  visible: false

  // The first one waits for the pointer to rest; from there on the next ones are at once.
  function look(top) { if (chosen) return; leave.stop(); Hyprland.refreshToplevels(); next = top; if (win) turn.restart(); else rest.restart() }
  function away(top) { if (chosen || next !== top) return; rest.stop(); turn.stop(); next = null; leave.restart() }
  function close() { rest.stop(); turn.stop(); leave.stop(); settle.stop(); chosen = false; next = null; win = null }
  function keep() { rest.stop(); turn.stop(); leave.stop(); next = null; if (win) { chosen = true; settle.restart() } }
  Timer { id: rest; interval: 170; onTriggered: glance.raise(glance.next) }
  Timer { id: turn; interval: 50; onTriggered: glance.raise(glance.next) }
  Timer { id: leave; interval: 90; onTriggered: glance.win = null }
  Timer { id: settle; interval: 190; onTriggered: glance.close() }

  // Two places, so that one window gives way to the next without a gap.
  function raise(top) {
    var at = top ? whereabouts(top) : null
    if (!at) { win = null; return }
    var s = one.win === top ? one : two.win === top ? two : one.win && one.win === win ? two : one
    s.box = at.box; s.crown = at.crown; s.screen = at.screen; s.win = top
    win = top
  }
  // Where a window is, in its own screen. One that is minimized comes back to the screen in use, where it was.
  function whereabouts(top) {
    var h = Store.handleOf(top), o = h ? h.lastIpcObject : null
    if (!o || !o.size) return null
    var low = Store.minimized(top), m = low ? Hyprland.focusedMonitor : h.monitor, was = low ? Store.kept[Store.addressOf(top)] : null
    var s = m ? Quickshell.screens.filter(function(q) { return q.name === m.name })[0] : null
    if (!s) return null
    var crown = o.fullscreen >= 2 || (o.tags || []).some(function(t) { return /^(skerry-no-bar|pip)/.test(t) }) ? 0 : 30
    var w = Math.min(o.size[0], s.width), t = Math.min(o.size[1], s.height - crown), x, y
    if (was && was.box && was.box.width > 0) { x = was.box.x + (was.box.width - w) / 2; y = was.box.y + was.box.height - t }
    else if (low) { x = (s.width - w) / 2; y = (s.height - t) / 2 }
    else { x = o.at[0] - s.x; y = o.at[1] - s.y }
    return { screen: s, crown: crown, box: Qt.rect(Math.max(0, Math.min(x, s.width - w)), Math.max(crown, Math.min(y, s.height - t)), w, t) }
  }

  component Seat: Item {
    id: seat
    property var win: null
    property var screen: null
    // The strip with the three buttons is not in the picture of a window.
    property real crown: 0
    property rect box: Qt.rect(0, 0, 0, 0)
    readonly property bool up: win !== null && glance.win === win
    visible: false
    Timer { running: !seat.up && seat.win !== null; interval: 450; onTriggered: seat.win = null }
    Connections { target: seat.win; ignoreUnknownSignals: true; function onClosed() { if (glance.win === seat.win) glance.close(); seat.win = null } }
    Loader {
      active: seat.win !== null && seat.screen !== null
      sourceComponent: PanelWindow {
        id: air
        screen: seat.screen
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        anchors { left: true; right: true; top: true; bottom: true }
        mask: Region {}
        WlrLayershell.namespace: "skerry-glance"
        // Over the windows and under the dock and its panel.
        WlrLayershell.layer: WlrLayer.Top
        Spring { id: come; fades: true; target: seat.up && shot.hasContent ? 1 : 0; kind: seat.up ? Pace.swap : Pace.close }
        readonly property real t: Math.max(0, Math.min(1, come.value))
        // What is not being looked at steps back.
        Rectangle { anchors.fill: parent; color: "#000000"; opacity: 0.3 * air.t }
        Item {
          id: body
          readonly property real corner: seat.box.width >= air.width ? 0 : 20
          x: seat.box.x; y: seat.box.y - seat.crown; width: seat.box.width; height: seat.box.height + seat.crown
          opacity: air.t; scale: seat.up && !Style.reduceMotion ? 0.975 + 0.025 * air.t : 1
          RectangularShadow { anchors.fill: parent; radius: body.corner; blur: 54; offset: Qt.vector2d(0, 18); color: "#8c000000" }
          ClippingRectangle {
            anchors.fill: parent; radius: body.corner; color: Look.solid; antialiasing: true
            // The wallpaper out of focus: what a see-through window has behind it.
            Image { x: -body.x; y: -body.y; width: air.width; height: air.height; fillMode: Image.PreserveAspectCrop; source: Look.paper; sourceSize.width: 48; smooth: true; asynchronous: true }
            Rectangle { anchors.fill: parent; color: Look.solid; opacity: 0.45 }
            Item {
              width: parent.width; height: seat.crown; visible: height > 0
              Rectangle { anchors.fill: parent; color: Color.background; opacity: 0.94 }
              Row { x: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 8; Repeater { model: ["#ff5f57", "#febc2e", "#28c840"]; Rectangle { required property string modelData; width: 13; height: 13; radius: 6.5; color: modelData } } }
              Label { anchors.centerIn: parent; width: Math.min(implicitWidth, parent.width - 180); text: seat.win ? Store.nameOf(seat.win.appId) || seat.win.title : ""; font.pixelSize: 13 }
            }
            ScreencopyView { id: shot; y: seat.crown; width: parent.width; height: seat.box.height; captureSource: seat.win; live: seat.up; paintCursor: false }
            Rectangle { anchors.fill: parent; radius: body.corner; color: "transparent"; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.16) }
          }
        }
      }
    }
  }
  Seat { id: one }
  Seat { id: two }
}
