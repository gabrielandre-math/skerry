import QtQuick
import "."

// One glass behind a whole side section of the bar, so Omarchy's own widgets
// there become an island too. Found by walking up from this widget; if a later
// Omarchy lays its bar out differently, only the glass goes missing.
Item {
  id: root
  required property var host
  readonly property string side: String(host.setting("side", "left"))
  readonly property real edge: Number(host.setting("edge", 10))
  property Item list: null
  property Item slot: null
  readonly property bool flat: !host.vertical
  implicitWidth: side === "left" ? edge + 6 : 6
  implicitHeight: implicitWidth

  function find() {
    var item = host, last = null
    for (var i = 0; item && i < 14; i++) {
      if ("listRows" in item && "region" in item) { slot = last; list = item; return }
      last = item
      item = item.parent
    }
  }
  Component.onCompleted: Qt.callLater(find)
  Connections { target: root.host; function onParentChanged() { Qt.callLater(root.find) } }

  // On the right it starts where this widget is, so islands can sit before it.
  readonly property real start: side === "right" && slot ? (flat ? slot.x : slot.y) : 0
  readonly property real reach: list ? (flat ? list.width : list.height) - start : 0
  readonly property real thick: Math.min(44, Look.islandHeight)
  readonly property real begin: side === "left" ? edge : start

  Glass {
    parent: root.list ? root.list.parent : root
    visible: root.list !== null && root.reach > root.edge + 20
    z: -1
    x: !root.list ? 0 : root.list.x + (root.flat ? root.begin : (root.list.width - width) / 2)
    y: !root.list ? 0 : root.list.y + (root.flat ? (root.list.height - height) / 2 : root.begin)
    width: root.flat ? root.reach - root.edge : root.thick
    height: root.flat ? root.thick : root.reach - root.edge
  }
}
