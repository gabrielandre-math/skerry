import QtQuick
import Quickshell
import Quickshell.Hyprland
import "."

// The workspaces of this monitor. The one in front is a bar that stretches over
// to the next; with the pointer near, the dots turn into their numbers.
Item {
  id: root
  required property var host
  property color ink: Look.text
  readonly property bool bare: host.bare === true
  function shade(a) { return bare ? Qt.alpha(ink, a) : Qt.alpha(Look.text, a) }
  readonly property var monitor: host.screen ? Hyprland.monitorFor(host.screen) : null
  readonly property var shown: monitor ? monitor.activeWorkspace : null
  readonly property bool front: !!monitor && monitor.focused
  readonly property real step: 19
  readonly property real extra: 13
  readonly property var spots: Store.spotsOf(monitor)
  readonly property int at: shown ? spots.findIndex(function(s) { return s.id === shown.id }) : -1
  function workspace(id) { var all = Hyprland.workspaces.values; for (var i = 0; i < all.length; i++) if (all[i].id === id) return all[i]; return null }
  function go(i) {
    if (i < 0 || i >= spots.length) return
    if (i !== at) Hyprland.dispatch("hl.dsp.focus({ workspace = \"" + spots[i].key + "\" })")
    else if (!front) Hyprland.dispatch("hl.dsp.focus({ monitor = \"" + monitor.name + "\" })")
  }

  // On a dock that stands, the same row turned a quarter, with its numbers and drawing upright.
  readonly property bool upright: !host.edge && host.vertical === true
  readonly property real length: broad.value + 6 + (shown && shown.id > 0 ? arrange.implicitWidth : 0)
  implicitWidth: length
  implicitHeight: length
  Spring { id: broad; target: root.spots.length * root.step + root.extra; kind: Pace.move; rest: 0.05 }

  readonly property bool hot: over.hovered
  HoverHandler { id: over }
  WheelHandler {
    property real sum: 0
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    onWheel: function(e) { sum += e.angleDelta.y; if (Math.abs(sum) < 100) return; var to = root.at + (sum > 0 ? -1 : 1); sum = 0; if (to !== root.at) root.go(to) }
  }
  Spring { id: near; target: root.hot ? 1 : 0; kind: Pace.move }

  // The edge in front leaves first and the one behind catches up.
  onAtChanged: {
    if (at < 0) return
    var to = at * step, on = to > from.value
    from.frequency = on ? 15 : 30; until.frequency = on ? 30 : 15
    from.target = to; until.target = to + step + extra
  }
  Spring { id: from; target: 0; kind: Pace.move; rest: 0.05 }
  Spring { id: until; target: root.step + root.extra; kind: Pace.move; rest: 0.05 }

  Item {
    anchors.centerIn: parent; rotation: root.upright ? 90 : 0
    width: root.upright ? parent.height : parent.width; height: root.upright ? parent.width : parent.height
    Item {
      x: 3; width: broad.value; height: parent.height
      Rectangle {
        readonly property real slim: 8 + 13 * near.value
        visible: root.at >= 0
        x: from.value + 3; width: Math.max(slim, until.value - from.value - 6)
        height: slim - Math.min(3, Math.max(0, until.value - from.value - root.step - root.extra) * 0.06); radius: height / 2
        anchors.verticalCenter: parent.verticalCenter
        color: root.bare ? root.shade(root.front ? 1 : 0.6) : root.front ? Look.accent : Look.faint
        Behavior on color { ColorAnimation { duration: Pace.fade } }
      }
      Repeater {
        model: root.spots.length
        Item {
          id: spot
          required property int index
          readonly property var info: root.spots[index] || ({ id: 0, name: "" })
          readonly property var ws: root.workspace(info.id)
          readonly property bool here: root.at === index
          readonly property int count: ws ? ws.toplevels.values.length : 0
          readonly property bool urgent: !!ws && ws.urgent
          x: slip.value; width: root.step + (here ? root.extra : 0); height: parent.height
          Spring { id: slip; target: spot.index * root.step + (root.at >= 0 && spot.index > root.at ? root.extra : 0); kind: Pace.move; rest: 0.05 }
          Rectangle {
            anchors.centerIn: parent
            readonly property real wide: spot.count ? 7.5 : 5
            width: wide; height: wide; radius: wide / 2
            opacity: (spot.here ? 0 : 1) * (1 - near.value)
            scale: bump.value; Spring { id: bump; target: area.containsPress ? 0.85 : area.containsMouse ? 1.3 : 1; kind: Pace.quick }
            color: spot.urgent ? Look.warn : root.shade(spot.count ? 0.7 : 0.4)
            Behavior on width { NumberAnimation { duration: Pace.still(180); easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: Pace.tint } }
          }
          Label {
            anchors.centerIn: parent; rotation: root.upright ? -90 : 0
            opacity: near.value; scale: (0.7 + 0.3 * near.value) * sink.value
            Spring { id: sink; target: area.containsPress ? 0.82 : 1; kind: Pace.press }
            text: spot.info.id > 0 ? spot.info.name : spot.info.name.charAt(0)
            font.pixelSize: 12; font.weight: Font.DemiBold; font.features: ({ tnum: 1 })
            color: spot.here && (root.front || root.bare) ? (root.bare ? (root.ink.hslLightness < 0.5 ? "#ffffff" : "#141416") : Look.accentText) : spot.urgent ? Look.warn : root.shade(spot.count || area.containsMouse || spot.here ? 1 : 0.45)
          }
          MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.go(spot.index) }
        }
      }
    }

    Tidy {
      id: arrange
      host: root.host; ink: root.ink; upright: root.upright; workspace: root.shown ? root.shown.id : 0; visible: workspace > 0
      x: broad.value + 4; width: implicitWidth; height: parent.height
      onMenuAsked: menu.show(arrange, arrange.finger)
    }
  }
  AppMenu { id: menu; bar: root.host.bar; edge: root.host.edge || ""; anchorItem: arrange }
}
