import QtQuick
import "."

// What can be done with a program of the start panel, next to the pointer. Fills the panel while open.
Item {
  id: menu
  property var app: null
  property point at: Qt.point(0, 0)
  property bool open: false
  signal launched()
  // The keyboard is its while it is open, and goes back to where it was.
  property Item before: null
  function show(entry, point, area) { before = Window.activeFocusItem; list.reset(); at = point; app = entry; list.rows = actions; open = true; born.jump(0); born.running = true; menu.forceActiveFocus(); list.follow(area) }
  function close() { if (!open) return; open = false; if (before) before.forceActiveFocus(); before = null }
  Keys.onPressed: function(e) { list.key(e) }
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
  // It leaves in a breath, with the lines it came with.
  visible: card.opacity > 0
  z: 20
  MouseArea { anchors.fill: parent; visible: menu.open; acceptedButtons: Qt.AllButtons; hoverEnabled: true; onPressed: menu.close(); onWheel: menu.close() }
  Spring { id: born; target: 1; kind: Pace.quick }
  Rectangle {
    id: card
    width: 236; height: list.height + 12; radius: 16
    x: Math.max(8, Math.min(menu.at.x, menu.width - width - 8)); y: Math.max(8, Math.min(menu.at.y, menu.height - height - 8))
    // Opaque: it lies on the panel's own glass, where a second one would not read.
    color: Look.solid; border.width: 1; border.color: Look.line
    enabled: menu.open; opacity: menu.open ? Math.min(1, born.value * 1.4) : 0; scale: 0.9 + 0.1 * born.value
    Behavior on opacity { id: veil; enabled: veil.targetValue === 0; NumberAnimation { duration: Pace.fade } }
    transformOrigin: menu.at.y > menu.height / 2 ? Item.BottomLeft : Item.TopLeft
    Choices {
      id: list
      x: 6; y: 6; width: parent.width - 12
      onPicked: menu.close()
      onAway: menu.close()
    }
  }
}
