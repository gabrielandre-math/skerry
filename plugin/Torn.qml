import QtQuick
import Quickshell
import Quickshell.Wayland
import "."

// An icon out of the dock, under the hand: it stays whole past the edge of the bar's window, and says what letting go will do.
PanelWindow {
  id: win
  required property var dock
  readonly property var icon: dock.hauled
  readonly property var entry: icon && icon.item ? icon.item.entry : null
  // From the dock to the hand, so that it comes out and goes back in without a jump.
  Spring { id: rise; target: win.dock.torn ? 1 : 0; kind: Pace.track; rest: 0.005 }
  Spring { id: fade; target: win.dock.tossed ? 0 : 1; value: 1; kind: Pace.close }
  readonly property bool shown: backingWindowVisible && (dock.torn || rise.value > 0.02)
  screen: dock.host.screen
  visible: true
  color: "transparent"
  exclusionMode: ExclusionMode.Ignore
  anchors { top: true; bottom: true; left: true; right: true }
  // The pointer goes on belonging to the dock.
  mask: Region {}
  WlrLayershell.namespace: "skerry-flight"
  WlrLayershell.layer: WlrLayer.Overlay

  Item {
    id: thing
    readonly property real along: win.icon ? win.icon.slid : 0
    readonly property real off: win.dock.far * rise.value
    readonly property real side: (Look.tiles ? 35 : 23) * Look.dock * 1.12
    width: side; height: side
    x: win.dock.home.x - side / 2 + (win.dock.flat ? along : win.dock.side === "left" ? off : -off)
    y: win.dock.home.y - side / 2 + (!win.dock.flat ? along : win.dock.side === "top" ? off : -off)
    visible: win.shown
    opacity: Math.max(0, fade.value); scale: 0.55 + 0.45 * fade.value
    Suit { anchors.fill: parent; entry: win.entry; source: win.icon ? win.icon.source : "" }
    Rectangle {
      anchors.horizontalCenter: parent.horizontalCenter; y: win.dock.side === "top" ? parent.height + 8 : -height - 8
      width: word.implicitWidth + 20; height: 26; radius: 13; color: Look.solid; border.width: 1; border.color: Look.line
      opacity: win.dock.torn ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Pace.tint } }
      Label { id: word; anchors.centerIn: parent; font.pixelSize: 12; font.weight: Font.Medium; text: Store.t("app.unpin") }
    }
  }
}
