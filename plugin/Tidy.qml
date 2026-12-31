import QtQuick
import "."

// Puts the windows of this monitor's workspace side by side, or lets them float again where they were.
// The icon is the state: two loose windows, or three that share the space.
Item {
  id: root
  required property var host
  property color ink: Look.text
  property int workspace: 0
  property bool upright: false
  readonly property string mode: Store.modeOf(workspace)
  readonly property bool tidy: mode !== "floating"
  readonly property var choices: [[" ", Store.t("org.now"), function() { Store.panelRequested("arrange", root.host.screenName) }], [" ", Store.t("org.open"), function() { Store.panelRequested("organizer", root.host.screenName) }]].concat([["floating", "arrange.float"], ["dwindle", "arrange.tile"], ["scrolling", "arrange.strip"]].map(function(c) {
    return [root.mode === c[0] ? "󰄬" : " ", Store.t(c[1]), function() { Store.arrange(root.workspace, c[0]) }]
  }))
  signal menuAsked()
  implicitWidth: 30

  Spring { id: t; target: root.tidy ? 1 : 0; frequency: 19; damping: 0.68 }
  Rectangle { x: 2; width: 1; height: 14; anchors.verticalCenter: parent.verticalCenter; color: Qt.alpha(root.ink, 0.2) }
  component Pane: Rectangle {
    property var loose
    property var set
    function mix(i) { return loose[i] + (set[i] - loose[i]) * t.value }
    x: mix(0); y: mix(1); width: Math.max(1, mix(2)); height: Math.max(1, mix(3)); radius: 2.2
    Behavior on color { ColorAnimation { duration: 150 } }
  }
  Item {
    x: 9; width: 17; height: 14; anchors.verticalCenter: parent.verticalCenter; rotation: root.upright ? -90 : 0
    scale: area.pressed ? 0.86 : area.containsMouse ? 1.1 : 1
    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
    readonly property color ink: Qt.alpha(root.ink, area.containsMouse || root.tidy ? 1 : 0.7)
    id: icon
    Pane { loose: [0, 0, 11, 9]; set: [0, 0, 7.6, 14]; color: icon.ink; opacity: 0.45 + 0.55 * Math.max(0, Math.min(1, t.value)) }
    Pane { loose: [6, 5, 11, 9]; set: [9.4, 7.8, 7.6, 6.2]; color: icon.ink }
    Pane { loose: [6, 5, 11, 9]; set: [9.4, 0, 7.6, 6.2]; color: icon.ink; opacity: Math.max(0, Math.min(1, t.value * 1.5)) }
  }
  MouseArea {
    id: area
    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; acceptedButtons: Qt.LeftButton | Qt.RightButton
    onClicked: function(e) {
      if (root.host.bar && !root.host.edge) root.host.bar.hideTooltip(root)
      if (e.button === Qt.RightButton) root.menuAsked()
      else Store.arrange(root.workspace, root.tidy ? "floating" : "dwindle")
    }
    onContainsMouseChanged: if (root.host.bar && !root.host.edge) { if (containsMouse) root.host.bar.showTooltip(root, Store.t(root.tidy ? "arrange.loose" : "arrange")); else root.host.bar.hideTooltip(root) }
  }
}
