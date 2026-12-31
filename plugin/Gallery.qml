import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "."

// Every gadget there is, as it will look, to put on the desktop with one touch.
Scope {
  id: root
  required property var screen
  property string screenName: ""
  property bool open: false
  // Built when it is called, and gone once it has left the screen.
  property bool alive: false
  onOpenChanged: if (open) alive = true
  Connections { target: Store; function onPanelRequested(panel, name) { root.open = panel === "gadgets" && name === root.screenName && !root.open } function onDeskAsked() { root.open = false } }

  LazyLoader {
    active: root.alive
    component: PanelWindow {
      id: win
      readonly property bool leaving: born.value > 0.01
      onLeavingChanged: if (!leaving && !root.open) Qt.callLater(function() { if (!root.open) root.alive = false })
      readonly property real room: 30
      screen: root.screen
      visible: root.open || leaving
      color: "transparent"
      exclusionMode: ExclusionMode.Ignore
      implicitWidth: 784 + room * 2; implicitHeight: Math.min((root.screen ? root.screen.height : 1080) - 120, 760) + room * 2
      WlrLayershell.namespace: "skerry"
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: !root.open ? WlrKeyboardFocus.None : primed.done ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
      mask: Region { item: root.open ? card : null }
      Timer { id: primed; property bool done: false; interval: 140; running: root.open && !done; onTriggered: done = true }
      HyprlandFocusGrab { active: root.open && primed.done; windows: [win]; onCleared: root.open = false }
      Spring { id: born; target: root.open ? 1 : 0; frequency: root.open ? 18 : 28; damping: root.open ? 0.78 : 1 }
      Item {
        id: card
        anchors.fill: parent; anchors.margins: win.room
        focus: true
        Keys.onEscapePressed: root.open = false
        opacity: Math.min(1, born.value * 1.5); scale: 0.92 + 0.08 * born.value
        Glass { anchors.fill: parent; radius: 30; tint: Look.panel; deep: true }
        Label { x: 28; y: 22; text: Store.t("g.title"); font.family: Look.display; font.pixelSize: 22; font.weight: Font.DemiBold }
        Label { x: 28; y: 52; text: Store.t("g.note"); font.pixelSize: 13; color: Look.dim }
        Press { anchors.right: parent.right; anchors.rightMargin: 18; y: 18; width: 32; height: 32; radius: 16; activeFocusOnTab: false; onClicked: root.open = false; Glyph { anchors.centerIn: parent; text: "󰅖"; font.pixelSize: 14; color: Look.dim } }
        Flickable {
          id: view
          x: 28; y: 88; width: parent.width - 56; height: parent.height - y - 14; clip: true; contentHeight: Math.max(left_.height, right_.height) + 14; boundsBehavior: Flickable.StopAtBounds
          // In two columns, each kind where there is more room.
          readonly property var sides: {
            var out = [[], []], tall = [0, 0], small = Gadgets.kinds.filter(function(k) { return !k.wide }), big = Gadgets.kinds.filter(function(k) { return k.wide })
            for (var i = 0; i < small.length; i += 2) { var s = tall[0] <= tall[1] ? 0 : 1; out[s].push(small.slice(i, i + 2)); tall[s] += 206 }
            big.forEach(function(k) { var s = tall[0] <= tall[1] ? 0 : 1; out[s].push([k]); tall[s] += (k.most || 158) + 48 })
            return out
          }
          component Side: Column {
            id: side
            property var rows: []
            width: 352; spacing: 14
            Repeater {
              model: side.rows
              Row {
                id: line
                required property var modelData
                spacing: 14
                Repeater {
                  model: line.modelData
                  Item {
                    id: one
                    required property var modelData
                    readonly property bool on: Gadgets.has(modelData.id)
                    width: modelData.wide ? 344 : 165; height: pic.height * pic.scale + 38
                    Slab {
                      id: pic
                      flat: true; width: one.modelData.wide ? 330 : 158; height: face.item ? face.item.implicitHeight : 158; transformOrigin: Item.TopLeft
                      Loader { id: face; anchors.fill: parent; source: one.modelData.file; onLoaded: { if (item.preview !== undefined) item.preview = true; if (one.modelData.link) item.link = one.modelData.link } }
                      Rectangle { anchors.fill: parent; radius: 28; color: "transparent"; border.width: 2; border.color: one.on ? Look.accent : "transparent"; Behavior on border.color { ColorAnimation { duration: 160 } } }
                    }
                    Press {
                      width: pic.width; height: pic.height; radius: 28; hover: Qt.alpha(Look.text, 0.05); activeFocusOnTab: false; onClicked: one.turn()
                    }
                    function turn() { if (one.on) { var d = Store.desks[Store.homeScreen]; if (d) d.drop(modelData.id); else Gadgets.drop(modelData.id) } else Gadgets.put(modelData.id) }
                    Label { x: 6; y: pic.height + 8; height: 22; width: pic.width - put.width - 14; text: one.modelData.name || Store.t("g.is." + one.modelData.id); font.pixelSize: 13; font.weight: Font.Medium }
                    Press {
                      id: put
                      x: pic.width - width; y: pic.height + 7; width: word.implicitWidth + 22; height: 24; radius: 12; activeFocusOnTab: false; base: one.on ? Look.fill : Look.accent; hover: one.on ? Look.fillHover : Qt.lighter(Look.accent, 1.08); onClicked: one.turn()
                      Label { id: word; anchors.centerIn: parent; font.pixelSize: 12; font.weight: Font.Medium; color: one.on ? Look.text : Look.accentText; text: Store.t(one.on ? "g.drop" : "g.put") }
                    }
                  }
                }
              }
            }
          }
          Side { id: left_; rows: view.sides[0] }
          Side { id: right_; x: view.width - 344; rows: view.sides[1] }
        }
      }
    }
  }
}
