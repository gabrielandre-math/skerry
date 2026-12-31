import QtQuick
import Quickshell
import Quickshell.Wayland
import "."

// A glass card in the middle of the screen, over everything, with the keyboard.
PanelWindow {
  id: stage
  required property Item anchorItem
  property var bar: null
  property bool open: false
  property bool primed: false
  // Open, but not to be seen yet.
  property bool held: false
  property Item focusItem: null
  property real cardWidth: 640
  property real cardHeight: 400
  // Where its middle sits, from the top.
  property real level: 0.5
  property real radius: Look.panelRadius
  readonly property real t: grow.value
  readonly property alias card: pane
  default property alias body: inside.data
  signal dismissed()

  screen: anchorItem && anchorItem.QsWindow.window ? anchorItem.QsWindow.window.screen : null
  visible: open || grow.value > 0.01
  color: "transparent"
  exclusionMode: ExclusionMode.Ignore
  anchors { top: true; bottom: true; left: true; right: true }
  WlrLayershell.namespace: "skerry"
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: !open ? WlrKeyboardFocus.None : primed ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
  onOpenChanged: if (!open) away = false; else { primed = false; prime.restart(); tall.jump(cardHeight); wide.jump(cardWidth); Qt.callLater(function() { if (stage.open && stage.focusItem) stage.focusItem.forceActiveFocus() }) }
  Timer { id: prime; interval: 120; onTriggered: stage.primed = true }
  Spring { id: grow; target: stage.open && !stage.held && stage.away ? 1 : 0; frequency: stage.open ? 20 : 25; damping: stage.open ? 0.76 : 0.96 }
  // The first frame of a new window is slow; the movement waits for it.
  property bool away: false
  FrameAnimation { property int seen: 0; running: stage.open && !stage.away; onRunningChanged: seen = 0; onTriggered: if (++seen > 14 || (seen > 1 && stage.backingWindowVisible)) stage.away = true }
  Spring { id: wide; target: stage.cardWidth; frequency: 26; damping: 0.82; rest: 0.1 }
  Spring { id: tall; target: stage.cardHeight; frequency: 26; damping: 0.82; rest: 0.1 }
  MouseArea { anchors.fill: parent; onPressed: stage.dismissed() }
  mask: Region { item: stage.open ? whole : null }
  Item { id: whole; anchors.fill: parent }

  Item {
    id: pane
    width: Math.min(wide.value, stage.width - 40); height: Math.max(1, tall.value)
    x: (parent.width - width) / 2; y: Math.round(parent.height * stage.level - height / 2) + (1 - grow.value) * 14
    scale: 0.82 + 0.18 * grow.value
    opacity: { var m = Math.min(1, Math.max(0, grow.value * 1.9)); return m < 0.34 ? m * m / 0.34 : m }
    Glass { anchors.fill: parent; radius: stage.radius; tint: Look.panel; deep: true }
    MouseArea { anchors.fill: parent }
    Soft { amount: 1 - grow.value; opacity: Math.max(0, Math.min(1, grow.value * 1.6 - 0.35)); anchors.fill: parent; Item { id: inside; anchors.fill: parent; clip: true } }
  }
}
