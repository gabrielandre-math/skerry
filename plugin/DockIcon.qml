import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.Commons
import "."
import "Dropped.js" as Dropped

Item {
  id: root
  required property var host
  // The light only runs by itself on the monitor in use.
  // Something fills this monitor, over the dock: a game, a film.
  readonly property var monitor: QsWindow.window && QsWindow.window.screen ? Hyprland.monitorFor(QsWindow.window.screen) : null
  readonly property bool covered: !!monitor && !!monitor.activeWorkspace && monitor.activeWorkspace.hasFullscreen
  property var item: null
  property string glyph: ""
  property bool brand: false
  // The trash: it takes any file, and its picture says whether there is something in it.
  property bool bin: false
  property string tip: item && item.entry ? Store.called(item.entry) : item ? item.id : ""
  // The bar of Omarchy only tells the name of what says it is under the pointer.
  // Not over a panel, nor after a click: its window would also take the keyboard from a menu just opened.
  property bool quiet: false
  property bool clicked: false
  readonly property bool tooltipHovered: aimed || stood || area.containsMouse && !quiet && !clicked
  onTooltipHoveredChanged: if (root.host.bar) { if (!tooltipHovered) root.host.bar.hideTooltip(root); else if (!count || aimed || stood) root.host.bar.showTooltip(root, aimed ? (bin ? Store.t("bin.drop") : Store.t("app.drop").replace("%1", tip)) : tip) }
  onTipChanged: if (bin && tooltipHovered && !aimed && root.host.bar) root.host.bar.showTooltip(root, tip)
  // The keyboard is on it.
  property bool stood: false
  // Files held over it, when its program opens them. Who keeps the dock knows which programs do, and may need a moment.
  property bool program: false
  property bool weighing: false
  property var fits: []
  readonly property bool aimed: offer.containsDrag && (bin || !weighing && program && fits.indexOf(root.item.entry.id) >= 0)
  signal offered(var files)
  signal dropped(var files)
  readonly property int count: item ? item.windows.length : 0
  readonly property bool active: item ? item.windows.some(function(w) { return w.activated }) : false
  readonly property bool urgent: item ? item.windows.some(function(w) { return Store.urgentOf(w) }) : false
  readonly property string source: item && item.entry ? Store.iconOf(item.entry) : item ? Store.icon(item.id) : ""
  property bool gone: false
  // How close the pointer is, 0 to 1; the island sets it for all icons at once.
  property real close: 0
  readonly property alias hovered: area.containsMouse
  readonly property alias finger: area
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
  // Pulled along the dock to another place: how far the hand is from where it took it.
  property bool movable: false
  readonly property alias lifted: area.lifted
  // And how far out of the dock.
  signal pulled(real by, real out)
  // Something else shows it while it is out.
  property bool out: false
  // Taken out of the hand with the button still down.
  function letGo() { if (area.lifted) { area.lifted = false; area.spent = true; root.putDown() } }
  signal putDown()
  // Where it stands, away from its place in the row.
  property real away: 0
  property bool loose: false
  Spring { id: slip; target: root.loose ? 0 : root.away; kind: Pace.move; rest: 0.05 }
  readonly property real slid: loose ? away : slip.value
  function place(v) { slip.jump(v) }
  function here() { born.jump(1); grow.jump(grow.target) }
  transform: Translate { x: root.upright ? 0 : root.slid; y: root.upright ? root.slid : 0 }
  z: lifted || Math.abs(slid) > 0.5 && loose ? 2 : 0
  function hop() { hopping.restart() }
  // Something fell into it.
  function gulp() { fed.restart() }
  Timer { id: fed; interval: 110 }
  function redraw() { if (logo.item) logo.item.draw() }

  readonly property real k: Look.dock
  readonly property real length: base + art.width * (grow.value - 1) * Math.max(0, Math.min(1, born.value))
  width: upright ? Look.dockHeight : length
  height: upright ? length : Look.dockHeight
  visible: born.value > 0.01
  Spring { id: born; property bool set: false; target: set && !root.gone ? 1 : 0; kind: root.gone ? Pace.close : Pace.open; Component.onCompleted: set = true; onRunningChanged: if (!running && root.gone && value < 0.02) root.faded() }

  Rectangle {
    anchors.centerIn: parent
    width: root.upright ? 30 * root.k : root.width - 4; height: root.upright ? root.height - 4 : 30 * root.k; radius: 10 * root.k
    color: Look.text
    visible: !Look.tiles
    opacity: root.out ? 0 : root.aimed ? 0.2 : area.containsMouse || root.stood ? 0.1 : root.active ? 0.07 : 0
    Behavior on opacity { NumberAnimation { duration: Pace.tint } }
  }
  Item {
    id: art
    readonly property real nudge: root.upright || Look.tiles || !root.count ? 0 : 1.5
    x: (parent.width - width) / 2 + (root.side === "left" ? lift.value : root.side === "right" ? -lift.value : 0)
    y: (parent.height - height) / 2 - nudge + (root.side === "top" ? lift.value : root.upright ? 0 : -lift.value)
    width: (Look.tiles ? 35 : 23) * root.k; height: width
    scale: grow.value * Math.max(0, born.value); opacity: root.out ? 0 : Math.min(1, born.value * 1.3)
    transformOrigin: ({ left: Item.Left, right: Item.Right, top: Item.Top })[root.side] || Item.Bottom
    // A click presses it a little; let go, it comes back with a breath of its own.
    transform: Scale { origin.x: art.width / 2; origin.y: art.height; xScale: 1 + 0.07 * flat.value; yScale: 1 - 0.13 * flat.value }
    Suit { id: picture; anchors.fill: parent; visible: !root.brand && !root.bin; entry: root.item && root.item.entry ? root.item.entry : null; source: root.source }
    Loader { id: logo; anchors.centerIn: parent; active: root.brand; sourceComponent: Mark { width: (Look.tiles ? 31 : 22) * root.k; hot: area.containsMouse; lively: Look.prefs.light && Look.level !== "low" && !root.covered } }
    Loader { anchors.centerIn: parent; active: root.bin; sourceComponent: PailFace { width: (Look.tiles ? 37 : 25) * root.k; height: width } }
    Glyph { anchors.fill: parent; visible: root.glyph !== ""; text: root.glyph; font.pixelSize: Math.round(20 * root.k); color: Look.accent }
    Rectangle {
      anchors.fill: parent; radius: 8; color: Look.fillHover
      visible: root.glyph === "" && !root.brand && !root.bin && picture.status !== Image.Ready && picture.status !== Image.Loading
      Label { anchors.centerIn: parent; text: root.tip.charAt(0).toUpperCase(); font.weight: Font.DemiBold; color: Look.dim }
    }
  }
  Halo { on: root.stood; anchors.fill: art; gap: 3; radius: 9 * root.k; scale: art.scale; transformOrigin: art.transformOrigin }
  Spring { id: grow; target: 1 + Math.max(root.most * root.close, root.aimed ? 0.2 : 0); kind: Pace.track }
  Spring { id: flat; target: area.containsPress && !area.lifted && !area.spent ? 1 : fed.running ? 0.6 : 0; kind: Pace.press }
  Spring { id: lift; target: 0; kind: Pace.skip; rest: 0.02 }
  SequentialAnimation {
    id: hopping
    loops: root.starting ? Animation.Infinite : 1
    running: root.starting
    PropertyAction { target: lift; property: "target"; value: 7 * root.k }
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
    opacity: root.count && !root.out ? 1 : 0
    color: root.urgent ? Look.warn : Look.tiles ? Qt.alpha(Look.text, root.active ? 0.95 : 0.6) : root.active ? Look.accent : Look.faint
    Behavior on color { ColorAnimation { duration: Pace.fade } }
  }
  Spring { id: mark; target: root.active || root.urgent ? 14 : root.count > 1 ? 7 : 3; kind: Pace.move; rest: 0.05 }

  MouseArea {
    id: area
    anchors.fill: parent
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    cursorShape: Qt.PointingHandCursor
    onPressed: function(mouse) { spent = false; grip = at(mouse); deep = beyond(mouse); if (mouse.button === Qt.RightButton) { root.clicked = true; root.picked(mouse.button) } }
    // Held down it opens its menu, as the right button does, and the same press goes on to a line of it.
    property bool kept: false
    property bool lifted: false
    // It was pulled: letting go is not a click.
    property bool spent: false
    property real grip: 0
    property real deep: 0
    function beyond(m) { var p = mapToItem(null, m.x, m.y); return root.side === "left" ? p.x : root.side === "right" ? -p.x : root.side === "top" ? p.y : -p.y }
    function at(m) { var p = mapToItem(null, m.x, m.y); return root.upright ? p.y : p.x }
    onPositionChanged: function(mouse) {
      if (!(pressedButtons & Qt.LeftButton) || kept || !root.movable || spent && !lifted) return
      var by = at(mouse) - grip, out = beyond(mouse) - deep
      if (!lifted && Math.hypot(by, out) > 6) { lifted = true; spent = true; root.clicked = true }
      if (lifted) root.pulled(by, out)
    }
    onCanceled: if (lifted) { lifted = false; root.putDown() }
    pressAndHoldInterval: 500
    onPressAndHold: function(mouse) { if (mouse.button !== Qt.LeftButton || spent) return; kept = true; root.clicked = true; root.picked(Qt.RightButton) }
    onReleased: function(mouse) { if (lifted) { lifted = false; root.putDown() } if (spent) return; if (containsMouse && root.count && mouse.button !== Qt.RightButton && !kept) hopping.restart(); kept = false }
    onClicked: function(mouse) { if (mouse.button === Qt.RightButton || spent) return; root.clicked = true; root.picked(mouse.button) }
    onContainsMouseChanged: {
      if (containsMouse) root.hoverStarted()
      else { root.clicked = false; root.hoverEnded() }
    }
  }
  DropArea {
    id: offer
    property var carried: []
    anchors.fill: parent; enabled: root.program || root.bin; keys: ["text/uri-list"]
    // Turned down at the door it would hear nothing more, so the answer comes with the moves.
    onEntered: function(d) { carried = Dropped.paths(d); d.accepted = carried.length > 0; if (d.accepted && !root.bin) root.offered(carried) }
    onPositionChanged: function(d) { d.accepted = root.weighing || root.aimed }
    // Always a copy: who is asked to move a file takes it away from where it was.
    onDropped: function(d) { if (!root.aimed) { d.accepted = false; return } d.accept(Qt.CopyAction); root.dropped(carried) }
  }
}
