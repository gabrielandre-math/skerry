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
  // Something else of the dock is open: a preview would come up over it.
  property bool blocked: false
  onBlockedChanged: if (blocked) dismiss()
  visible: false

  function offer(item) {
    if (blocked) return
    leave.stop()
    if (!item.count) { next = null; if (open) leave.restart(); return }
    next = item
    if (open) icon = item
    else enter.restart()
  }
  // The next icon may be entered before the last one is left: only the one being waited for lets go.
  function release(item) { if (next && next !== item) return; enter.stop(); next = null; leave.restart() }
  function dismiss() { enter.stop(); open = false }
  Timer { id: enter; interval: 380; onTriggered: if (root.next) { root.icon = root.next; root.open = true } }
  Timer { id: leave; interval: 260; onTriggered: if (!root.next && !haul.active && !(sheet.item && sheet.item.hovered)) root.open = false; else if (!root.next) restart() }

  Haul { id: haul; onActiveChanged: if (active) glance.close() }
  Glance { id: glance }
  onOpenChanged: if (!open && !glance.chosen) glance.close()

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
            onClicked: function(mouse) { if (mouse.button === Qt.MiddleButton) modelData.close(); else { var seen = glance.win === modelData; glance.keep(); root.dismiss(); Store.show(modelData, seen) } }
            // Resting on a picture brings the whole window to sight; the click only settles it.
            readonly property bool pointed: hovered || shut.hovered
            onPointedChanged: if (!pointed) glance.away(modelData); else if (!haul.active && root.open) glance.look(modelData)
            DragHandler {
              id: pulls
              target: null; acceptedButtons: Qt.LeftButton
              onCentroidChanged: if (active && !spent) { var p = card.mapToItem(null, centroid.position.x, centroid.position.y); haul.at = Qt.point(view.screen.x + p.x, view.screen.y + p.y) }
              // Given back with the button still down.
              property bool spent: false
              onActiveChanged: {
                if (active) { var c = card.mapToItem(null, card.width / 2, card.height / 2); spent = false; haul.take(card.modelData, view.screen.x + c.x, view.screen.y + c.y); return }
                if (spent) return
                var p = Qt.point(haul.at.x - view.screen.x, haul.at.y - view.screen.y), r = view.to
                var out = p.x < r.x || p.x > r.x + r.width || p.y < r.y || p.y > r.y + r.height
                haul.drop(out)
                if (out) root.dismiss()
              }
              property Connections fled: Connections { target: haul; function onHomingChanged() { if (haul.homing) pulls.spent = true } }
            }
            Label { x: 10; y: 8; width: parent.width - 44; text: card.modelData.title || ""; font.pixelSize: 12 }
            Press {
              id: shut; tip: "close"; anchors.right: parent.right; anchors.rightMargin: 5; y: 4; width: 24; height: 24; radius: 8; activeFocusOnTab: false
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
