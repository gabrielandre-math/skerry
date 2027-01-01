import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "."

// The desktop of the monitors that hold no files answers to the hand as well. It is there only while the desktop is in sight.
PanelWindow {
  id: ground
  property var monitor: null
  property string screenName: ""
  screen: monitor
  readonly property var space: { var m = monitor ? Hyprland.monitorFor(monitor) : null; return m ? m.activeWorkspace : null }
  // Windows side by side leave none of it in sight; loose ones do.
  readonly property bool clear: !space || space.toplevels.values.length === 0 || space.toplevels.values.some(function(h) { var o = h.lastIpcObject; return o && o.floating === true })
  onSpaceChanged: again.restart()
  Connections { target: ground.space ? ground.space.toplevels : null; function onValuesChanged() { again.restart() } }
  Connections { target: Hyprland; function onRawEvent(e) { if (e.name === "changefloatingmode") again.restart() } }
  Timer { id: again; interval: 300; onTriggered: if (ground.space && ground.space.toplevels.values.length) Hyprland.refreshToplevels() }
  visible: monitor !== null && clear && !(Store.homeScreen === screenName && Look.prefs.deskFiles !== false)
  color: "transparent"
  exclusionMode: ExclusionMode.Ignore
  anchors { top: true; right: true; bottom: true; left: true }
  WlrLayershell.namespace: "skerry-files"
  WlrLayershell.layer: WlrLayer.Bottom
  Lasso { anchors.fill: parent }
}
