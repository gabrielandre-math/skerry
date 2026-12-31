import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import "."

// What the right button offers on the bare desktop, where the pointer is.
Scope {
  id: root
  required property var screen
  property string screenName: ""
  property bool open: false
  property point at
  property bool moving: true
  Connections {
    target: Store
    function onDeskAsked(name, x, y) {
      if (name !== root.screenName) { root.open = false; return }
      root.at = Qt.point(x, y); root.open = false; root.open = true
    }
  }
  Process { running: root.open; command: ["owe", "status"]; stdout: StdioCollector { onStreamFinished: { try { root.moving = !JSON.parse(text).manual_pause } catch (e) {} } } }

  LazyLoader {
    active: root.open || (item !== null && item.leaving)
    component: PanelWindow {
      id: win
      readonly property bool leaving: born.value > 0.01
      readonly property var actions: [
        ["󰒭", Store.t("desk.next"), function() { Store.paper("next") }],
        [root.moving ? "󰏤" : "󰐊", Store.t(root.moving ? "desk.pause" : "desk.play"), function() { Store.run(root.moving ? "owe pause" : "owe resume") }],
        ["󰋩", Store.t("desk.choose"), function() { Store.run("uwsm-app -- $HOME/.local/bin/skerry-wallpapers") }],
        ["󰏘", Store.t("desk.theme"), function() { Store.run("omarchy-shell shell summon omarchy.image-picker '{\"source\":\"themes\"}'") }],
        null,
        ["󰕰", Store.t("desk.arrange"), function() { Store.panelRequested("arrange", root.screenName) }],
        ["󰒓", Store.t("desk.settings"), function() { Store.run("uwsm-app -- $HOME/.local/bin/skerry-settings") }]
      ]
      readonly property real tall: actions.reduce(function(sum, a) { return sum + (a ? 34 : 11) }, 12)
      readonly property bool up: root.at.y + tall + 12 > (root.screen ? root.screen.height : 1080)
      readonly property bool back: root.at.x + 268 > (root.screen ? root.screen.width : 1920)
      screen: root.screen
      visible: root.open || leaving
      color: "transparent"
      exclusionMode: ExclusionMode.Ignore
      anchors { top: true; left: true }
      // Room around the card for its shadow.
      readonly property real room: 24
      implicitWidth: 256 + room * 2; implicitHeight: tall + room * 2
      margins { left: Math.round((back ? root.at.x - 256 : root.at.x) - room); top: Math.round((up ? root.at.y - tall : root.at.y) - room) }
      WlrLayershell.namespace: "skerry"
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: !root.open ? WlrKeyboardFocus.None : primed.done ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
      mask: Region { item: root.open ? card : null }
      Timer { id: primed; property bool done: false; interval: 120; running: root.open && !done; onTriggered: done = true }
      HyprlandFocusGrab { active: root.open && primed.done; windows: [win]; onCleared: root.open = false }
      Spring { id: born; target: root.open ? 1 : 0; frequency: root.open ? 24 : 30; damping: root.open ? 0.8 : 1 }
      Item {
        id: card
        x: win.room; y: win.room; width: 256; height: win.tall
        focus: true
        property int chosen: -1
        function step(by) { var n = chosen; do n = (n + by + win.actions.length) % win.actions.length; while (!win.actions[n]); chosen = n }
        Keys.onEscapePressed: root.open = false
        Keys.onDownPressed: step(1)
        Keys.onUpPressed: step(-1)
        Keys.onReturnPressed: if (chosen >= 0) { root.open = false; win.actions[chosen][2]() }
        opacity: Math.min(1, born.value * 1.5); scale: 0.82 + 0.18 * born.value
        transformOrigin: win.up ? (win.back ? Item.BottomRight : Item.BottomLeft) : win.back ? Item.TopRight : Item.TopLeft
        Glass { anchors.fill: parent; radius: 16; tint: Look.panel; deep: true }
        Column {
          x: 6; y: 6; width: parent.width - 12
          Repeater {
            model: win.actions
            Loader {
              id: slot
              required property var modelData
              required property int index
              width: parent.width; height: modelData ? 34 : 11
              sourceComponent: modelData ? line : cut
              Component { id: cut; Item { Rectangle { x: 10; y: 5; width: parent.width - 20; height: 1; color: Look.line } } }
              Component {
                id: line
                Press {
                  radius: 10; base: card.chosen === slot.index ? Look.fillHover : "transparent"
                  onClicked: { var act = slot.modelData[2]; root.open = false; act() }
                  Glyph { x: 11; width: 18; height: parent.height; text: slot.modelData[0]; font.pixelSize: 15; color: Look.dim }
                  Label { x: 38; width: parent.width - 48; height: parent.height; text: slot.modelData[1] }
                }
              }
            }
          }
        }
      }
    }
  }
}
