import QtQuick
import Quickshell
import Quickshell.Hyprland
import "."

Island {
  id: root
  property bool panelOpen: false
  property bool clipsOpen: false
  property bool searchOpen: false
  property bool talkOpen: false
  property bool windowsOpen: false
  property bool organizerOpen: false
  onPanelOpenChanged: if (panelOpen) start.redraw()
  pressable: false
  // On a small screen, only as many as fit along the edge.
  readonly property int most: { var s = root.host.screen; return !s ? 99 : flat ? (s.width < 1400 ? 7 : 99) : Math.max(3, Math.floor((s.height - 280) / (46 * Look.dock)) - 1) }
  readonly property var wanted: Store.dockItems.slice(0, Math.min(most, Look.prefs.apps)).map(function(i) { return i.id })
  property var kept: []
  // One that left stays in the list until it has shrunk away.
  onWantedChanged: {
    var out = wanted.slice()
    kept.forEach(function(id, i) { if (out.indexOf(id) < 0) out.splice(Math.min(i, out.length), 0, id) })
    if (JSON.stringify(out) !== JSON.stringify(kept)) kept = out
  }
  function forget(id) { if (wanted.indexOf(id) < 0) kept = kept.filter(function(k) { return k !== id }) }
  HoverHandler { id: near; onPointChanged: root.swell(); onHoveredChanged: root.swell() }
  loose: true

  // The pointer is taken back to where it would be with every icon at rest, so that the largest one is always
  // the one under it while its neighbours make room.
  function swell() {
    var all = [start], i, n, rest = [], total = 0, k = Look.dock, reach = 104 * k, still = Look.prefs.calm || !Look.prefs.swell
    for (i = 0; i < icons.count; i++) if (icons.itemAt(i)) all.push(icons.itemAt(i))
    n = all.length
    if (!near.hovered || still) { for (i = 0; i < n; i++) all[i].close = still && near.hovered && all[i].hovered ? 1 : 0; return }
    all.sort(function(a, b) { return root.flat ? a.x - b.x : a.y - b.y })
    for (i = 0; i < n; i++) { rest.push(total + all[i].base / 2); total += all[i].base + spacing }
    total -= spacing
    var pull = function(far) { far = Math.abs(far) / reach; return far >= 1 ? 0 : Math.pow(Math.cos(far * Math.PI / 2), 1.7) }
    var room = all[0].most * 35 * k, middle = root.mapToItem(null, root.width / 2, root.height / 2), p = root.flat ? near.point.scenePosition.x - middle.x : near.point.scenePosition.y - middle.y
    // Where a place of the dock at rest ends up, from its middle.
    var lands = function(at) {
      var left = 0, right = 0
      for (var j = 0; j < n; j++) {
        var more = room * pull(rest[j] - at), part = Math.max(0, Math.min(1, (at - rest[j]) / Math.max(1, all[j].base) + 0.5))
        left += more * part; right += more * (1 - part)
      }
      return at - total / 2 + (left - right) / 2
    }
    var a = 0, b = total
    for (i = 0; i < 12; i++) { var m = (a + b) / 2; if (lands(m) < p) a = m; else b = m }
    for (i = 0; i < n; i++) all[i].close = pull(rest[i] - (a + b) / 2)
  }

  // Omarchy owns this window: these bindings give it back as it was when the option is off.
  readonly property var strip: root.host.QsWindow.window
  readonly property string side: root.host.bar ? root.host.bar.position : "bottom"
  Tuck { id: tuck; screen: root.host.screen; near: edge.hovered; held: root.panelOpen || root.clipsOpen || root.searchOpen || root.windowsOpen || menu.open || preview.open }
  HoverHandler { id: edge; parent: root.strip ? root.strip.contentItem : root; enabled: Look.prefs.hide }
  Binding { target: root.strip; property: "exclusionMode"; value: ExclusionMode.Ignore; when: root.strip !== null && Look.prefs.hide }
  Binding { target: root.strip; property: "margins." + root.side; value: -Math.round((root.host.barSize - 3) * tuck.gone); when: root.strip !== null && (Look.prefs.hide || tuck.gone > 0) }
  // Clear room past the dock for icons that swell and hop. The space kept from windows stays the same, and so do clicks.
  flat: side === "top" || side === "bottom"
  from: side === "top" || side === "left" ? -1 : 1
  readonly property real thick: root.host.bar && root.host.bar.barSizeFor ? root.host.bar.barSizeFor(root.host.screenName) : root.host.barSize
  readonly property int air: 40
  Binding { target: root.strip; property: root.flat ? "implicitHeight" : "implicitWidth"; value: root.thick + root.air; when: root.strip !== null }
  // Omarchy waits for a window of exactly its size before showing the bar again after a resize.
  Timer { interval: 60; running: root.strip !== null && root.strip.settle === "revealing"; onTriggered: root.strip.finishSettle() }
  Region { id: solid; x: root.side === "right" ? root.air : 0; y: root.side === "bottom" ? root.air : 0; width: !root.strip ? 0 : root.flat ? root.strip.width : root.thick; height: !root.strip ? 0 : root.flat ? root.thick : root.strip.height }
  Binding { target: root.strip; property: "mask"; value: solid; when: root.strip !== null && !root.strip.underFullscreen }
  // Only what is drawn in the bar's window is worth a blur: its three groups, and over the dock the room for icons that hop.
  property var groups: []
  function lookGroups() {
    var found = [], seek = function(o) { if (!o) return; if ("listRows" in o && "region" in o) { found.push(o); return } for (var i = 0; i < (o.children || []).length; i++) seek(o.children[i]) }
    if (strip) seek(strip.contentItem)
    groups = found
  }
  onStripChanged: seeking.restart()
  Timer { id: seeking; interval: 800; running: true; onTriggered: root.lookGroups() }
  component Seen: Region {
    property var list: null
    readonly property rect box: { if (!list || list.width < 1 || list.height < 1) return Qt.rect(0, 0, 0, 0); list.x; list.y; list.parent.x; list.parent.width; root.strip.width; root.strip.height; list.parent.y; list.parent.height; var p = list.mapToItem(null, 0, 0); return root.flat ? Qt.rect(p.x - 40, 0, list.width + 80, root.strip.height) : Qt.rect(0, p.y - 40, root.strip.width, list.height + 80) }
    x: box.x; y: box.y; width: box.width; height: box.height
  }
  Region { id: seen; Seen { list: root.groups[0] || null } Seen { list: root.groups[1] || null } Seen { list: root.groups[2] || null } }
  Binding { target: root.strip ? root.strip.HyprlandWindow : null; property: "visibleMask"; value: seen; when: root.groups.length === 3 }
  inset: (Look.tiles ? 5 : 6) * Look.dock
  tall: Look.dockHeight; grown: Look.dock
  spacing: 1

  function iconOf(address) {
    for (var i = 0; i < icons.count; i++) {
      var icon = icons.itemAt(i)
      if (icon && icon.item && icon.item.windows.some(function(w) { return Store.addressOf(w) === address })) return icon
    }
    return null
  }
  function settle() { panelOpen = false; clipsOpen = false; searchOpen = false }
  // Where the bar's window starts on the screen.
  readonly property point corner: { var s = root.host.screen; return !s || !root.strip ? Qt.point(0, 0) : Qt.point(side === "right" ? s.width - root.strip.width : 0, side === "bottom" ? s.height - root.strip.height : 0) }
  // Where the glass is on the screen, for the panels to leave a hole over it.
  readonly property rect ground: {
    root.x; root.width; root.glass.width; root.glass.height; tuck.gone
    var s = root.host.screen
    if (!s || !root.strip) return Qt.rect(0, 0, 0, 0)
    var p = root.glass.mapToItem(null, 0, 0), o = root.corner
    return Qt.rect(p.x + o.x, p.y + o.y, root.glass.width, root.glass.height)
  }
  onGroundChanged: grounded.restart()
  Timer { id: grounded; interval: 250; running: true; onTriggered: Store.land(root.host.screenName, "dock", root.ground) }
  // Where the icon of a window is on this screen; without one, the middle of the dock.
  function spotOf(address) {
    var at = iconOf(address) || root.glass, p = at.mapToItem(null, at.width / 2, at.height / 2), out = root.host.barSize * tuck.gone
    return Qt.point(p.x + root.corner.x + (side === "right" ? out : side === "left" ? -out : 0), p.y + root.corner.y + (side === "bottom" ? out : side === "top" ? -out : 0))
  }
  Zone { screen: root.host.screen }
  Genie { id: genie; screen: root.host.screen; aim: root.spotOf; sideways: !root.flat; Component.onCompleted: Store.pourers[root.host.screenName] = genie; Component.onDestruction: if (Store.pourers[root.host.screenName] === genie) delete Store.pourers[root.host.screenName]; onLanded: function(address) { if (address === "assistant" || address === "notice") { Store.received(root.host.screenName); return } var icon = root.iconOf(address); if (icon) icon.hop() } }
  Connections {
    target: Store
    function onTucking(address, box, monitor) {
      if (monitor !== root.host.screenName) return
      preview.dismiss()
      genie.tuck(address, box, function() { Store.stow(address) })
    }
    function onRising(address, monitor, go) { if (monitor === root.host.screenName) genie.untuck(address, Store.kept[address], go) }
  }
  Connections {
    target: Store
    function onPanelRequested(panel, screen) { if (panel === "organizer" || panel === "arrange") {
        var here = screen === root.host.screenName, org = root.organizerOpen ? organizer.item : null
        if (here && org && panel === "arrange") org.tidy()
        else if (here && org && org.quick) org.begin()
        else { if (here) Store.hurried = panel === "arrange"; root.organizerOpen = here && !root.organizerOpen }
        return
      }
      if (panel === "start" && screen === root.host.screenName) root.panelOpen = !root.panelOpen; if (panel === "clips" && screen === root.host.screenName) root.clipsOpen = !root.clipsOpen; if (panel === "search" && screen === root.host.screenName) root.searchOpen = !root.searchOpen; if (panel === "assistant") { if (screen !== root.host.screenName) root.talkOpen = false; else if (root.talkOpen) root.park(); else if (!root.unpark()) { Store.parked = null; root.talkOpen = true } } }
    function onNearing(what) { if (what === "assistant" && Hyprland.focusedMonitor && Hyprland.focusedMonitor.name === root.host.screenName) talk.warm() }
    function onSwitching(what, screen) {
      if (what === "next" || what === "prev") {
        if (root.windowsOpen) { windows.item.call(what === "next" ? 1 : -1); return }
        if (screen !== root.host.screenName) return
        Hyprland.refreshToplevels()
        root.windowsOpen = true
        if (what === "prev") Qt.callLater(function() { if (windows.item) windows.item.call(-2) })
      } else if (root.windowsOpen) { if (what === "done" && windows.item) windows.item.pick(windows.item.at); else root.windowsOpen = false }
    }
  }

  DockIcon {
    id: start
    host: root.host; brand: true; tip: Store.t("start")
    onHoverStarted: begin.warm()
    onPicked: function(button) {
      if (button === Qt.RightButton) Store.run("omarchy-menu toggle root")
      else root.panelOpen = !root.panelOpen
    }
  }
  Repeater {
    id: icons
    model: Steady { list: root.kept }
    DockIcon {
      id: icon
      required property string modelData
      host: root.host
      gone: root.wanted.indexOf(modelData) < 0
      item: Store.dockItems.filter(function(i) { return i.id === modelData })[0] || item
      onFaded: root.forget(modelData)
      onHoverStarted: preview.offer(icon)
      onHoverEnded: preview.release()
      onPicked: function(button) {
        preview.dismiss()
        root.settle()
        var w = item.windows
        if (button === Qt.RightButton) { menu.show(icon); return }
        if (button === Qt.MiddleButton || !w.length) { Store.launch(item.entry); return }
        var at = -1
        for (var i = 0; i < w.length; i++) if (w[i].activated && !Store.minimized(w[i])) at = i
        var up = w.filter(function(o) { return !Store.minimized(o) })
        if (up.length === 1) { Store.flip(up[0], root.host.screenName); return }
        if (at < 0 || up.length < 2) Store.show(up[0] || w[0])
        else Store.show(up[(up.indexOf(w[at]) + 1) % up.length])
      }
    }
  }

  AppPreview { id: preview; bar: root.host.bar; anchorItem: root.glass }
  AppMenu { id: menu; bar: root.host.bar; anchorItem: root.glass }
  LazyPanel { id: begin; host: root.host; anchorItem: root.glass; seed: start; open: root.panelOpen; source: "StartPanel.qml"; onDismissed: root.panelOpen = false }
  LazyPanel { host: root.host; anchorItem: root.glass; open: root.clipsOpen; source: "ClipsPanel.qml"; onDismissed: root.clipsOpen = false }
  LazyPanel { id: talk; host: root.host; anchorItem: root.glass; open: root.talkOpen; source: "Talk.qml"; onDismissed: if (Services.busy > 0) root.park(); else root.talkOpen = false }
  Connections { target: talk.item; ignoreUnknownSignals: true; function onTucked() { root.park() } }
  // It goes on out of sight: the conversation is poured into its mark in the bar, as a window is into the dock.
  function park() {
    var to = Store.markOn(root.host.screenName), one = talk.item
    if (!root.talkOpen) return
    if (!to || !one || !one.card) { root.talkOpen = false; return }
    var c = one.card
    genie.tuck("assistant", Qt.rect(c.x, c.y, c.width, c.height), function() { one.vanish(); root.talkOpen = false; Store.parked = { at: Date.now(), screen: root.host.screenName } }, Qt.point(to.x, to.y), to.side)
  }
  // And out of it again, to where it was.
  function unpark() {
    var was = Store.parked, kept = Store.kept["assistant"], from = Store.markOn(root.host.screenName)
    if (!was || was.screen !== root.host.screenName || !kept || !kept.still || !from || Date.now() - was.at > 3600000) return false
    talk.warm(); Store.parked = null
    genie.untuck("assistant", kept, function() { Store.returning = true; root.talkOpen = true; delete Store.kept["assistant"] }, Qt.point(from.x, from.y), from.side)
    return true
  }
  LazyPanel { host: root.host; anchorItem: root.glass; open: root.searchOpen; source: "QuickSearch.qml"; onDismissed: root.searchOpen = false }
  LazyPanel { id: organizer; host: root.host; anchorItem: root.glass; open: root.organizerOpen; source: "Organizer.qml"; onDismissed: root.organizerOpen = false }
  LazyPanel { id: windows; host: root.host; anchorItem: root.glass; open: root.windowsOpen; source: "Switcher.qml"; onDismissed: root.windowsOpen = false }
}
