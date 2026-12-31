import QtQuick
import Quickshell
import Quickshell.Wayland
import "."

// Live pictures of an app's windows, over its icon while the pointer is there.
Item {
  id: root
  property var bar: null
  property Item anchorItem: null
  property Item icon: null
  property Item next: null
  property bool open: false
  visible: false

  function offer(item) {
    leave.stop()
    if (!item.count) { next = null; if (open) leave.restart(); return }
    next = item
    if (open) icon = item
    else enter.restart()
  }
  function release() { enter.stop(); next = null; leave.restart() }
  function dismiss() { enter.stop(); open = false }
  Timer { id: enter; interval: 380; onTriggered: if (root.next) { root.icon = root.next; root.open = true } }
  Timer { id: leave; interval: 260; onTriggered: if (!root.next && !haul.active && !(sheet.item && sheet.item.hovered)) root.open = false; else if (!root.next) restart() }

  Haul { id: haul }

  Loader {
    id: sheet
    active: root.icon !== null
    sourceComponent: Sheet {
      id: view
      readonly property var windows: root.icon && root.icon.item ? root.icon.item.windows.slice(0, 5) : []
      onWindowsChanged: if (!windows.length) root.open = false
      anchorItem: root.icon
      bar: root.bar
      modal: false
      open: root.open
      panelWidth: Math.max(120, cards.width + 20)
      panelHeight: 176
      onAnchorItemChanged: place()
      Row {
        id: cards
        x: 10; y: 10; spacing: 8
        Repeater {
          model: view.windows
          Press {
            id: card
            required property var modelData
            required property int index
            opacity: haul.win === modelData ? 0.35 : view.due(index); scale: 0.86 + 0.14 * view.due(index)
            width: Math.max(130, Math.round(116 * Store.shape(modelData)) + 16); height: 156; radius: 16
            base: modelData.activated ? Look.fill : "transparent"
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
            onClicked: function(mouse) { if (mouse.button === Qt.MiddleButton) modelData.close(); else { root.dismiss(); Store.show(modelData) } }
            DragHandler {
              target: null; acceptedButtons: Qt.LeftButton
              onCentroidChanged: if (active) { var p = card.mapToItem(null, centroid.position.x, centroid.position.y); haul.at = Qt.point(view.screen.x + p.x, view.screen.y + p.y) }
              onActiveChanged: {
                if (active) { haul.win = card.modelData; return }
                var p = Qt.point(haul.at.x - view.screen.x, haul.at.y - view.screen.y), r = view.to
                var out = p.x < r.x || p.x > r.x + r.width || p.y < r.y || p.y > r.y + r.height
                haul.drop(out)
                if (out) root.dismiss()
              }
            }
            Label { x: 10; y: 8; width: parent.width - 44; text: card.modelData.title || ""; font.pixelSize: 12 }
            Press {
              anchors.right: parent.right; anchors.rightMargin: 5; y: 4; width: 24; height: 24; radius: 8; activeFocusOnTab: false
              onClicked: card.modelData.close()
              Glyph { anchors.fill: parent; text: "󰅖"; font.pixelSize: 13; color: Look.dim }
            }
            Item {
              x: 8; y: 32; width: parent.width - 16; height: 116
              ScreencopyView { id: shot; anchors.centerIn: parent; captureSource: root.open ? card.modelData : null; live: true; constraintSize: Qt.size(parent.width, parent.height) }
              Glyph { anchors.centerIn: parent; visible: !shot.hasContent; text: "󰖯"; font.pixelSize: 30; color: Look.faint }
            }
          }
        }
      }
    }
  }
}
