import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import qs.Commons as Commons
import "../io.github.gabrielandre-math.skerry/plugin"

// What is under the lock when it goes: the same picture and the same hour, which move away and leave the desktop there. The day does that by itself.
Item {
  id: root
  // Put up when somebody touches the locked screen, so that it is there in time.
  property bool ready: false
  property bool gone: false
  // The day was not there yet when it went: it stays until it has faded, and the day comes up through it.
  property bool alone: true
  Connections {
    target: Daily
    function onStirred() { if (!Commons.Style.reduceMotion) { root.gone = false; root.ready = true } }
    function onLockedChanged() { if (!Daily.locked && root.ready) { root.alone = !Daily.showing; root.gone = true } }
  }
  Timer { interval: 1600; running: root.gone; onTriggered: { root.ready = false; root.gone = false } }
  Variants {
    model: Quickshell.screens
    PanelWindow {
      id: win
      required property var modelData
      screen: modelData
      visible: root.ready && (root.gone ? root.alone : !Daily.showing)
      color: "transparent"
      exclusionMode: ExclusionMode.Ignore
      anchors { top: true; bottom: true; left: true; right: true }
      mask: Region {}
      WlrLayershell.namespace: "skerry-day"
      WlrLayershell.layer: WlrLayer.Overlay
      property real away: 0
      NumberAnimation { id: leaving; target: win; property: "away"; from: 0; to: 1; duration: 520 / Look.prefs.speed; easing.type: Easing.InOutCubic }
      Connections { target: root; function onGoneChanged() { if (root.gone) { leaving.restart(); wind.puff() } else { leaving.stop(); win.away = 0 } } }
      Item {
        anchors.fill: parent
        opacity: 1 - win.away; scale: 1 + 0.07 * win.away
        Rectangle { anchors.fill: parent; color: Commons.Color.background }
        Image { id: paper; anchors.fill: parent; visible: false; source: Look.paper; sourceSize.width: 640; fillMode: Image.PreserveAspectCrop; smooth: true }
        MultiEffect { anchors.fill: parent; source: paper; autoPaddingEnabled: false; blurEnabled: true; blur: 1; blurMax: 128; blurMultiplier: 1.25; contrast: -0.08 }
      }
      // The light of the mark goes over the desktop that was under it.
      Breath { id: wind; anchors.fill: parent; radius: 0; keeps: false; power: 0.36; grain: height * 0.62; span: 1500; origin: Qt.point(width / 2, height * 0.49) }
      Mark { anchors.horizontalCenter: parent.horizontalCenter; width: Math.round(76 * Math.max(0.72, Math.min(1.3, win.height / 1080))); y: win.height * 0.49 - height / 2; drawn: 1; hot: true; opacity: Math.max(0, 1 - win.away * 1.5); scale: 1 + 0.7 * win.away }
      Hour { anchors.horizontalCenter: parent.horizontalCenter; grown: Math.max(0.72, Math.min(1.3, win.height / 1080)); ink: Look.inkOn(win.screen, 3); y: Math.round(win.height * 0.13) - 70 * win.away; opacity: Math.max(0, 1 - win.away * 1.6); scale: 1 - 0.12 * win.away }
    }
  }
}
