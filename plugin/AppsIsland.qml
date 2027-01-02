import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "."

Island {
  id: root
  property bool panelOpen: false
  property bool clipsOpen: false
  property bool searchOpen: false
  property bool talkOpen: false
  property bool windowsOpen: false
  property bool organizerOpen: false
  property bool dayOpen: false
  readonly property bool locked: !!host.bar && host.bar.sessionLocked === true
  onLockedChanged: Daily.locked = locked
  // Asked for at once, so that it is there for the arrival.
  readonly property string daily: Daily.how
  onPanelOpenChanged: if (panelOpen) { start.redraw(); wind.leave() }
  pressable: false
  // On a small screen, only as many as fit along the edge.
  readonly property int most: { var s = root.host.screen; return !s ? 99 : flat ? (s.width < 1400 ? 7 - (binned ? 1 : 0) : 99) : Math.max(3, Math.floor((s.height - 280) / (46 * Look.dock)) - (binned ? 2 : 1)) }
  // The trash, at the end.
  readonly property bool binned: Look.prefs.bin !== false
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
  readonly property bool touched: near.hovered
  loose: true

  // ---- an icon kept in the dock is pulled to another place, and the others make room
  property Item hauled: null
  property var seats: []
  property int seat: -1
  // Pulled out of the dock it leaves it: what will happen is said before the button comes up.
  property bool torn: false
  property bool tossed: false
  property real far: 0
  property point home: Qt.point(0, 0)
  readonly property alias flight: torn_.item
  LazyLoader { id: torn_; active: root.hauled !== null; component: Torn { dock: root } }
  Connections { target: Store; function onEscaped() { if (root.walking) root.walk(false); if (!root.hauled || settled.running) return; root.torn = false; root.seat = -2; root.hauled.letGo() } }
  function pull(icon, by, out) {
    if (!hauled) {
      if (settled.running) return
      preview.dismiss(); tossed = false; torn = false; far = 0
      var p = icon.mapToItem(null, icon.width / 2, icon.height / 2); home = Qt.point(p.x + corner.x, p.y + corner.y)
      hauled = icon
      seats = []
      for (var i = 0; i < icons.count; i++) { var o = icons.itemAt(i); if (o && o.movable && !o.gone) seats.push({ icon: o, at: (flat ? o.x + o.width / 2 : o.y + o.height / 2) }) }
      seat = seats.findIndex(function(s) { return s.icon === icon })
    }
    if (hauled !== icon || seat < 0) return
    far = out; torn = out > (torn ? 44 : 64) * Look.dock
    var from = seats.findIndex(function(s) { return s.icon === icon }), mine = seats[from].at, step = (flat ? icon.width : icon.height) + spacing
    if (torn) { icon.loose = true; icon.away = by; seat = from; seats.forEach(function(s, n) { if (n !== from) s.icon.away = n > from ? -step : 0 }); return }
    by = Math.max(seats[0].at - mine - 8, Math.min(seats[seats.length - 1].at - mine + 8, by))
    icon.loose = true; icon.away = by
    seat = seats.filter(function(s, n) { return n !== from && s.at < mine + by + (n > from ? step / 2 : -step / 2) }).length
    seats.forEach(function(s, n) { if (n !== from) s.icon.away = n > from && n <= seat ? -step : n < from && n >= seat ? step : 0 })
  }
  function putDown(icon) {
    if (hauled !== icon) return
    if (torn) { tossed = true; settled.interval = 190; settled.restart(); return }
    var from = seats.findIndex(function(s) { return s.icon === icon }), to = 0, size = function(s) { return (flat ? s.icon.width : s.icon.height) + spacing }
    // Given back: everyone to where they were.
    if (seat < 0) { seat = from; seats.forEach(function(s, n) { if (n !== from) s.icon.away = 0 }) }
    settled.interval = Math.abs(icon.away) > 140 || far > 64 ? 320 : 190
    seats.forEach(function(s, n) { if (n > from && n <= seat) to += size(s); else if (n < from && n >= seat) to -= size(s) })
    icon.place(icon.away); icon.loose = false; icon.away = to
    settled.restart()
  }
  // The row takes its new order when the icon is already where it goes, so nothing jumps.
  Timer {
    id: settled; interval: 190
    onTriggered: {
      var icon = root.hauled, ids = root.seats.map(function(s) { return s.icon.modelData }), from = root.seats.findIndex(function(s) { return s.icon === icon })
      if (root.tossed && icon) {
        // Its place is already closed: it goes without shrinking there again.
        var id = icon.modelData
        root.kept = root.kept.filter(function(k) { return k !== id })
        root.seats.forEach(function(s) { if (s.icon && s.icon !== icon) { s.icon.away = 0; s.icon.place(0) } })
        root.seats = []; root.hauled = null; root.seat = -1; root.torn = false; root.tossed = false
        Store.togglePin(id); Qt.callLater(root.swell); return
      }
      if (icon && from >= 0 && root.seat !== from) { ids.splice(root.seat, 0, ids.splice(from, 1)[0]); root.landed = icon.modelData }
      root.seats.forEach(function(s) { if (s.icon) { s.icon.away = 0; s.icon.place(0) } })
      root.seats = []; root.hauled = null; root.seat = -1
      Store.repin(ids)
      Qt.callLater(function() { root.landed = ""; root.swell() })
    }
  }
  property string landed: ""

  // ---- files held over an icon, for the programs that open them
  property string weighed: ""
  property var fits: []
  property bool unsure: false
  Process { id: weighing; stdout: StdioCollector { onStreamFinished: { try { root.fits = JSON.parse(text).apps.map(function(a) { return a.replace(/\.desktop$/, "") }) } catch (e) { root.fits = [] } root.unsure = false } } }
  function weigh(files) {
    var key = files.join("\n")
    if (key !== weighed) { weighed = key; fits = []; unsure = true; weighing.command = [Quickshell.env("HOME") + "/.local/share/skerry/skerry-core", "files", "programs"].concat(files.slice(0, 40)); weighing.running = false; weighing.running = true }
  }

  // ---- the keyboard in the dock: along it with the arrows or a letter, in with Enter, up into the menu
  property bool walking: false
  property int stood: -1
  function row() { var l = [start]; for (var i = 0; i < icons.count; i++) { var o = icons.itemAt(i); if (o && !o.gone) l.push(o) } if (binned) l.push(pail); return l }
  function walk(on) { if (on === walking) return; if (on) { settle(); preview.dismiss() } walking = on; stand(on ? Math.min(1, icons.count) : -1) }
  function stand(n) { var l = row(); stood = l.length && n >= 0 ? (n + l.length) % l.length : -1; l.forEach(function(o, i) { o.stood = i === root.stood }); swell() }
  function seek(c) { var l = row(); for (var i = 1; i <= l.length; i++) { var n = (Math.max(0, stood) + i) % l.length; if (l[n].tip.toLowerCase().indexOf(c.toLowerCase()) === 0) { stand(n); return } } }
  function key(e) {
    var l = row(), on = l[stood], ahead = flat ? Qt.Key_Right : Qt.Key_Down, back = flat ? Qt.Key_Left : Qt.Key_Up, up = { bottom: Qt.Key_Up, top: Qt.Key_Down, left: Qt.Key_Right, right: Qt.Key_Left }[side]
    e.accepted = true
    if (e.key === ahead || e.key === Qt.Key_Tab) stand(stood + 1)
    else if (e.key === back || e.key === Qt.Key_Backtab) stand(Math.max(0, stood) - 1)
    else if (e.key === Qt.Key_Home) stand(0)
    else if (e.key === Qt.Key_End) stand(l.length - 1)
    else if (e.key === Qt.Key_Escape) walk(false)
    else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) && !e.isAutoRepeat) { walk(false); if (on) on.picked(Qt.LeftButton) }
    else if (e.key === up || e.key === Qt.Key_Menu) { walk(false); if (on) on.picked(Qt.RightButton) }
    else if (e.text > " ") seek(e.text)
  }
  LazyLoader { active: root.walking; component: DockKeys { dock: root } }

  // The pointer is taken back to where it would be with every icon at rest, so that the largest one is always
  // the one under it while its neighbours make room.
  function swell() {
    if (hauled) return
    var all = [start], i, n, rest = [], total = 0, k = Look.dock, reach = 104 * k, still = Look.prefs.calm || !Look.prefs.swell
    for (i = 0; i < icons.count; i++) if (icons.itemAt(i)) all.push(icons.itemAt(i))
    if (binned) all.push(pail)
    n = all.length
    if (walking) { for (i = 0; i < n; i++) all[i].close = all[i].stood && !still ? 0.7 : 0; return }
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
  Tuck { id: tuck; screen: root.host.screen; near: edge.hovered; held: root.walking || root.hauled !== null || root.panelOpen || root.clipsOpen || root.searchOpen || root.windowsOpen || menu.open || preview.open }
  HoverHandler { id: edge; parent: root.strip ? root.strip.contentItem : root; enabled: Look.prefs.hide }
  Binding { target: root.strip; property: "exclusionMode"; value: ExclusionMode.Ignore; when: root.strip !== null && Look.prefs.hide }
  Binding { target: root.strip; property: "margins." + root.side; value: -Math.round((root.host.barSize - 3) * tuck.gone); when: root.strip !== null && (Look.prefs.hide || tuck.gone > 0) }
  // Clear room past the dock for icons that swell and hop. The space kept from windows stays the same, and so do clicks.
  flat: side === "top" || side === "bottom"
  from: side === "top" || side === "left" ? -1 : 1
  readonly property real thick: root.host.bar && root.host.bar.barSizeFor ? root.host.bar.barSizeFor(root.host.screenName) : root.host.barSize
  readonly property int air: 40
  Binding { target: root.strip; property: root.flat ? "implicitHeight" : "implicitWidth"; value: root.thick + root.air; when: root.strip !== null }
  // What the bar leaves empty is the desktop, for the rectangle, the menu and the windows under it. Without this a pull there
  // takes the whole bar to another edge. Hidden, all of its edge has to feel the pointer.
  property var lists: []
  function look() {
    var found = [], todo = root.strip ? [root.strip.contentItem] : []
    while (todo.length) { var it = todo.pop(); if ("listRows" in it && "region" in it) found.push(it); else for (var i = 0; i < it.children.length; i++) todo.push(it.children[i]) }
    lists = found
  }
  readonly property var outside: strip ? strip.contentItem : null
  onOutsideChanged: Qt.callLater(look)
  function along(item, axis) { var n = 0; while (item && root.strip && item !== root.strip.contentItem) { n += item[axis]; item = item.parent } return n }
  Instantiator {
    id: parts
    model: root.lists
    Region {
      required property var modelData
      readonly property bool any: modelData.width > 1 && modelData.height > 1
      // With room for the icons that swell.
      x: root.along(modelData, "x") - (root.flat ? 24 : root.air); y: root.along(modelData, "y") - (root.flat ? root.air : 24)
      width: any ? modelData.width + 2 * (root.flat ? 24 : root.air) : 0; height: any ? modelData.height + 2 * (root.flat ? root.air : 24) : 0
    }
    onObjectAdded: Qt.callLater(root.gather); onObjectRemoved: Qt.callLater(root.gather)
  }
  property list<Region> pieces
  function gather() { var l = []; for (var i = 0; i < parts.count; i++) if (parts.objectAt(i)) l.push(parts.objectAt(i)); pieces = l }
  Region { id: taken; regions: root.pieces }
  Region { id: nothing }
  Binding { target: root.strip; property: "mask"; value: root.strip && root.strip.underFullscreen && !root.strip.dragActive ? nothing : taken; when: root.strip !== null && root.pieces.length > 0 && !Look.prefs.hide }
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
    readonly property rect box: { if (!list || !list.parent || !root.strip || list.width < 1 || list.height < 1) return Qt.rect(0, 0, 0, 0); list.x; list.y; list.parent.x; list.parent.width; root.strip.width; root.strip.height; list.parent.y; list.parent.height; var p = list.mapToItem(null, 0, 0); return root.flat ? Qt.rect(p.x - 40, 0, list.width + 80, root.strip.height) : Qt.rect(0, p.y - 40, root.strip.width, list.height + 80) }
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
    var at = address === "bin" && binned ? pail : iconOf(address) || root.glass, p = at.mapToItem(null, at.width / 2, at.height / 2), out = root.host.barSize * tuck.gone
    return Qt.point(p.x + root.corner.x + (side === "right" ? out : side === "left" ? -out : 0), p.y + root.corner.y + (side === "bottom" ? out : side === "top" ? -out : 0))
  }
  Zone { screen: root.host.screen }
  Genie { id: genie; screen: root.host.screen; aim: root.spotOf; sideways: !root.flat; Component.onCompleted: Store.pourers[root.host.screenName] = genie; Component.onDestruction: { for (var s in Store.pourers) if (Store.pourers[s] === genie) delete Store.pourers[s] } onLanded: function(address) { if (address === "assistant" || address === "notice") { Store.received(root.host.screenName); return } var icon = root.iconOf(address); if (icon) icon.hop() } }
  Recede { id: recede; screen: root.host.screen }
  Connections {
    target: Store
    function onSinking(address, boxes, monitor) { if (monitor === root.host.screenName) recede.sink(boxes, function() { Store.sunk(address) }) }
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
      if (panel === "dock") { root.walk(screen === root.host.screenName && !root.walking); return }
      if (panel === "daily") { root.dayOpen = screen === root.host.screenName && !root.dayOpen; return }
      if (panel === "start" && screen === root.host.screenName) root.panelOpen = !root.panelOpen; if (panel === "clips" && screen === root.host.screenName) root.clipsOpen = !root.clipsOpen; if (panel === "search" && screen === root.host.screenName) root.searchOpen = !root.searchOpen; if (panel === "assistant") { if (screen !== root.host.screenName) root.talkOpen = false; else if (root.talkOpen) root.park(); else if (!root.unpark()) { Store.parked = null; root.talkOpen = true } } }
    function onNearing(what) { if (what === "assistant" && Hyprland.focusedMonitor && Hyprland.focusedMonitor.name === root.host.screenName) talk.warm() }
    function onSwitching(what, screen) {
      if (what === "next" || what === "prev") {
        if (root.windowsOpen) { windows.item.call(what === "next" ? 1 : -1); return }
        if (screen !== root.host.screenName) return
        Hyprland.refreshToplevels()
        root.windowsOpen = true
        if (what === "prev") Qt.callLater(function() { if (windows.item) windows.item.call(windows.item.using ? -2 : -1) })
      } else if (root.windowsOpen) { if (what === "done" && windows.item) windows.item.pick(windows.item.at); else root.windowsOpen = false }
    }
  }

  // Something of the dock is open: neither a preview nor a name comes up over it.
  readonly property bool busy: menu.open || panelOpen || clipsOpen || searchOpen || windowsOpen || organizerOpen || dayOpen || talkOpen
  // What the mark lets out goes through the glass it stands on, on its way up to the panel.
  within: Breath {
    id: wind
    anchors.fill: parent; radius: root.glass.bow; open: root.panelOpen; keeps: false; span: 1500
    function leave() { origin = start.mapToItem(wind, start.width / 2, start.height / 2); puff() }
  }
  DockIcon {
    id: start
    host: root.host; quiet: root.busy; brand: true; tip: Store.t("start")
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
      host: root.host; quiet: root.busy
      gone: root.wanted.indexOf(modelData) < 0
      item: Store.dockItems.filter(function(i) { return i.id === modelData })[0] || item
      movable: item !== null && item.pinned === true
      onPulled: function(by, out) { root.pull(icon, by, out) }
      out: root.hauled === icon && root.flight !== null && root.flight.shown
      program: item !== undefined && item !== null && !!item.entry; fits: root.fits; weighing: root.unsure
      onOffered: function(files) { root.weigh(files) }
      onDropped: function(files) { Store.launch(item.entry, files) }
      onPutDown: root.putDown(icon)
      Component.onCompleted: if (modelData === root.landed) here()
      onFaded: root.forget(modelData)
      onHoverStarted: preview.offer(icon)
      onHoverEnded: preview.release(icon)
      onPicked: function(button) {
        preview.dismiss()
        root.settle()
        var w = item.windows
        if (button === Qt.RightButton) { menu.show(icon, icon.finger); return }
        if (button === Qt.MiddleButton || !w.length) { Store.launch(item.entry); return }
        var at = -1
        for (var i = 0; i < w.length; i++) if (w[i].activated && !Store.minimized(w[i])) at = i
        var up = w.filter(function(o) { return !Store.minimized(o) })
        if (up.length === 1) { Store.flip(up[0], root.host.screenName); return }
        if (at < 0 || up.length < 2) Store.show(Store.latest(up.length ? up : w))
        else Store.show(up[(up.indexOf(w[at]) + 1) % up.length])
      }
    }
  }

  DockIcon {
    id: pail
    // What was last done on the desktop, when it was throwing something away.
    readonly property var shelf: { menu.open; return Store.shelves[Store.homeScreen] || Store.shelves[root.host.screenName] || null }
    readonly property var last: { var did = shelf && shelf.back || []; return did[did.length - 1] || null }
    readonly property var choices: [["󰏌", Store.t("app.open"), function() { pail.picked(Qt.LeftButton) }]].concat(last && last[0] === "restore" ? [["󰕌", Store.t("bin.back"), function() { shelf.undo() }]] : [],
      [["󰩺", Store.t("desk.empty"), function() { menu.turn("empty") }, true, !Pail.full, true], null, ["󰐄", Store.t("bin.off"), function() { Look.choose("bin", false) }]])
    host: root.host; quiet: root.busy; bin: true; gone: !root.binned
    tip: !Pail.full ? Store.t("bin.none") : Pail.items === 1 ? Store.t("bin.one") : Store.t("bin.many").arg(Pail.items.toLocaleString(Store.locale, "f", 0))
    onHoverStarted: { Pail.count(); preview.offer(pail) }
    onHoverEnded: preview.release(pail)
    onDropped: function(files) { if (shelf) shelf.throwIn(files) }
    onPicked: function(button) {
      preview.dismiss()
      root.settle()
      if (button === Qt.RightButton) { menu.show(pail, pail.finger); return }
      pail.hop()
      if (shelf) shelf.openTrash()
    }
    property int had: 0
    Connections { target: Pail; function onItemsChanged() { if (Pail.items > pail.had) pail.gulp(); pail.had = Pail.items } }
  }

  AppPreview { id: preview; bar: root.host.bar; anchorItem: root.glass; blocked: root.busy }
  AppMenu { id: menu; bar: root.host.bar; anchorItem: root.glass; onEmptied: if (pail.shelf) pail.shelf.empty() }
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
  LazyPanel { host: root.host; anchorItem: root.glass; open: root.dayOpen; source: "DayView.qml"; onDismissed: root.dayOpen = false }
  LazyPanel { id: organizer; host: root.host; anchorItem: root.glass; open: root.organizerOpen; source: "Organizer.qml"; onDismissed: root.organizerOpen = false }
  LazyPanel { id: windows; host: root.host; anchorItem: root.glass; open: root.windowsOpen; source: "Switcher.qml"; onDismissed: root.windowsOpen = false }
}
