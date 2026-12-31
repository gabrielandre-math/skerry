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
  function show(item) { icon = item; open = true }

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
      focusItem: keys
      panelWidth: 220
      panelHeight: actions.length * 38 + 16
      onAnchorItemChanged: place()
      onDismissed: root.open = false
      Item { id: keys; focus: true; Keys.onEscapePressed: root.open = false }
      Column {
        x: 8; y: 8; width: parent.width - 16
        Repeater {
          model: view.actions
          Press {
            id: line
            required property var modelData
            required property int index
            width: parent.width; height: 38; radius: 12
            opacity: view.due(index); transform: Translate { x: (1 - view.due(line.index)) * -14 }
            onClicked: { root.open = false; modelData[2]() }
            Glyph { x: 11; width: 18; height: parent.height; text: line.modelData[0]; font.pixelSize: 15; color: Look.dim }
            Label { x: 38; width: parent.width - 48; height: parent.height; text: line.modelData[1] }
          }
        }
      }
    }
  }
}
