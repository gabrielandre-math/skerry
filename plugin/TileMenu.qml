import QtQuick
import "."

// What can be done with a program of the start panel, next to the pointer. Fills the panel while open.
Item {
  id: menu
  property var app: null
  property point at: Qt.point(0, 0)
  readonly property bool open: app !== null
  signal launched()
  function show(entry, point) { at = point; app = entry; born.jump(0); born.running = true }
  function close() { app = null }
  readonly property var actions: {
    if (!app) return []
    var a = app, list = [["󰏌", Store.t("app.open"), function() { menu.launched(); Store.launch(a) }]]
    ;(a.actions || []).slice(0, 3).forEach(function(x) { list.push(["󰁔", x.name, function() { x.execute(); menu.launched() }]) })
    list.push(Store.pins.indexOf(a.id) >= 0 ? ["󰐄", Store.t("app.unpin"), function() { Store.togglePin(a.id) }] : ["󰐃", Store.t("app.pin"), function() { Store.togglePin(a.id) }])
    if (Store.recent.indexOf(a.id) >= 0) list.push(["󰋚", Store.t("app.forget"), function() { Store.forget(a.id) }])
    list.push(Store.buried.indexOf(a.id) >= 0 ? ["󰈈", Store.t("app.unhide"), function() { Store.toggleBuried(a.id) }] : ["󰈉", Store.t("app.hide"), function() { Store.toggleBuried(a.id) }])
    list.push(["󰩺", Store.t("app.uninstall"), function() { Store.uninstall(a); menu.launched() }, true])
    return list
  }
  anchors.fill: parent
  visible: open
  z: 20
  MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; hoverEnabled: true; onPressed: menu.close(); onWheel: menu.close() }
  Spring { id: born; target: 1; frequency: 26; damping: 0.76 }
  Rectangle {
    id: card
    width: 236; height: list.height + 12; radius: 16
    x: Math.max(8, Math.min(menu.at.x, menu.width - width - 8)); y: Math.max(8, Math.min(menu.at.y, menu.height - height - 8))
    // Opaque: it lies on the panel's own glass, where a second one would not read.
    color: Look.solid; border.width: 1; border.color: Look.line
    opacity: Math.min(1, born.value * 1.4); scale: 0.7 + 0.3 * born.value
    transformOrigin: menu.at.y > menu.height / 2 ? Item.BottomLeft : Item.TopLeft
    Column {
      id: list
      x: 6; y: 6; width: parent.width - 12
      Repeater {
        model: menu.actions
        Press {
          id: line
          required property var modelData
          width: parent.width; height: 36; radius: 10
          onClicked: { var act = modelData[2]; menu.close(); act() }
          Glyph { x: 11; width: 18; height: parent.height; text: line.modelData[0]; font.pixelSize: 15; color: line.modelData[3] ? Look.crit : Look.dim }
          Label { x: 38; width: parent.width - 48; height: parent.height; text: line.modelData[1]; color: line.modelData[3] ? Look.crit : Look.text }
        }
      }
    }
  }
}
