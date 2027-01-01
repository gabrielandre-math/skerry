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
  // One of them in the hand, on its way to the desktop: the gallery leaves the desktop in sight until it is let go.
  property bool pulling: false
  readonly property var host: pulling ? Store.desks[screenName] || null : null
  readonly property bool away: host !== null && host.guest !== null && !host.settling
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
      Spring { id: born; from: 0; target: root.open && !root.away ? 1 : 0; kind: root.open && !root.away ? Pace.open : Pace.close }
      Item {
        id: card
        anchors.fill: parent; anchors.margins: win.room
        focus: true
        Keys.onEscapePressed: { if (root.pulling) { if (root.host) root.host.giveBack() } else root.open = false }
        opacity: Math.min(1, born.value * 1.5); scale: 0.92 + 0.08 * born.value
        Tips {}
        Glass { anchors.fill: parent; radius: 30; tint: Look.panel; deep: true }
        Label { x: 28; y: 22; text: Store.t("g.title"); font.family: Look.display; font.pixelSize: 22; font.weight: Font.DemiBold }
        Label { x: 28; y: 52; text: Store.t("g.note"); font.pixelSize: 13; color: Look.dim }
        Press { tip: "close"; anchors.right: parent.right; anchors.rightMargin: 18; y: 18; width: 32; height: 32; radius: 16; onClicked: root.open = false; Glyph { anchors.centerIn: parent; text: "󰅖"; font.pixelSize: 14; color: Look.dim } }
        Flickable {
          id: view
          Reel { flick: view }
          x: 28; y: 88; width: parent.width - 56; height: parent.height - y - 14; clip: true; contentHeight: Math.max(left_.height, right_.height) + 14; boundsBehavior: Flickable.StopAtBounds
          // The window comes up empty, at once; then one picture a frame, the ones in sight first.
          property int reached: 0
          readonly property int all: Math.max(sides[0].length, sides[1].length) * 4
          FrameAnimation { running: view.reached < view.all && win.backingWindowVisible; onTriggered: view.reached++ }
          // In two columns, each kind where there is more room.
          // How tall each one is there, near enough to share them out.
          readonly property var tallness: ({ now: 92, assistant: 242, weather: 182, music: 86, agenda: 200, todos: 190, note: 172, load: 118, photo: 196, world: 104, sound: 104 })
          // Shared out again only when there is another one, not every time a service tells something new.
          readonly property string there: Gadgets.kinds.map(function(k) { return k.id + "/" + (k.name || "") + "/" + (k.most || "") }).join(" ")
          onThereChanged: sides = share()
          property var sides: share()
          function share() {
            var out = [[], []], tall = [0, 0], small = Gadgets.kinds.filter(function(k) { return !k.wide }), big = Gadgets.kinds.filter(function(k) { return k.wide })
            for (var i = 0; i < small.length; i += 2) { var s = tall[0] <= tall[1] ? 0 : 1; out[s].push(small.slice(i, i + 2)); tall[s] += 206 }
            big.forEach(function(k) { var s = tall[0] <= tall[1] ? 0 : 1; out[s].push([k]); tall[s] += (k.most || tallness[k.id] || 158) + 48 })
            return out
          }
          component Side: Column {
            id: side
            property var rows: []
            property int at: 0
            width: 352; spacing: 14
            Repeater {
              // All of them are there from the first frame, empty: a list that grows by its number is made again whole at every step.
              model: side.rows.length
              Loader {
                id: line
                required property int index
                active: index < 4 + Math.floor(view.reached / 4)
                sourceComponent: Row {
                  spacing: 14
                  Repeater {
                    model: side.rows[line.index]
                    Item {
                      id: one
                      required property var modelData
                      readonly property bool on: Gadgets.has(modelData.id)
                      required property int index
                      // The order in which they are made: from the top, one side and then the other.
                      readonly property int nth: line.index * 4 + side.at * 2 + index
                      width: modelData.wide ? 344 : 165; height: pic.height + 38
                      // Its place is there from the first frame, and what goes in it comes as soon as it is made.
                      Rectangle { anchors.fill: pic; radius: 28; color: Look.fill; visible: pic.opacity < 1 }
                      Loader {
                        id: pic
                        width: one.modelData.wide ? 330 : 158; height: item ? item.height : one.modelData.most || ({ agenda: 232, todos: 250, habits: 100 })[one.modelData.id] || view.tallness[one.modelData.id] || 158
                        active: view.reached > one.nth; asynchronous: true
                        opacity: status === Loader.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Pace.fade } }
                        sourceComponent: Slab {
                          flat: true; width: pic.width; height: face.item ? face.item.implicitHeight : 158
                          Loader { id: face; anchors.fill: parent; source: one.modelData.file; onLoaded: { if (item.preview !== undefined) item.preview = true; if (one.modelData.link) item.link = one.modelData.link; if (one.modelData.board) item.board = one.modelData.board } }
                          Rectangle { anchors.fill: parent; radius: 28; color: "transparent"; border.width: 2; border.color: one.on ? Look.accent : "transparent"; Behavior on border.color { ColorAnimation { duration: Pace.fade } } }
                        }
                      }
                      Press {
                        width: pic.width; height: pic.height; radius: 28; hover: Qt.alpha(Look.text, 0.05); activeFocusOnTab: false; onClicked: one.turn()
                      }
                      DragHandler {
                        property var desk: null
                        property point grip
                        // The window lies in the middle of the screen.
                        readonly property point edge: Qt.point((root.screen.width - win.width) / 2, (root.screen.height - win.height) / 2)
                        target: null; enabled: !one.on; acceptedButtons: Qt.LeftButton; dragThreshold: 9; grabPermissions: PointerHandler.CanTakeOverFromAnything
                        onActiveChanged: {
                          if (!active) { root.pulling = false; if (desk) desk.put(); desk = null; return }
                          var d = Store.desks[root.screenName], p = pic.mapToItem(null, 0, 0), s = centroid.scenePressPosition
                          grip = Qt.point(s.x - p.x, s.y - p.y)
                          if (d && d.adopt(one.modelData, pic, edge.x + p.x, edge.y + p.y)) { desk = d; root.pulling = true }
                        }
                        onCentroidChanged: if (active && desk && !desk.settling) desk.carry(Math.max(4, Math.min(desk.wide - pic.width - 4, edge.x + centroid.scenePosition.x - grip.x)), Math.max(4, Math.min(desk.tall - pic.height - 4, edge.y + centroid.scenePosition.y - grip.y)))
                      }
                      function turn() { if (one.on) { var d = Store.desks[Store.homeScreen]; if (d) d.drop(modelData.id); else Gadgets.drop(modelData.id) } else Gadgets.put(modelData.id) }
                      Label { x: 6; y: pic.height + 8; height: 22; width: pic.width - put.width - 14; text: one.modelData.name || Store.t("g.is." + one.modelData.id); font.pixelSize: 13; font.weight: Font.Medium }
                      Press {
                        id: put
                        x: pic.width - width; y: pic.height + 7; width: word.implicitWidth + 22; height: 24; radius: 12; base: one.on ? Look.fill : Look.accent; hover: one.on ? Look.fillHover : Qt.lighter(Look.accent, 1.08); onClicked: one.turn()
                        Label { id: word; anchors.centerIn: parent; font.pixelSize: 12; font.weight: Font.Medium; color: one.on ? Look.text : Look.accentText; text: Store.t(one.on ? "g.drop" : "g.put") }
                      }
                    }
                  }
                }
              }
            }
          }
          Side { id: left_; rows: view.sides[0] }
          Side { id: right_; at: 1; x: view.width - 344; rows: view.sides[1] }
        }
      }
    }
  }
}
