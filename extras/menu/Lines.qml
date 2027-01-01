import QtQuick
import qs.Commons as Commons
import "../io.github.gabrielandre-math.skerry/plugin"

// What the pointer does to a line of Omarchy's menu: it answers while it is held, and the chosen one blinks once before the
// menu goes. The keyboard acts at once, as it always did.
Item {
  id: root
  required property var menu

  property Item scene: null
  property ListView list: null
  Component.onCompleted: {
    for (var i = 0; i < menu.data.length; i++) { var w = menu.data[i]; if (w && "shown" in w && "contentItem" in w) scene = w.contentItem }
    if (scene) list = lines(scene)
  }
  function lines(item) {
    if (item instanceof ListView) return item
    for (var i = 0; i < item.children.length; i++) { var l = lines(item.children[i]); if (l) return l }
    return null
  }
  // The line at a point of the list, if it can be chosen. The button at the end of an app's line answers for itself.
  function lineAt(x, y) {
    if (!list || menu.deleteConfirmOpen || x < 0 || y < 0 || x >= list.width || y >= list.height) return null
    var row = list.itemAt(x + list.contentX, y + list.contentY)
    if (!row || row.disabled || !menu.rowSelectable(row.index)) return null
    var top = row.childAt(x + list.contentX - row.x, y + list.contentY - row.y)
    return top && "iconText" in top ? null : row
  }

  property bool held: false
  property bool dark: false
  property var chosen: null
  Binding {
    target: root.menu; property: "selectedBackground"; when: root.held || root.dark
    value: root.dark ? "transparent" : Qt.tint(Commons.Color.menu.selectedBackground, Qt.alpha(root.menu.foreground, 0.12))
  }
  Connections { target: root.menu; function onOpenedChanged() { wink.stop(); root.held = false; root.dark = false; root.chosen = null } }

  function light(row) { menu.cursorActive = true; menu.selectedIndex = row.index }
  // One that opens another menu goes on at once.
  function take(row, at, alt) {
    menu.altHeld = alt; light(row)
    if (!Pace.blink || row.kind === "menu" || row.kind === "link" || menu.dmenuActive && menu.dmenuMultiple) { menu.activateIndex(row.index, at); return }
    chosen = { id: row.itemId, at: at, alt: alt }; dark = true; wink.restart()
  }
  Timer {
    id: wink
    interval: Pace.blink / 2
    onTriggered: {
      if (root.dark) { root.dark = false; restart(); return }
      // The list may have changed meanwhile: it is the line that counts, not its place.
      var c = root.chosen; root.chosen = null
      for (var i = 0; c && i < root.list.count; i++) {
        var row = root.list.itemAtIndex(i)
        if (row && row.itemId === c.id) { root.menu.altHeld = c.alt; root.light(row); root.menu.activateIndex(i, c.at); return }
      }
    }
  }

  MouseArea {
    parent: root.list; anchors.fill: parent; z: 5; visible: !!root.list
    // While a line blinks, the others do not take the light from it.
    hoverEnabled: !!root.chosen
    property var row: null
    onPressed: function(mouse) {
      if (root.chosen) return
      row = root.lineAt(mouse.x, mouse.y)
      if (!row) { mouse.accepted = false; return }
      root.light(row); root.held = true
    }
    onPositionChanged: function(mouse) { if (pressed && row) root.held = root.lineAt(mouse.x, mouse.y) === row }
    onReleased: function(mouse) {
      var on = root.held; root.held = false
      if (on && !root.chosen) root.take(row, mapToItem(null, mouse.x, mouse.y), (mouse.modifiers & Qt.AltModifier) !== 0)
    }
    onCanceled: root.held = false
  }

  // Asked for with the button held down, it goes on to the line where the button is let go.
  HoverHandler { id: hand; parent: root.scene }
  Connections {
    target: Store
    function onDeskLet(far) {
      if (!root.menu.opened || root.menu.dmenuActive || root.chosen || !root.list || far < 12) return
      var p = hand.point.position, q = root.list.mapFromItem(root.scene, p.x, p.y), row = hand.hovered ? root.lineAt(q.x, q.y) : null
      if (row) { root.take(row, p, false); return }
      var card = root.list; while (card.parent && card.parent !== root.scene) card = card.parent
      if (far > 60 && !(hand.hovered && card.contains(card.mapFromItem(root.scene, p.x, p.y)))) root.menu.cancel()
    }
  }
}
