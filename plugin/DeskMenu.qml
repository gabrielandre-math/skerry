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
  // A click leaves it up; a pull ends where it is let go: on a line, which is chosen, or off the menu, which goes.
  property real since: 0
  signal loosed()
  property bool moving: true
  // What was under the pointer, and whether there are files to paste.
  property var file: []
  property var gadget: null
  property bool carried: false
  // "" is the menu itself; the others open inside it: "sort", "paper", "with", "pack", "more", "empty".
  property string page: ""
  function turn(to) { page = to }
  // What the trash holds, and which programs open what is under the pointer.
  property var bin: null
  property var openers: null
  Process { id: weighing; stdout: SplitParser { onRead: function(line) { try { root.bin = JSON.parse(line) } catch (e) {} } } }
  Process { id: asking; stdout: StdioCollector { onStreamFinished: { try { root.openers = JSON.parse(text) } catch (e) {} } } }
  function bytes(n) { var u = ["B", "KB", "MB", "GB", "TB"], i = 0; while (n >= 1000 && i < 4) { n /= 1000; i++ } return n.toLocaleString(Qt.locale(), "f", i && n < 10 ? 1 : 0) + " " + u[i] }
  Process { id: pasting; command: ["bash", "-c", "timeout 1 wl-paste --list-types 2>/dev/null | grep -qE 'gnome-copied-files|uri-list'"]; onExited: function(code) { root.carried = code === 0 } }
  Connections {
    target: Store
    function onDeskAsked(name, x, y) {
      if (name !== root.screenName) { root.open = false; return }
      var shelf = Store.shelves[name], desk = Store.desks[name]
      root.gadget = desk ? desk.cardAt(x, y) : null
      root.file = shelf && !root.gadget ? shelf.filesAt(x, y) : []
      pasting.running = true; root.page = ""; root.openers = null; root.bin = null
      if (shelf && !root.gadget) {
        if (!root.file.length) { weighing.command = [shelf.tool, "folders", "trash"]; weighing.running = true }
        else if (!root.file.some(function(e) { return e.dir })) { asking.command = [shelf.tool, "folders", "programs"].concat(shelf.pathsOf(root.file).slice(0, 40)); asking.running = true }
      }
      root.at = Qt.point(x, y); root.open = false; root.open = true; root.since = Date.now()
    }
    function onDeskLet(far) { if (root.open && far > 8 && (far > 24 || Date.now() - root.since > 250)) root.loosed() }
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
        var to = function(g, k, page) { return [g, Store.t(k), function() { root.turn(page) }, true, "󰅂"] }, title = function(k) { return ["󰅁", Store.t(k), function() { root.turn("") }, true] }
        if (root.page === "empty") return [{ ask: true }]
        if (root.page === "paper") return [title("desk.paper"), null, ["󰒭", Store.t("desk.next"), function() { Store.paper("next") }],
          [root.moving ? "󰏤" : "󰐊", Store.t(root.moving ? "desk.pause" : "desk.play"), function() { Store.run(root.moving ? "owe pause" : "owe resume") }],
          ["󰋩", Store.t("desk.choose"), function() { Store.run("uwsm-app -- $HOME/.local/bin/skerry-wallpapers") }],
          ["󰍉", Store.t("desk.find"), function() { Store.run("uwsm-app -- $HOME/.local/bin/skerry-wallpapers search") }]]
        if (root.page === "pack") return [title("desk.pack"), null].concat([["zip", "ZIP"], ["7z", "7z"], ["tar.zst", "TAR.ZST"], ["tar.gz", "TAR.GZ"]].map(function(p) { return ["󰗄", p[1], function() { shelf.pack(f, p[0]) }] }))
        if (root.page === "more") {
          out.push(title("desk.more"), null, ["󰌹", Store.t("desk.path"), function() { shelf.copyPath(f) }], ["󰌹", Store.t("desk.link"), function() { shelf.link(f) }], ["󰮝", Store.t("desk.gatherIn"), function() { shelf.gatherIn(f) }])
          if (f.length === 1 && /\.(png|jpe?g|webp|avif|bmp|gif|mp4|webm|mkv|mov)$/i.test(f[0].name)) out.push(["󰸉", Store.t("desk.wall"), function() { shelf.wall(f[0]) }])
          return out
        }
        if (root.page === "with") {
          var seen = {}, o = root.openers || { usual: "", apps: [] }
          out.push(title("desk.with"), null)
          ;[o.usual].concat(o.apps).forEach(function(id) { var p = id ? DesktopEntries.byId(id.replace(/\.desktop$/, "")) : null; if (!p || seen[id] || out.length > 9) return; seen[id] = true; var art = !p.icon ? "" : p.icon.charAt(0) === "/" ? "file://" + p.icon : Quickshell.iconPath(p.icon, true); out.push([art ? "" : "󰏗", p.name, function() { shelf.openWith(id, f) }, false, "", { icon: art, more: id === o.usual ? Store.t("desk.with.usual") : "" }]) })
          if (out.length > 2) out.push(null)
          out.push(["󰏌", Store.t("desk.with.other"), function() { shelf.reveal(f, "with") }])
          return out
        }
        if (root.page === "sort") {
          var way = function(by) { return ["", Store.t("desk.by." + by), function() { shelf.organize(by) }] }, stay = function(by) { return [shelf.sorted === by ? "󰄬" : "", Store.t("desk.stay." + by), function() { shelf.hold(by) }, true] }
          out.push(title("desk.sort"), null, way("kind"), way("name"), way("date"), null, stay("kind"), stay("name"), stay("date"))
          if (shelf.loose) out.push(null, ["󰉗", Store.t("desk.gather"), function() { shelf.gather() }])
          return out
        }
        if (f.length) {
          var one = f.length === 1 ? f[0] : null
          out.push(["󰏌", Store.t("desk.open"), function() { shelf.open(f) }])
          if (!f.some(function(e) { return e.dir })) out.push(to("󰏗", "desk.with", "with"))
          out.push(["󰉖", Store.t("desk.show"), function() { shelf.reveal(f) }])
          if (one && one.dir) out.push(["󰆍", Store.t("desk.terminal"), function() { shelf.terminal(one.path) }])
          out.push(null, ["󰆐", Store.t("desk.cut"), function() { shelf.carry(f, true) }], ["󰆏", Store.t("desk.copy"), function() { shelf.carry(f, false) }], ["󰆏", Store.t("desk.twin"), function() { shelf.duplicate(f) }])
          if (one) out.push(["󰘎", Store.t("desk.rename"), function() { shelf.rename(one.path) }])
          out.push(null)
          if (one && !one.dir && shelf.packed(one.name)) out.push(["󰗄", Store.t("desk.unpack"), function() { shelf.unpack(f) }])
          out.push(to("󰗄", "desk.pack", "pack"), to("󰇘", "desk.more", "more"))
          if (Services.on) out.push(null, ["󰭹", Store.t("desk.ask"), function() { Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/skerry-ask", "folders"].concat(f.map(function(e) { return e.path }))) }])
          out.push(null, ["󰩺", f.length > 1 ? Store.t("desk.trash.many").replace("%1", f.length) : Store.t("desk.trash"), function() { shelf.trash(f) }], null, ["󰋽", Store.t("desk.props"), function() { shelf.reveal(f, "props") }])
          return out
        }
        if (g) return g.offers.concat(g.offers.length ? [null] : [], [["󰐕", Store.t("desk.gadget"), function() { Store.panelRequested("gadgets", root.screenName) }], ["󰍴", Store.t("desk.gadget.drop"), g.drop]])
        if (shelf && shelf.here) {
          out.push(["󰉗", Store.t("desk.folder"), function() { shelf.make("folder", root.at.x, root.at.y) }], ["󰝒", Store.t("desk.file"), function() { shelf.make("file", root.at.x, root.at.y) }])
          if (root.carried) out.push(["󰆒", Store.t("desk.paste"), function() { shelf.paste(root.at.x, root.at.y) }], ["󰌹", Store.t("desk.paste.link"), function() { shelf.paste(root.at.x, root.at.y, true) }])
          if (shelf.back.length) out.push(["󰕌", Store.t("desk.undo"), function() { shelf.undo() }])
          if (shelf.ahead.length) out.push(["󰑎", Store.t("desk.redo"), function() { shelf.redo() }])
          out.push(null)
          if (shelf.entries.length > 1) out.push(to("󰒺", "desk.sort", "sort"))
          if (shelf.ready) out.push(["󰉖", Store.t("desk.files"), function() { Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/skerry-files", shelf.dir]) }])
          out.push(["󰆍", Store.t("desk.terminal"), function() { shelf.terminal() }], null)
        }
        out.push(["󰕮", Store.t("desk.gadget"), function() { Store.panelRequested("gadgets", root.screenName) }])
        out.push(Look.prefs.desk === false ? ["󰈈", Store.t("desk.gadgets.on"), function() { Look.choose("desk", true) }] : ["󰈉", Store.t("desk.gadgets.off"), function() { Look.choose("desk", false) }], null)
        out.push(to("󰸉", "desk.paper", "paper"), ["󰏘", Store.t("desk.theme"), function() { Store.run("omarchy-shell shell summon omarchy.image-picker '{\"source\":\"themes\"}'") }],
          ["󰕰", Store.t("desk.arrange"), function() { Store.panelRequested("arrange", root.screenName) }],
          ["󰒓", Store.t("desk.settings"), function() { Store.run("uwsm-app -- $HOME/.local/bin/skerry-settings desktop") }])
        if (shelf) {
          var n = root.bin && root.bin.done ? root.bin.items : 0
          out.push(null, ["󰩹", Store.t("desk.bin"), function() { shelf.openTrash() }, false, "", { more: n ? n.toLocaleString(Qt.locale(), "f", 0) : "" }], ["󰩺", Store.t("desk.empty"), function() { root.turn("empty") }, true, "", { off: !n, crit: n > 0 }])
        }
        return out
      }
      readonly property real tall: actions.reduce(function(sum, a) { return sum + (!a ? 11 : a.ask ? 128 : 34) }, 12)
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
      Spring { id: born; from: 0; target: root.open ? 1 : 0; kind: root.open ? Pace.open : Pace.close }
      Item {
        id: card
        x: win.room; y: win.room + (win.up ? win.most - height : 0); width: 256; height: tall_.value
        Spring { id: tall_; target: win.tall; kind: Pace.move; rest: 0.2; Component.onCompleted: jump(win.tall) }
        focus: true
        property int chosen: -1
        HoverHandler { id: inside }
        Connections { target: root; function onLoosed() { if (card.chosen >= 0 && win.actions[card.chosen]) card.go(win.actions[card.chosen]); else if (!inside.hovered) root.open = false } }
        function step(by) { if (winks.running) return; var n = chosen < 0 && by < 0 ? 0 : chosen; for (var i = 0; i < win.actions.length; i++) { n = (n + by + win.actions.length) % win.actions.length; var a = win.actions[n]; if (a && !(a[5] && a[5].off)) break } chosen = n }
        // On the page that asks, the way back is the one at hand.
        property bool sure: false
        readonly property bool asked: root.page === "empty"
        onAskedChanged: sure = false
        function answer(yes) { if (yes) { root.open = false; win.shelf.empty() } else root.turn("") }
        Keys.onEscapePressed: if (root.page) root.turn(""); else root.open = false
        Keys.onDownPressed: step(1)
        Keys.onUpPressed: step(-1)
        Keys.onReturnPressed: if (asked) answer(sure); else if (chosen >= 0) go(win.actions[chosen])
        Keys.onEnterPressed: if (asked) answer(sure); else if (chosen >= 0) go(win.actions[chosen])
        Keys.onRightPressed: if (asked) sure = true; else if (chosen >= 0 && win.actions[chosen][4]) go(win.actions[chosen])
        Keys.onLeftPressed: if (asked) sure = false; else if (root.page) go(win.actions[0])
        Keys.onTabPressed: if (asked) sure = !sure; else step(1)
        function go(a) { if (a[5] && a[5].off || winks.running) return; if (a[3]) { chosen = -1; a[2](); return } winks.row = a; if (Pace.blink) { winks.dark = true; winks.restart() } else done() }
        function done() { var a = winks.row; winks.row = null; chosen = -1; root.open = false; if (a) a[2]() }
        // The chosen row goes dark and lights again before anything happens.
        Timer { id: winks; property var row: null; property bool dark: false; interval: Pace.blink / 2; onTriggered: if (dark) { dark = false; restart() } else card.done() }
        opacity: Math.min(1, born.value * 1.5); scale: 0.82 + 0.18 * born.value
        transformOrigin: win.up ? (win.back ? Item.BottomRight : Item.BottomLeft) : win.back ? Item.TopRight : Item.TopLeft
        Glass { anchors.fill: parent; radius: 16; tint: Look.panel; deep: true }
        Item { anchors.fill: parent; clip: tall_.running
        Column {
          id: rows
          x: 6; y: 6; width: parent.width - 12
          Connections { target: root; function onPageChanged() { slip.x = root.page ? 26 : -26; slip.jump_(); rows.opacity = 0; fadeIn.restart() } }
          transform: Translate { id: slip; function jump_() { glide.restart() } }
          NumberAnimation { id: glide; target: slip; property: "x"; to: 0; duration: Pace.turn; easing.type: Easing.OutCubic }
          NumberAnimation { id: fadeIn; target: rows; property: "opacity"; to: 1; duration: Pace.fade }
          Repeater {
            model: win.actions
            Loader {
              id: slot
              required property var modelData
              required property int index
              width: parent.width; height: !modelData ? 11 : modelData.ask ? 128 : 34
              sourceComponent: !modelData ? cut : modelData.ask ? question : line
              Component {
                id: question
                Item {
                  Label { x: 11; y: 12; width: parent.width - 22; text: Store.t("desk.empty.ask"); font.pixelSize: 15; font.weight: Font.DemiBold }
                  Label { x: 11; y: 36; width: parent.width - 22; wrapMode: Text.Wrap; maximumLineCount: 2; lineHeight: 1.05; font.pixelSize: 12; color: Look.dim; text: { var b = root.bin; return b ? Store.t("desk.empty.what").arg(b.items === 1 ? Store.t("desk.item") : Store.t("desk.items").arg(b.items.toLocaleString(Qt.locale(), "f", 0))).arg(root.bytes(b.size)) : "" } }
                  Row {
                    x: 11; y: 82; spacing: 8
                    Repeater {
                      model: [false, true]
                      Press {
                        required property bool modelData
                        width: (slot.width - 30) / 2; height: 34; radius: 17; activeFocusOnTab: false
                        base: modelData ? Look.crit : Look.fill; hover: modelData ? Qt.darker(Look.crit, 1.12) : Look.fillHover
                        onClicked: card.answer(modelData)
                        Rectangle { visible: card.sure === parent.parent.modelData; anchors.fill: parent; anchors.margins: -3; radius: 20; color: "transparent"; border.width: 2; border.color: Look.accent }
                        Label { anchors.centerIn: parent; text: Store.t(parent.parent.modelData ? "desk.empty.yes" : "desk.cancel"); font.weight: Font.DemiBold; color: parent.parent.modelData ? "#ffffff" : Look.text }
                      }
                    }
                  }
                }
              }
              Component { id: cut; Item { Rectangle { x: 10; y: 5; width: parent.width - 20; height: 1; color: Look.line } } }
              Component {
                id: line
                Press {
                  readonly property var more: slot.modelData[5] || ({})
                  enabled: !more.off; opacity: more.off ? 0.4 : 1
                  radius: 10; base: card.chosen === slot.index && !winks.dark ? Look.fillHover : "transparent"; hover: base; activeFocusOnTab: false
                  onHoveredChanged: if (winks.running) return; else if (hovered) card.chosen = slot.index; else if (card.chosen === slot.index) card.chosen = -1
                  onClicked: card.go(slot.modelData)
                  Glyph { x: 11; width: 18; height: parent.height; text: slot.modelData[0]; font.pixelSize: 15; color: slot.modelData[5] && slot.modelData[5].crit ? Look.crit : Look.dim }
                  Loader { active: !!(slot.modelData[5] && slot.modelData[5].icon); x: 10; anchors.verticalCenter: parent.verticalCenter; width: 20; height: 20; sourceComponent: Crisp { source: slot.modelData[5].icon; pixels: 32 } }
                  Label { x: 38; width: parent.width - 48 - aside.implicitWidth; height: parent.height; text: slot.modelData[1]; color: slot.modelData[5] && slot.modelData[5].crit ? Look.crit : Look.text }
                  Label { id: aside; anchors.right: parent.right; anchors.rightMargin: 12; height: parent.height; text: slot.modelData[5] && slot.modelData[5].more || ""; font.pixelSize: 12; color: Look.dim }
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
