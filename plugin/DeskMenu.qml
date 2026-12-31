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
  // Built when it is called, and gone once it has left the screen.
  property bool alive: false
  onOpenChanged: if (open) alive = true
  property point at
  property bool moving: true
  // What was under the pointer, and whether there are files to paste.
  property var file: []
  property var gadget: null
  property bool carried: false
  // "" is the menu itself; "sort" is the page of the organiser.
  property string page: ""
  Process { id: pasting; command: ["bash", "-c", "timeout 1 wl-paste --list-types 2>/dev/null | grep -qE 'gnome-copied-files|uri-list'"]; onExited: function(code) { root.carried = code === 0 } }
  Connections {
    target: Store
    function onDeskAsked(name, x, y) {
      if (name !== root.screenName) { root.open = false; return }
      var shelf = Store.shelves[name], desk = Store.desks[name]
      root.gadget = desk ? desk.cardAt(x, y) : null
      root.file = shelf && !root.gadget ? shelf.filesAt(x, y) : []
      pasting.running = true; root.page = ""
      root.at = Qt.point(x, y); root.open = false; root.open = true
    }
  }
  Process { running: root.open; command: ["owe", "status"]; stdout: StdioCollector { onStreamFinished: { try { root.moving = !JSON.parse(text).manual_pause } catch (e) {} } } }

  LazyLoader {
    active: root.alive
    component: PanelWindow {
      id: win
      readonly property bool leaving: born.value > 0.01
      onLeavingChanged: if (!leaving && !root.open) Qt.callLater(function() { if (!root.open) root.alive = false })
      readonly property var shelf: Store.shelves[root.screenName] || null
      // What is under the pointer comes first; what the desktop itself can do, after.
      readonly property var actions: {
        var out = [], shelf = win.shelf, f = root.file, g = root.gadget
        if (root.page === "sort") {
          var way = function(by) { return ["", Store.t("desk.by." + by), function() { shelf.organize(by) }] }, stay = function(by) { return [shelf.sorted === by ? "󰄬" : "", Store.t("desk.stay." + by), function() { shelf.hold(by) }, true] }
          out.push(["󰅁", Store.t("desk.sort"), function() { root.page = "" }, true], null, way("kind"), way("name"), way("date"), null, stay("kind"), stay("name"), stay("date"))
          if (shelf.loose) out.push(null, ["󰉗", Store.t("desk.gather"), function() { shelf.gather() }])
          return out
        }
        if (f.length) {
          var one = f.length === 1 ? f[0] : null
          out.push(["󰏌", Store.t("desk.open"), function() { shelf.open(f) }])
          if (one) out.push(["󰉖", Store.t("desk.show"), function() { Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/skerry-files", shelf.dir]) }])
          if (one && one.dir) out.push(["󰆍", Store.t("desk.terminal"), function() { shelf.terminal(one.path) }])
          out.push(null, ["󰆐", Store.t("desk.cut"), function() { shelf.carry(f, true) }], ["󰆏", Store.t("desk.copy"), function() { shelf.carry(f, false) }])
          if (one) out.push(["󰘎", Store.t("desk.rename"), function() { shelf.rename(one.path) }])
          if (Services.on) out.push(null, ["󰭹", Store.t("desk.ask"), function() { Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/skerry-ask", "files"].concat(f.map(function(e) { return e.path }))) }])
          out.push(null, ["󰩺", f.length > 1 ? Store.t("desk.trash.many").replace("%1", f.length) : Store.t("desk.trash"), function() { shelf.trash(f) }])
          return out
        }
        if (g) return g.offers.concat(g.offers.length ? [null] : [], [["󰐕", Store.t("desk.gadget"), function() { Store.panelRequested("gadgets", root.screenName) }], ["󰍴", Store.t("desk.gadget.drop"), g.drop]])
        if (shelf && shelf.here) {
          out.push(["󰉗", Store.t("desk.folder"), function() { shelf.make("folder", root.at.x, root.at.y) }], ["󰝒", Store.t("desk.file"), function() { shelf.make("file", root.at.x, root.at.y) }])
          if (root.carried) out.push(["󰆒", Store.t("desk.paste"), function() { shelf.paste(root.at.x, root.at.y) }])
          if (shelf.back.length) out.push(["󰕌", Store.t("desk.undo"), function() { shelf.undo() }])
          if (shelf.entries.length > 1) out.push(["󰒺", Store.t("desk.sort"), function() { root.page = "sort" }, true, "󰅂"])
          out.push(["󰆍", Store.t("desk.terminal"), function() { shelf.terminal() }], null)
        }
        out.push(["󰕮", Store.t("desk.gadget"), function() { Store.panelRequested("gadgets", root.screenName) }])
        out.push(Look.prefs.desk === false ? ["󰈈", Store.t("desk.gadgets.on"), function() { Look.choose("desk", true) }] : ["󰈉", Store.t("desk.gadgets.off"), function() { Look.choose("desk", false) }], null)
        out.push(["󰒭", Store.t("desk.next"), function() { Store.paper("next") }],
          [root.moving ? "󰏤" : "󰐊", Store.t(root.moving ? "desk.pause" : "desk.play"), function() { Store.run(root.moving ? "owe pause" : "owe resume") }],
          ["󰋩", Store.t("desk.choose"), function() { Store.run("uwsm-app -- $HOME/.local/bin/skerry-wallpapers") }],
          ["󰍉", Store.t("desk.find"), function() { Store.run("uwsm-app -- $HOME/.local/bin/skerry-wallpapers search") }], null,
          ["󰏘", Store.t("desk.theme"), function() { Store.run("omarchy-shell shell summon omarchy.image-picker '{\"source\":\"themes\"}'") }],
          ["󰕰", Store.t("desk.arrange"), function() { Store.panelRequested("arrange", root.screenName) }],
          ["󰒓", Store.t("desk.settings"), function() { Store.run("uwsm-app -- $HOME/.local/bin/skerry-settings desktop") }])
        return out
      }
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
      implicitWidth: 256 + room * 2; implicitHeight: most + room * 2
      // The window keeps the size of the longest page; the card is what grows and folds inside it.
      property real most: tall
      onTallChanged: most = Math.max(most, tall)
      margins { left: Math.round((back ? root.at.x - 256 : root.at.x) - room); top: Math.round((up ? root.at.y - most : root.at.y) - room) }
      WlrLayershell.namespace: "skerry"
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: !root.open ? WlrKeyboardFocus.None : primed.done ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
      mask: Region { item: root.open ? card : null }
      Timer { id: primed; property bool done: false; interval: 120; running: root.open && !done; onTriggered: done = true }
      HyprlandFocusGrab { active: root.open && primed.done; windows: [win]; onCleared: root.open = false }
      Spring { id: born; target: root.open ? 1 : 0; frequency: root.open ? 24 : 30; damping: root.open ? 0.8 : 1 }
      Item {
        id: card
        x: win.room; y: win.room + (win.up ? win.most - height : 0); width: 256; height: tall_.value
        Spring { id: tall_; target: win.tall; frequency: 22; damping: 0.85; rest: 0.2; Component.onCompleted: jump(win.tall) }
        focus: true
        property int chosen: -1
        function step(by) { var n = chosen; do n = (n + by + win.actions.length) % win.actions.length; while (!win.actions[n]); chosen = n }
        Keys.onEscapePressed: root.open = false
        Keys.onDownPressed: step(1)
        Keys.onUpPressed: step(-1)
        Keys.onReturnPressed: if (chosen >= 0) go(win.actions[chosen])
        function go(a) { chosen = -1; if (!a[3]) root.open = false; a[2]() }
        opacity: Math.min(1, born.value * 1.5); scale: 0.82 + 0.18 * born.value
        transformOrigin: win.up ? (win.back ? Item.BottomRight : Item.BottomLeft) : win.back ? Item.TopRight : Item.TopLeft
        Glass { anchors.fill: parent; radius: 16; tint: Look.panel; deep: true }
        Item { anchors.fill: parent; clip: tall_.running
        Column {
          id: rows
          x: 6; y: 6; width: parent.width - 12
          Connections { target: root; function onPageChanged() { slip.x = root.page ? 26 : -26; slip.jump_(); rows.opacity = 0; fadeIn.restart() } }
          transform: Translate { id: slip; function jump_() { glide.restart() } }
          NumberAnimation { id: glide; target: slip; property: "x"; to: 0; duration: 220; easing.type: Easing.OutCubic }
          NumberAnimation { id: fadeIn; target: rows; property: "opacity"; to: 1; duration: 170 }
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
                  onClicked: card.go(slot.modelData)
                  Glyph { x: 11; width: 18; height: parent.height; text: slot.modelData[0]; font.pixelSize: 15; color: Look.dim }
                  Label { x: 38; width: parent.width - 48; height: parent.height; text: slot.modelData[1] }
                  Glyph { visible: !!slot.modelData[4]; anchors.right: parent.right; anchors.rightMargin: 8; width: 18; height: parent.height; text: slot.modelData[4] || ""; font.pixelSize: 15; color: Look.dim }
                }
              }
            }
          }
        }
        }
      }
    }
  }
}
