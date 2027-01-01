import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "."

// The information group, centered on the edge kept in Store.edge. It is a
// window of its own, because Omarchy's bar holds a single edge.
Item {
  id: root
  required property var host
  implicitWidth: 0

  Desk { screen: root.host.screen; screenName: root.host.screenName }
  Notice { screen: root.host.screen; screenName: root.host.screenName }
  Veil { screen: root.host.screen; screenName: root.host.screenName }
  DeskMenu { screen: root.host.screen; screenName: root.host.screenName }
  DeskFiles { screen: root.host.screen; screenName: root.host.screenName }
  DeskGround { monitor: root.host.screen; screenName: root.host.screenName }
  Gallery { screen: root.host.screen; screenName: root.host.screenName }
  // A breath of shade on the wallpaper, so that the menu bar reads over a bright sky.
  PanelWindow {
    screen: root.host.screen
    visible: root.host.screen !== null && Store.bare
    color: "transparent"; exclusionMode: ExclusionMode.Ignore; mask: Region {}
    anchors { top: true; left: true; right: true }
    implicitHeight: 64
    WlrLayershell.namespace: "skerry-shade"
    WlrLayershell.layer: WlrLayer.Bottom
    Rectangle {
      anchors.fill: parent
      gradient: Gradient {
        GradientStop { position: 0; color: { var d = [0, 1, 2].filter(function(z) { return Look.inkDark(root.host.screen, z) }).length; return d === 3 ? Qt.rgba(1, 1, 1, 0.3) : d ? "transparent" : Qt.rgba(0, 0, 0, 0.3) } }
        GradientStop { position: 1; color: "transparent" }
      }
    }
  }

  PanelWindow {
    id: win
    readonly property string edge: Store.edge
    readonly property bool flat: edge === "top" || edge === "bottom"
    readonly property bool bare: Store.bare
    readonly property real wide: screen ? screen.width : width
    readonly property real tall: screen ? screen.height : height
    function kept(where) { var b = root.host.bar; return b && b.position === where && !Look.prefs.hide ? b.barSize : 0 }
    // Where this window starts on the screen.
    readonly property point origin: Qt.point(edge === "right" ? wide - kept("right") - width : kept("left"), edge === "bottom" ? tall - kept("bottom") - height : kept("top"))

    screen: root.host.screen
    visible: root.host.screen !== null && (Look.prefs.clock || Look.prefs.status || Look.prefs.load)
    color: "transparent"
    anchors { top: win.edge !== "bottom"; bottom: win.edge !== "top"; left: win.edge !== "right"; right: win.edge !== "left" }
    // Room for the card that slides out of a pill.
    implicitWidth: 470
    readonly property int full: Math.min(tall - 40, 760)
    // At the top it has that room only from when the pointer comes: each number that turns draws the whole window again.
    implicitHeight: edge === "top" && !roomy ? Math.ceil(depth + 24) : full
    property bool roomy: false
    property Item touched: null
    Timer { interval: 900; repeat: true; running: win.roomy; onTriggered: if (!win.touched && !peek.open && !peek.showing) win.roomy = false }
    exclusionMode: ExclusionMode.Normal
    readonly property real depth: edge === "top" ? Store.band : (flat ? Look.islandHeight : Look.sideWidth) + Look.sideMargin
    exclusiveZone: Look.prefs.hide ? 0 : depth
    readonly property real slip: tuck.gone * (depth + 4)
    WlrLayershell.namespace: "skerry-side"
    WlrLayershell.layer: WlrLayer.Top
    mask: Region { item: group; Region { item: middle.active ? middle : null } Region { item: lead.visible ? lead : null } Region { item: peek.open ? peek.card : null } Region { item: Look.prefs.hide ? lip : null } }

    Tuck {
      id: tuck
      screen: win.screen; near: lipHover.hovered || groupHover.hovered || peek.over || leadHover.hovered || middleHover.hovered
      held: { var on = peek.open || carrying.active; var all = [middle, aside]; for (var i = 0; i < group.children.length; i++) all.push(group.children[i]); return on || all.some(function(c) { return (c.item || c).panelOpen === true }) }
    }
    // What is left at the edge to call the group back.
    Item {
      id: lip
      x: win.bare ? 0 : win.flat ? group.x : win.edge === "right" ? win.width - 3 : 0
      y: win.flat ? (win.edge === "top" ? 0 : win.height - 3) : group.y
      width: win.bare ? win.width : win.flat ? group.width : 3; height: win.flat ? 3 : group.height
      HoverHandler { id: lipHover; enabled: Look.prefs.hide }
    }

    QtObject {
      id: facade
      readonly property var bar: root.host.bar
      readonly property var screen: root.host.screen
      readonly property string screenName: root.host.screenName
      readonly property string edge: win.edge
      readonly property point origin: win.origin
      readonly property bool flat: win.flat
      readonly property bool bare: win.bare
      function setting(key, fallback) { return root.host.setting(key, fallback) }
      function hint(item, on) {
        if (on) { win.touched = item; win.roomy = true } else if (win.touched === item) win.touched = null
        if (!on || item.panelOpen !== true) peek.offer(item, on)
      }
      // A drag, in coordinates of this window.
      function carry(p) {
        var x = win.origin.x + p.x, y = win.origin.y + p.y
        var across = (x - win.kept("left")) / (win.wide - win.kept("left") - win.kept("right")), down = (y - win.kept("top")) / (win.tall - win.kept("top") - win.kept("bottom"))
        var far = { left: across, right: 1 - across, top: down, bottom: 1 - down }
        var best = win.edge
        for (var e in far) if (far[e] < far[best] - 0.02) best = e
        peek.close()
        carrying.target = best
        carrying.at = Qt.point(x, y)
        carrying.active = true
      }
      function drop(keep) {
        carrying.active = false
        if (keep) Store.setEdge(carrying.target)
      }
    }

    // The window is large only to hold the card that slides out. The blur is worked out over the area
    // named here, so it is the strip along the edge and, while there is one, the card.
    HyprlandWindow.visibleMask: Region {
      readonly property real thick: win.depth + 24
      x: win.edge === "right" ? win.width - thick : 0; y: win.edge === "bottom" ? win.height - thick : 0
      width: win.flat ? win.width : thick; height: win.flat ? thick : win.height
      Region {
        readonly property bool on: peek.open || peek.showing
        x: on ? peek.card.x - 44 : 0; y: on ? peek.card.y - 44 : 0; width: on ? peek.card.width + 88 : 0; height: on ? peek.card.height + 88 : 0
      }
    }
    readonly property rect ground: Qt.rect(origin.x + group.x, origin.y + group.y, group.width, group.height)
    readonly property rect heart: middle.active ? Qt.rect(middle.x, middle.y, middle.width, middle.height) : Qt.rect(0, 0, 0, 0)
    readonly property rect ahead: lead.visible ? Qt.rect(origin.x + lead.x, origin.y + lead.y, lead.width, lead.height) : Qt.rect(0, 0, 0, 0)
    onGroundChanged: grounded.restart()
    onAheadChanged: grounded.restart()
    onHeartChanged: grounded.restart()
    Timer { id: grounded; interval: 250; running: true; onTriggered: { Store.land(root.host.screenName, "side", win.ground); Store.land(root.host.screenName, "middle", win.heart); Store.land(root.host.screenName, "lead", win.ahead) } }

    Line {
      id: group
      flat: win.flat
      // On a menu bar the sound and the network end it, at the corner of the screen.
      layoutDirection: win.bare ? Qt.RightToLeft : Qt.LeftToRight
      opacity: carrying.active ? 0.35 : 1
      Behavior on opacity { NumberAnimation { duration: Pace.fade } }
      HoverHandler { id: groupHover; enabled: Look.prefs.hide }
      x: win.bare ? win.width - width - 6 : win.flat ? Math.round((win.width - width) / 2) : win.edge === "right" ? win.width - width - Look.sideMargin + win.slip : Look.sideMargin - win.slip
      // Upright, the window ends above the bottom bar; this is the middle of the whole screen.
      y: win.flat ? (win.edge === "top" ? (win.bare ? 0 : Look.sideMargin) - win.slip : win.height - height + win.slip) : Math.round(Math.max(0, win.tall / 2 - height / 2))
      function arrive(from) { for (var i = 0; i < children.length; i++) { var c = children[i].item || children[i]; if (c.arrive) c.arrive(Math.abs((win.flat ? x + c.x + c.width / 2 : y + c.y + c.height / 2) - from)) } }
      Connections { target: win; function onEdgeChanged() { Qt.callLater(function() { group.arrive(win.flat ? (carrying.at.x || win.width / 2) - win.origin.x : (carrying.at.y || win.height / 2) - win.origin.y) }) } }
      Loader { id: aside; active: Look.prefs.clock && !win.bare; visible: active; sourceComponent: face }
      Loader { active: Services.on && Look.prefs.aide !== false; visible: active; sourceComponent: SideAide { host: facade; place: win.screen ? win.screen.name : "" } }
      SideStatus { host: facade; visible: Look.prefs.status }
      SideLoad { host: facade; visible: Look.prefs.load }
    }

    // What is going on now, the time and the music, in the middle of a menu bar.
    Component { id: face; SideClock { host: facade; zone: 1 } }
    Loader {
      id: middle
      active: Look.prefs.clock && win.bare; visible: active; sourceComponent: face
      // In the middle of the screen, even with a dock standing beside it.
      x: Math.round(win.wide / 2 - win.origin.x - width / 2); y: -win.slip
      opacity: group.opacity
      HoverHandler { id: middleHover; enabled: Look.prefs.hide }
    }

    // The other end of a menu bar: the program in front and the workspaces.
    Row {
      id: lead
      visible: win.bare
      x: 16; y: -win.slip; height: Look.menuHeight; spacing: 14
      HoverHandler { id: leadHover; enabled: Look.prefs.hide }
      Label { id: front; height: parent.height; text: Store.frontOf(root.host.screenName); font.weight: Font.Bold; color: Look.inkOn(root.host.screen, 0) }
      Loader { height: parent.height; active: win.bare; sourceComponent: Dots { host: facade; ink: Look.inkOn(root.host.screen, 0); height: Look.menuHeight } }
    }

    Peek {
      id: peek
      edge: win.edge
      room: Qt.size(win.width, win.flat ? win.full : win.height)
      blocked: carrying.active || (pill !== null && (pill.panelOpen === true || pill.lit === true))
      readonly property Item seat: !pill ? null : pill.parent === group ? pill : pill.parent
      readonly property point base: seat === middle ? Qt.point(0, 0) : Qt.point(group.x, group.y)
      spot: pill && seat ? Qt.rect(base.x + seat.x + pill.glass.x, base.y + seat.y + pill.glass.y, pill.glass.width, pill.glass.height) : Qt.rect(0, 0, 0, 0)
    }
  }

  Carry { id: carrying; screen: root.host.screen; taken: win.kept; length: win.flat ? group.width : group.height }
}
