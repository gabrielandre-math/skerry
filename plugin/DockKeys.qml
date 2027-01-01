import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "."

// Takes the keyboard for the dock, whose window belongs to the bar and never has it. Nothing of it is seen.
PanelWindow {
  id: win
  required property var dock
  screen: dock.host.screen
  visible: true
  color: "transparent"
  exclusionMode: ExclusionMode.Ignore
  implicitWidth: 1; implicitHeight: 1
  mask: Region {}
  WlrLayershell.namespace: "skerry-flight"
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: primed.done ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
  Timer { id: primed; property bool done: false; interval: 140; running: true; onTriggered: done = true }
  // A click anywhere else ends it.
  HyprlandFocusGrab { active: primed.done; windows: [win]; onCleared: win.dock.walk(false) }
  Item { focus: true; Keys.onPressed: function(e) { win.dock.key(e) } }
}
