import QtQuick
import Quickshell
import "Kit"

// The top of the window: the tabs, where one is and how to get elsewhere, and what can be done with what is chosen.
Item {
  id: deck
  required property var app
  required property bool narrow
  property alias address: address
  property alias search: search
  property bool editing: false
  readonly property bool some: app.paths.length > 0
  readonly property bool bin: app.inTrash
  signal asked(real x, real y, string what, var thing)
  signal released()
  height: 130

  component Tool: Press {
    id: tool
    property string glyph: ""
    // Its own name, with the keys beside it.
    property string hint: ""
    property string keys: ""
    property bool can: true
    property bool on: false
    width: 34; height: 32; radius: 9; enabled: can; opacity: can ? 1 : 0.34; activeFocusOnTab: false
    base: on ? Look.fillHover : "transparent"
    Behavior on opacity { NumberAnimation { duration: Pace.tint } }
    Glyph { anchors.fill: parent; text: tool.glyph; font.pixelSize: 16 }
    Tip { visible: tool.hovered && !tool.down && tool.hint !== "" && !deck.app.menuUp; text: tool.hint + (tool.keys ? "  " + tool.keys : ""); y: tool.height + 6; x: (tool.width - width) / 2 }
  }
  component Split: Rectangle { width: 1; height: 18; color: Look.line; anchors.verticalCenter: parent ? parent.verticalCenter : undefined }
  function under(item) { return item.mapToItem(null, 0, item.height + 4) }

  // ---- tabs
  readonly property real tabWidth: Math.min(200, (width - 152) / Math.max(1, app.tabs.length))
  Rectangle { x: 86 + tabAt.value; y: 10; width: tabWide.value; height: 32; radius: 10; color: Look.fillHover; Spring { id: tabAt; target: deck.app.current * (deck.tabWidth + 4); kind: Pace.move; rest: 0.05 } Spring { id: tabWide; target: deck.tabWidth; kind: Pace.move; rest: 0.05 } }
  Repeater {
    model: ScriptModel { values: deck.app.tabs.map(function(t) { return t.id }) }
    Item {
      id: tab
      required property int modelData
      required property int index
      readonly property var it: deck.app.tabs[index] || null
      property bool held: false
      property real drawnTo: 0
      x: 86 + (held ? drawnTo : slot.value); y: 10; z: held ? 2 : 0
      width: deck.tabWidth; height: 32
      Spring { id: slot; target: tab.index * (deck.tabWidth + 4); value: tab.index * (deck.tabWidth + 4); kind: Pace.move; rest: 0.05 }
      opacity: Math.min(1, born.value * 1.5); transform: Translate { y: (1 - born.value) * 12 }
      Spring { id: born; from: 0; target: 1; kind: Pace.open }
      Press {
        id: ear
        anchors.fill: parent; radius: 10; activeFocusOnTab: false
        base: drop.containsDrag ? Qt.alpha(Look.accent, 0.26) : "transparent"; hover: tab.index === deck.app.current ? "transparent" : Look.fill
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        onClicked: function(m) { if (m.button === Qt.MiddleButton) deck.app.closeTab(tab.index); else if (m.button === Qt.RightButton) { var p = mapToItem(null, m.x, m.y); deck.app.finger = ear.finger; deck.asked(p.x, p.y, "tab", tab.index) } else deck.app.current = tab.index }
        Label { x: 13; width: parent.width - 42; height: parent.height; text: tab.it ? deck.app.title(tab.it.path) : ""; color: tab.index === deck.app.current ? Look.text : Look.dim }
      }
      HoverHandler { id: pull }
      // Pulled along the row, a tab takes another place.
      DragHandler {
        target: null; yAxis.enabled: false; dragThreshold: 6; grabPermissions: PointerHandler.CanTakeOverFromAnything; enabled: deck.app.tabs.length > 1
        property real from: 0
        onActiveChanged: if (active) { deck.app.current = tab.index; from = slot.value; tab.drawnTo = from; tab.held = true } else if (tab.held) { slot.jump(tab.drawnTo); tab.held = false; slot.running = true }
        onActiveTranslationChanged: { if (!active) return; tab.drawnTo = Math.max(0, Math.min((deck.app.tabs.length - 1) * (deck.tabWidth + 4), from + activeTranslation.x)); var to = Math.round(tab.drawnTo / (deck.tabWidth + 4)); if (to !== tab.index) deck.app.moveTab(tab.index, to) }
      }
      Press { opacity: pull.hovered || tab.index === deck.app.current ? 1 : 0; anchors.right: parent.right; anchors.rightMargin: 5; anchors.verticalCenter: parent.verticalCenter; width: 22; height: 22; radius: 8; tip: "close"; activeFocusOnTab: false; onClicked: deck.app.closeTab(tab.index); Glyph { anchors.fill: parent; text: "󰅖"; font.pixelSize: 12; color: Look.dim } Behavior on opacity { NumberAnimation { duration: Pace.tint } } }
      DropArea {
        id: drop
        anchors.fill: parent; keys: ["text/uri-list"]
        onEntered: function(d) { over.restart(); if (tab.it) deck.app.aim(tab.it.path, d) }
        onExited: { over.stop(); deck.app.aim("", null) }
        onDropped: function(d) { over.stop(); deck.app.aim("", null); if (tab.it) deck.app.land(d, tab.it.path) }
      }
      Timer { id: over; interval: 600; onTriggered: deck.app.current = tab.index }
    }
  }
  Tool { id: plus; x: 86 + plusAt.value; y: 10; width: 32; height: 32; glyph: "󰐕"; hint: deck.app.t("fm.tab.new"); keys: "Ctrl+T"; onClicked: deck.app.openTab(deck.app.path); Spring { id: plusAt; target: deck.app.tabs.length * (deck.tabWidth + 4); kind: Pace.move; rest: 0.05 } }

  // ---- where
  Row {
    id: nav
    x: 12; y: 50; height: 34; spacing: 2
    Press {
      id: fold
      width: 34; height: 32; radius: 9; activeFocusOnTab: false; onClicked: deck.app.turnSide()
      Rectangle {
        anchors.centerIn: parent; width: 18; height: 14; radius: 4; color: "transparent"; border.width: 1.4; border.color: Look.text
        Rectangle { x: 6; y: 1.4; width: 1.4; height: parent.height - 2.8; color: parent.border.color }
        Rectangle { x: 2.6; y: 2.6; width: 2.4; height: parent.height - 5.2; radius: 1; color: parent.border.color; opacity: deck.app.sideOpen ? 0.55 : 0; Behavior on opacity { NumberAnimation { duration: Pace.fade } } }
      }
      Tip { visible: fold.hovered && !deck.app.menuUp; y: fold.height + 6; text: deck.app.t(deck.app.sideOpen ? "s.side.hide" : "s.side.show") }
    }
    Tool { glyph: "󰁍"; hint: deck.app.t("back"); keys: "Alt+←"; can: deck.app.canBack; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: function(m) { if (m.button === Qt.RightButton) { var p = deck.under(this); deck.app.finger = finger; deck.asked(p.x, p.y, "back", null) } else deck.app.goBack() } }
    Tool { glyph: "󰁔"; hint: deck.app.t("forward"); keys: "Alt+→"; can: deck.app.canAhead; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: function(m) { if (m.button === Qt.RightButton) { var p = deck.under(this); deck.app.finger = finger; deck.asked(p.x, p.y, "ahead", null) } else deck.app.goAhead() } }
    Tool { glyph: "󰁝"; hint: deck.app.t("up"); keys: "Alt+↑"; can: deck.app.path !== "/"; onClicked: deck.app.goUp() }
  }
  Rectangle {
    id: crumbs
    x: nav.x + nav.width + 6; y: 50; width: search.x - x - 8; height: 34; radius: 10; color: Look.fill; clip: true
    border.width: deck.editing ? 1 : 0; border.color: Look.line
    MouseArea { anchors.fill: parent; cursorShape: Qt.IBeamCursor; onClicked: deck.editing = true }
    Item {
      id: lane
      x: 6; width: parent.width - 12 - (again.width + 4); height: parent.height; clip: true
      visible: opacity > 0; opacity: deck.editing ? 0 : 1
      Behavior on opacity { NumberAnimation { duration: Pace.tint } }
      Row {
        id: path
        // A long one keeps its end in sight.
        x: Math.min(0, lane.width - width); height: parent.height
        Behavior on x { NumberAnimation { duration: Pace.still(180); easing.type: Easing.OutCubic } }
        Repeater {
          model: ScriptModel { values: deck.app.trail }
          Row {
            id: crumb
            required property string modelData
            required property int index
            height: parent ? parent.height : 0
            opacity: Math.min(1, come.value * 1.4); transform: Translate { x: (1 - come.value) * -10 }
            Spring { id: come; from: 0; target: 1; kind: Pace.move }
            Press {
              id: step
              readonly property bool end: crumb.modelData === deck.app.path
              width: word.implicitWidth + 16; height: 26; anchors.verticalCenter: parent.verticalCenter; radius: 8; activeFocusOnTab: false
              base: held.containsDrag ? Qt.alpha(Look.accent, 0.3) : "transparent"
              acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
              onClicked: function(m) { if (m.button === Qt.RightButton) { var p = mapToItem(null, m.x, m.y); deck.app.finger = step.finger; deck.asked(p.x, p.y, "crumb", crumb.modelData) } else if (m.button === Qt.MiddleButton) deck.app.openTab(crumb.modelData, true); else if (end) deck.editing = true; else deck.app.go(crumb.modelData) }
              Label { id: word; x: 8; height: parent.height; text: deck.app.title(crumb.modelData); color: step.end ? Look.text : Look.dim; font.weight: step.end ? Font.Medium : Font.Normal }
              DropArea {
                id: held
                anchors.fill: parent; keys: ["text/uri-list"]
                onEntered: function(d) { deck.app.aim(crumb.modelData, d) }
                onExited: deck.app.aim("", null)
                onDropped: function(d) { deck.app.aim("", null); deck.app.land(d, crumb.modelData) }
              }
            }
            // The arrow shows what else there is in that folder.
            Press { visible: !deck.app.inTrash; width: 18; height: 26; anchors.verticalCenter: parent.verticalCenter; radius: 7; opens: true; activeFocusOnTab: false; onClicked: { var p = mapToItem(null, 0, height + 5); deck.app.finger = finger; deck.asked(p.x, p.y, "inside", crumb.modelData) } Glyph { anchors.fill: parent; text: "󰅂"; font.pixelSize: 12; color: Look.faint } }
          }
        }
      }
      Rectangle { visible: path.x < 0; width: 24; height: parent.height; gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: Qt.tint(Look.body, Look.fill) } GradientStop { position: 1; color: "transparent" } } }
    }
    Tool { id: again; x: parent.width - width - 3; anchors.verticalCenter: parent.verticalCenter; width: 28; height: 28; radius: 8; glyph: "󰑐"; hint: deck.app.t("refresh"); keys: "F5"; visible: !deck.editing; onClicked: deck.app.refresh(); Connections { target: deck.app; function onRefreshed() { spin.restart() } } NumberAnimation { id: spin; target: again; property: "rotation"; from: 0; to: 360; duration: Pace.still(520); easing.type: Easing.OutCubic } }
    Label { visible: address.visible && ghost.text !== ""; id: ghost; x: address.x + address.contentWidth; height: parent.height; color: Look.faint; property string rest: ""; text: address.cursorPosition === address.text.length ? rest : "" }
    TextInput {
      id: address
      visible: deck.editing
      x: 14; width: parent.width - 28; height: parent.height; verticalAlignment: TextInput.AlignVCenter; clip: true
      color: Look.text; selectionColor: Look.accent; selectedTextColor: Look.accentText; font.family: Look.font; font.pixelSize: 13
      function full() { return text.trim().replace(/^file:\/\//, "").replace(/^~/, deck.app.home) }
      EditMenu { anchors.fill: parent; edit: address }
      // The rest of a folder's name comes in grey, and Tab takes it.
      onTextEdited: {
        ghost.rest = ""
        var p = full(), at = p.lastIndexOf("/"), part = p.slice(at + 1).toLowerCase(), folder = p.slice(0, at) || "/", was = text
        if (at < 0 || !part) return
        deck.app.folders(folder, part.charAt(0) === ".", function(l) { if (address.text !== was) return; var f = l.find(function(n) { return n.toLowerCase().indexOf(part) === 0 }); ghost.rest = f ? f.slice(part.length) + "/" : "" })
      }
      function complete() { if (!ghost.text) return false; insert(text.length, ghost.text); ghost.rest = ""; textEdited(); return true }
      Keys.onTabPressed: complete()
      Keys.onRightPressed: function(e) { e.accepted = cursorPosition === text.length && complete() }
      // Enter ends here: let through, the window would open what is chosen.
      Keys.onReturnPressed: leave()
      Keys.onEnterPressed: leave()
      function leave() { var p = full().replace(/(.)\/+$/, "$1"); deck.editing = false; deck.app.visit(p) }
      Keys.onEscapePressed: deck.editing = false
      onActiveFocusChanged: if (!activeFocus) deck.editing = false
    }
  }
  onEditingChanged: if (editing) { address.text = app.path; ghost.rest = ""; address.forceActiveFocus(); address.selectAll() } else released()
  Field {
    id: search
    x: parent.width - width - 12; y: 50; width: Math.max(120, Math.min(input.activeFocus || text ? 260 : 210, deck.width * 0.27)); height: 34; icon: "󰍉"; hint: deck.app.t("search"); size: 13
    Behavior on width { NumberAnimation { duration: Pace.turn; easing.type: Easing.OutCubic } }
    input.rightPadding: 20
    input.onTextEdited: deck.app.query = text.trim()
    input.Keys.onEscapePressed: { deck.app.query = ""; deck.released() }
    input.Keys.onDownPressed: first()
    input.Keys.onReturnPressed: first()
    input.Keys.onEnterPressed: first()
    function first() { deck.released(); if (deck.app.shown.length) deck.app.choose(0, 0) }
    Connections { target: deck.app; function onQueryChanged() { if (deck.app.query === "" && search.text !== "") search.text = "" } }
    Press { visible: search.text !== ""; anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter; width: 22; height: 22; radius: 8; tip: "clear"; activeFocusOnTab: false; onClicked: { deck.app.query = ""; search.text = ""; deck.released() } Glyph { anchors.fill: parent; text: "󰅖"; font.pixelSize: 12; color: Look.dim } }
  }

  // ---- what can be done
  Row {
    id: deeds
    x: 12; y: 92; height: 32; spacing: 2
    component Worded: Press {
      id: worded
      property string glyph: ""
      property string text: ""
      property bool can: true
      property bool opens: false
      width: wordOf.implicitWidth + (glyph ? 34 : 12) + (opens ? 20 : 12); height: 32; radius: 9; activeFocusOnTab: false; enabled: can; opacity: can ? 1 : 0.34
      Behavior on opacity { NumberAnimation { duration: Pace.tint } }
      Glyph { visible: worded.glyph !== ""; x: 9; width: 18; height: parent.height; text: worded.glyph; font.pixelSize: 16 }
      Label { id: wordOf; x: worded.glyph ? 33 : 12; height: parent.height; text: worded.text }
      Glyph { visible: worded.opens; anchors.right: parent.right; anchors.rightMargin: 5; width: 13; height: parent.height; text: "󰅀"; font.pixelSize: 12; color: Look.dim }
    }
    Worded { visible: !deck.bin; glyph: "󰐕"; text: deck.app.t("new"); opens: true; can: !deck.app.code; onClicked: { var p = deck.under(this); deck.app.finger = finger; deck.asked(p.x, p.y, "new", null) } }
    Worded { visible: deck.bin; glyph: "󰦛"; text: deck.app.t(deck.some ? "restore" : "fm.restore.all"); can: deck.app.entries.length > 0; onClicked: deck.some ? deck.app.restore(deck.app.paths) : deck.app.restoreAll() }
    Worded { visible: deck.bin; glyph: "󰩹"; text: deck.app.t("fm.empty"); can: deck.app.entries.length > 0; onClicked: deck.app.empty() }
    Split {}
    Tool { visible: !deck.bin && deck.width > 640; glyph: "󰆐"; hint: deck.app.t("cut"); keys: "Ctrl+X"; can: deck.some; onClicked: deck.app.carry(true) }
    Tool { glyph: "󰆏"; hint: deck.app.t("copy"); keys: "Ctrl+C"; can: deck.some; onClicked: deck.app.carry(false) }
    Tool { visible: !deck.bin; glyph: "󰆒"; hint: deck.app.t("paste"); keys: "Ctrl+V"; onClicked: deck.app.paste() }
    Tool { visible: !deck.bin && deck.width > 640; glyph: "󰘎"; hint: deck.app.t("rename"); keys: "F2"; can: deck.some; onClicked: deck.app.startRename() }
    Tool { visible: !deck.bin; glyph: "󰩺"; hint: deck.app.t("delete"); keys: "Del"; can: deck.some; onClicked: deck.app.remove() }
    Split { visible: deck.width > 720 }
    Tool { visible: deck.width > 720; glyph: "󰕌"; hint: deck.app.undoWord; keys: "Ctrl+Z"; can: deck.app.canUndo; onClicked: deck.app.takeBack() }
    Tool { visible: deck.width > 720; glyph: "󰑎"; hint: deck.app.redoWord; keys: "Ctrl+Y"; can: deck.app.canRedo; onClicked: deck.app.doAgain() }
    Tool { visible: !deck.bin && deck.width > 780; glyph: "󰞷"; hint: deck.app.t("terminal"); onClicked: deck.app.terminal(deck.app.path) }
    Tool { glyph: "󰇘"; hint: deck.app.t("fm.more"); opens: true; onClicked: { var p = deck.under(this); deck.app.finger = finger; deck.asked(p.x, p.y, "more", null) } }
  }
  Row {
    anchors.right: parent.right; anchors.rightMargin: 12; y: 92; height: 32; spacing: 2
    Worded { glyph: "󰒺"; text: deck.width > 820 ? deck.app.t("fm.sort") : ""; opens: true; onClicked: { var p = deck.under(this); deck.app.finger = finger; deck.asked(p.x, p.y, "sort", null) } }
    Split {}
    Tool { glyph: "󰋁"; hint: deck.app.t("fm.grid"); keys: "Ctrl+1"; on: deck.app.grid; onClicked: deck.app.setGrid(true) }
    Tool { glyph: "󰉹"; hint: deck.app.t("fm.list"); keys: "Ctrl+2"; on: !deck.app.grid; onClicked: deck.app.setGrid(false) }
    Split {}
    Tool { glyph: "󰋽"; hint: deck.app.t("details"); keys: "Ctrl+I"; on: deck.app.details; onClicked: deck.app.details = !deck.app.details }
  }
}
