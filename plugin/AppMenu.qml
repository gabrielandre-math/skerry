import QtQuick
import "."

Item {
  id: root
  property var bar: null
  property string edge: ""
  property Item anchorItem: null
  property Item icon: null
  property bool open: false
  visible: false
  // What was pressed to ask for it, when it was a press.
  property Item finger: null
  // Still down: known before the window comes up.
  property bool held: false
  function show(item, area) { icon = item; finger = area || null; held = area ? area.pressed : false; open = true; asked() }
  // Each time, also when it is up already and only goes to another icon.
  signal asked()

  Loader {
    active: root.icon !== null
    sourceComponent: Sheet {
      id: view
      readonly property var app: root.icon && root.icon.item || null
      readonly property var actions: {
        if (root.icon && root.icon.choices) return root.icon.choices
        if (!app) return []
        var list = []
        if (app.entry) {
          list.push(["󰐕", Store.t("app.new"), function() { Store.launch(app.entry) }])
          var more = (app.entry.actions || []).slice(0, 3)
          for (var i = 0; i < more.length; i++) (function(a) { list.push(["󰁔", a.name, function() { a.execute() }]) })(more[i])
          list.push(app.pinned ? ["󰐄", Store.t("app.unpin"), function() { Store.togglePin(app.id) }] : ["󰐃", Store.t("app.pin"), function() { Store.togglePin(app.id) }])
        }
        if (app.windows.length) list.push(["󰅖", Store.t(app.windows.length > 1 ? "app.closeAll" : "app.close"), function() { app.windows.slice().forEach(function(w) { w.close() }) }])
        return list
      }
      anchorItem: root.icon
      bar: root.bar
      edge: root.edge
      open: root.open
      brisk: true
      focusItem: keys
      panelWidth: 220
      panelHeight: actions.length * 38 + 16
      onAnchorItemChanged: place()
      onDismissed: root.open = false
      Connections { target: root; function onAsked() { menu.reset(); menu.follow(root.finger) } }
      held: root.held
      Item { id: keys; focus: true; Keys.onPressed: function(e) { menu.key(e) } }
      Choices {
        id: menu
        x: 8; y: 8; width: parent.width - 16; tall: 38; round: 12
        rows: view.actions; due: view.due
        place: function(item, x, y) { var p = view.spot(item, x, y); return menu.mapFromItem(null, p.x, p.y) }
        onHeldChanged: if (!held) root.held = false
        onPicked: root.open = false
        onAway: root.open = false
      }
    }
  }
}
