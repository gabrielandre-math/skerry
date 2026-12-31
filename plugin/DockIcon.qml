import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.Commons
import "."

Item {
  id: root
  required property var host
  // The light only runs by itself on the monitor in use.
  readonly property bool fronted: !!Hyprland.focusedMonitor && !!QsWindow.window && !!QsWindow.window.screen && QsWindow.window.screen.name === Hyprland.focusedMonitor.name
  property var item: null
  property string glyph: ""
  property bool brand: false
  property string tip: item && item.entry ? item.entry.name : item ? item.id : ""
  readonly property int count: item ? item.windows.length : 0
  readonly property bool active: item ? item.windows.some(function(w) { return w.activated }) : false
  readonly property bool urgent: item ? item.windows.some(function(w) { return Store.urgentOf(w) }) : false
  readonly property string source: item && item.entry ? Store.iconOf(item.entry) : item ? Store.icon(item.id) : ""
  property bool gone: false
  // How close the pointer is, 0 to 1; the island sets it for all icons at once.
  property real close: 0
  readonly property alias hovered: area.containsMouse
  readonly property string side: host.bar ? host.bar.position : "bottom"
  readonly property bool upright: side === "left" || side === "right"
  readonly property real most: !Look.prefs.swell ? 0 : Look.tiles ? 0.42 : 0.27
  readonly property real base: (Look.tiles ? 44 : brand ? 42 : 34) * k * Math.max(0, born.value)
  // A program that was asked for hops until its window is there.
  property bool starting: false
  onCountChanged: starting = false
  Connections { target: Store; function onLaunched(id) { if (root.item && root.item.id === id) { if (root.count) hopping.restart(); else { root.starting = true; patience.restart() } } } }
  Timer { id: patience; interval: 7000; onTriggered: root.starting = false }
  signal faded()
  signal picked(int button)
  signal hoverStarted()
  signal hoverEnded()
  function hop() { hopping.restart() }
  function redraw() { if (logo.item) logo.item.draw() }

  readonly property real k: Look.dock
  readonly property real length: base + art.width * (grow.value - 1) * Math.max(0, Math.min(1, born.value))
  width: upright ? Look.dockHeight : length
  height: upright ? length : Look.dockHeight
  visible: born.value > 0.01
  Spring { id: born; property bool set: false; target: set && !root.gone ? 1 : 0; frequency: root.gone ? 26 : 17; damping: root.gone ? 0.95 : 0.62; Component.onCompleted: set = true; onRunningChanged: if (!running && root.gone && value < 0.02) root.faded() }

  Rectangle {
    anchors.centerIn: parent
    width: root.upright ? 30 * root.k : root.width - 4; height: root.upright ? root.height - 4 : 30 * root.k; radius: 10 * root.k
    color: Look.text
    visible: !Look.tiles
    opacity: area.containsMouse ? 0.1 : root.active ? 0.07 : 0
    Behavior on opacity { NumberAnimation { duration: 130 } }
  }
  Item {
    id: art
    readonly property real nudge: root.upright || Look.tiles || !root.count ? 0 : 1.5
    x: (parent.width - width) / 2 + (root.side === "left" ? lift.value : root.side === "right" ? -lift.value : 0)
    y: (parent.height - height) / 2 - nudge + (root.side === "top" ? lift.value : root.upright ? 0 : -lift.value)
    width: (Look.tiles ? 35 : 23) * root.k; height: width
    scale: grow.value * Math.max(0, born.value); opacity: Math.min(1, born.value * 1.3)
    transformOrigin: ({ left: Item.Left, right: Item.Right, top: Item.Top })[root.side] || Item.Bottom
    // A click presses it flat; let go, it springs up past its height.
    transform: Scale { origin.x: art.width / 2; origin.y: art.height; xScale: 1 + 0.16 * flat.value; yScale: 1 - 0.27 * flat.value }
    Suit { id: picture; anchors.fill: parent; visible: !root.brand; entry: root.item && root.item.entry ? root.item.entry : null; source: root.source }
    Loader { id: logo; anchors.centerIn: parent; active: root.brand; sourceComponent: Mark { width: (Look.tiles ? 31 : 22) * root.k; hot: area.containsMouse; lively: Look.prefs.light && Look.level !== "low" && root.fronted } }
    Glyph { anchors.fill: parent; visible: root.glyph !== ""; text: root.glyph; font.pixelSize: Math.round(20 * root.k); color: Look.accent }
    Rectangle {
      anchors.fill: parent; radius: 8; color: Look.fillHover
      visible: root.glyph === "" && !root.brand && picture.status !== Image.Ready && picture.status !== Image.Loading
      Label { anchors.centerIn: parent; text: root.tip.charAt(0).toUpperCase(); font.weight: Font.DemiBold; color: Look.dim }
    }
  }
  Spring { id: grow; target: 1 + root.most * root.close; frequency: 46; damping: 0.92 }
  Spring { id: flat; target: area.pressed ? 1 : 0; frequency: 36; damping: 0.3 }
  Spring { id: lift; target: 0; frequency: 26; damping: 0.4; rest: 0.02 }
  SequentialAnimation {
    id: hopping
    loops: root.starting ? Animation.Infinite : 1
    running: root.starting
    PropertyAction { target: lift; property: "target"; value: 13 * root.k }
    PauseAnimation { duration: 140 }
    PropertyAction { target: lift; property: "target"; value: 0 }
    PauseAnimation { duration: root.starting ? 330 : 0 }
  }

  Rectangle {
    readonly property real thin: (Look.tiles ? 3.6 : 3) * root.k
    readonly property real long: Look.tiles ? thin : mark.value
    readonly property real rim: (Look.tiles ? 2.9 : 3) * root.k
    x: root.side === "left" ? rim : root.side === "right" ? parent.width - rim - width : (parent.width - width) / 2
    y: root.upright ? (parent.height - height) / 2 : parent.height - rim - height
    width: root.upright ? thin : long; height: root.upright ? long : thin; radius: thin / 2
    opacity: root.count ? 1 : 0
    color: root.urgent ? Look.warn : Look.tiles ? Qt.alpha(Look.text, root.active ? 0.95 : 0.6) : root.active ? Look.accent : Look.faint
    Behavior on color { ColorAnimation { duration: 160 } }
  }
  Spring { id: mark; target: root.active || root.urgent ? 14 : root.count > 1 ? 7 : 3; frequency: 24; damping: 0.75; rest: 0.05 }

  MouseArea {
    id: area
    anchors.fill: parent
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    cursorShape: Qt.PointingHandCursor
    onReleased: if (containsMouse && root.count) hopping.restart()
    onClicked: function(mouse) { root.picked(mouse.button) }
    onContainsMouseChanged: {
      if (containsMouse) { root.hoverStarted(); if (!root.count && root.host.bar) root.host.bar.showTooltip(root, root.tip) }
      else { root.hoverEnded(); if (root.host.bar) root.host.bar.hideTooltip(root) }
    }
  }
}
