import QtQuick
import Quickshell
import Quickshell.Wayland
import "."

// What the music is doing, in six bars. Drawn inside the bar, each beat would draw the whole edge of the screen again, thirty
// times a second. So while nothing around them moves they stand in a window of their own, no larger than they are.
Item {
  id: bars
  required property var host
  property color tint: Look.accent
  width: 25; height: 14

  readonly property bool going: visible && Store.playing
  // Whatever can carry them along: the place of each piece that holds them.
  readonly property string track: {
    if (!going) return ""
    var s = host.origin + ""
    for (var i = bars; i; i = i.parent) s += " " + [i.x, i.y, i.scale, i.opacity]
    return s
  }
  property point at: Qt.point(0, 0)
  property bool apart: false
  property bool gone: false
  onTrackChanged: { gone = false; apart = false; swap.stop(); if (going) settle.restart(); else settle.stop() }
  Timer {
    id: settle; interval: 180
    onTriggered: { var p = bars.mapToItem(null, 0, 0); bars.at = Qt.point(p.x + bars.host.origin.x, p.y + bars.host.origin.y); bars.apart = true; swap.restart() }
  }
  // Both are there for a moment, so that the change is never seen.
  Timer { id: swap; interval: 60; onTriggered: bars.gone = bars.apart }

  component Six: Row {
    id: six
    property bool live: false
    height: 14; spacing: 2
    Repeater {
      model: 6
      Rectangle {
        required property int index
        width: 2.5; radius: 1.25; color: bars.tint
        height: 3 + (six.live ? (Store.wave[index] || 0) * 0.11 : 0)
        anchors.verticalCenter: parent.verticalCenter
      }
    }
  }
  Six { live: bars.going && !bars.gone; visible: !bars.gone }

  LazyLoader {
    active: bars.going && !!bars.host.screen
    PanelWindow {
      screen: bars.host.screen
      color: "transparent"; exclusionMode: ExclusionMode.Ignore; mask: Region {}
      anchors { top: true; left: true }
      margins { left: Math.floor(bars.at.x); top: Math.floor(bars.at.y) }
      implicitWidth: 26; implicitHeight: 15
      WlrLayershell.namespace: "skerry-beat"
      WlrLayershell.layer: WlrLayer.Top
      Six { x: bars.at.x - Math.floor(bars.at.x); y: bars.at.y - Math.floor(bars.at.y); visible: bars.apart; live: bars.apart }
    }
  }
}
