import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "."

// The files and folders of the desktop, under every window: each one where the person left it, on a grid from the right
// edge in. They are the ones of the Desktop folder. Dragging, choosing many, dropping into a folder or into another program.
Scope {
  id: root
  required property var screen
  property string screenName: ""
  readonly property bool here: Store.homeScreen === screenName
  readonly property string home: Quickshell.env("HOME")
  readonly property bool shown: here && Look.prefs.deskFiles !== false
  property string dir: ""
  property bool ready: false
  property string renaming: ""
  property string soon: ""
  property var entries: []
  // The chosen ones, by path.
  property var chosen: ({})
  readonly property var picked: entries.filter(function(e) { return chosen[e.path] === true })
  property var back: []
  function uri(p) { return "file://" + p.split("/").map(encodeURIComponent).join("/") }
  function pick(list) { var c = {}; list.forEach(function(p) { c[p] = true }); chosen = c }

  Process {
    running: root.here
    // Omarchy points the desktop to the home itself, which is not a desktop. The folder is only made when something is put in it.
    command: ["bash", "-c", "d=$(xdg-user-dir DESKTOP 2>/dev/null); d=${d%/}; [ -n \"$d\" ] && [ \"$d\" != \"${HOME%/}\" ] || d=$HOME/Desktop; echo \"$d\"; [ -d \"$d\" ] && echo yes"]
    stdout: StdioCollector { onStreamFinished: { var l = text.trim().split("\n"); root.dir = l[0]; root.ready = l[1] === "yes" } }
  }
  // The place where it is stays watched: made or taken away by anyone, it shows as it is.
  FolderListModel {
    id: around
    folder: root.dir ? root.uri(root.dir.slice(0, root.dir.lastIndexOf("/")) || "/") : "file:///proc/self/fdinfo"
    showFiles: false; showHidden: false
    function look() { if (root.dir && status === FolderListModel.Ready) root.ready = indexOf(root.uri(root.dir)) >= 0 }
    onStatusChanged: look()
    onCountChanged: look()
  }
  FolderListModel {
    id: folder
    folder: root.ready ? root.uri(root.dir) : "file:///proc/self/fdinfo"
    showDirsFirst: true; showDotAndDotDot: false; showHidden: false; caseSensitive: false; showOnlyReadable: false; sortField: FolderListModel.Name
    onStatusChanged: later.restart()
    onCountChanged: later.restart()
    onDataChanged: later.restart()
    onLayoutChanged: later.restart()
  }
  Timer {
    id: later; interval: 40
    onTriggered: {
      var out = []
      if (root.ready) for (var i = 0; i < folder.count; i++) out.push({ path: folder.get(i, "filePath"), name: folder.get(i, "fileName"), dir: folder.get(i, "fileIsDir"), at: Number(folder.get(i, "fileModified")) })
      root.entries = out
      if (root.soon && out.some(function(e) { return e.path === root.soon })) { root.pick([root.soon]); root.rename(root.soon) }
    }
  }

  // ---- where each one lies: [column from the right, row], kept by name
  property var places: ({})
  FileView {
    id: kept
    path: root.home + "/.local/state/skerry/desk.json"; printErrors: false; atomicWrites: true
    onLoaded: { try { root.places = JSON.parse(text()) || {} } catch (e) { root.places = {} } }
  }
  function keep(p) { places = p; kept.setText(JSON.stringify(p) + "\n") }
  readonly property real cell: 104
  readonly property real tallCell: 108
  readonly property real side: (Store.edge === "right" && !Look.prefs.hide ? Look.sideWidth + Look.sideMargin : 0) + 14
  readonly property real head: (Store.edge === "top" && !Look.prefs.hide ? Store.band : 0) + 16
  readonly property int rows: Math.max(1, Math.floor(((screen ? screen.height : 1080) - head - 100) / tallCell))
  readonly property int columns: Math.max(1, Math.floor(((screen ? screen.width : 1920) - side - 14) / cell))
  function spotOf(at) { return Qt.point((screen ? screen.width : 1920) - side - cell * (at[0] + 1), head + tallCell * at[1]) }
  // A gadget is lying there.
  function covered(c, r) { var d = Store.desks[screenName], s = spotOf([c, r]); return d ? d.covers(s.x + 8, s.y + 8, cell - 16, tallCell - 16) : false }
  readonly property var spots: {
    var out = {}, taken = {}, wait = []
    entries.forEach(function(e) {
      var p = places[e.name]
      if (p && p[0] < columns && p[1] < rows && !taken[p]) { out[e.path] = p; taken[p] = true } else wait.push(e)
    })
    var c = 0, r = 0
    wait.forEach(function(e) {
      while (c < columns && (taken[[c, r]] || covered(c, r))) if (++r >= rows) { r = 0; c++ }
      if (c >= columns) { out[e.path] = [columns - 1, rows - 1]; return }
      out[e.path] = [c, r]; taken[[c, r]] = true
    })
    return out
  }
  function cellAt(x, y) { return [Math.max(0, Math.min(columns - 1, Math.floor(((screen ? screen.width : 1920) - side - x) / cell))), Math.max(0, Math.min(rows - 1, Math.floor((y - head) / tallCell)))] }
  // Puts them from a place on, each in the nearest one that is free, as far from each other as they were.
  function settle(names, at, from) {
    // Placing one by hand is a choice: the order stops being kept.
    if (sorted) Look.choose("deskSort", "")
    var p = {}, busy = {}, k
    for (k in places) if (entries.some(function(e) { return e.name === k })) p[k] = places[k]
    // Whoever is not being moved stays where it is seen.
    entries.forEach(function(e) { if (names.indexOf(e.name) < 0) { p[e.name] = spots[e.path]; busy[spots[e.path]] = true } })
    names.forEach(function(n, i) {
      var want = from && from[i] ? [at[0] + from[i][0], at[1] + from[i][1]] : [at[0] + Math.floor((at[1] + i) / rows), (at[1] + i) % rows], best = null, near = 1e9
      for (var c = 0; c < columns; c++) for (var r = 0; r < rows; r++) {
        var d = (c - want[0]) * (c - want[0]) + (r - want[1]) * (r - want[1])
        if (d < near && !busy[[c, r]] && !covered(c, r)) { near = d; best = [c, r] }
      }
      if (best) { p[n] = best; busy[best] = true }
    })
    keep(p)
  }

  // ---- organising
  readonly property string sorted: Look.prefs.deskSort || ""
  // What each kind of file is called, and in which order they come.
  readonly property var shelves: [
    ["images", /^(png|jpe?g|webp|gif|bmp|svg|avif|ico|psd|kra|xcf|heic|tiff?)$/], ["documents", /^(pdf|docx?|odt|rtf|md|txt|rst|log|epub)$/], ["sheets", /^(xlsx?|ods|csv|tsv|pptx?|odp)$/],
    ["music", /^(mp3|flac|wav|ogg|opus|m4a|aac)$/], ["videos", /^(mp4|mkv|webm|mov|avi|m4v)$/], ["code", /^(js|mjs|ts|tsx|jsx|py|rs|go|c|h|cpp|hpp|cs|java|kt|dart|lua|rb|php|qml|sh|bash|zsh|sql|html|css|scss|json|toml|ya?ml|ini|conf|xml)$/],
    ["packed", /^(zip|7z|rar|gz|xz|zst|tar|tgz|bz2)$/], ["programs", /^(appimage|deb|rpm|exe|msi|apk|iso|img|dmg|desktop)$/]
  ]
  function kindOf(e) { var ext = e.name.lastIndexOf(".") > 0 ? e.name.split(".").pop().toLowerCase() : ""; for (var i = 0; i < shelves.length; i++) if (shelves[i][1].test(ext)) return i; return shelves.length }
  function ordered(by) {
    var name = function(a, b) { return a.name.localeCompare(b.name, undefined, { numeric: true }) }
    return entries.slice().sort(function(a, b) {
      if (by === "date") return b.at - a.at || name(a, b)
      if (a.dir !== b.dir) return a.dir ? -1 : 1
      return (by === "kind" && !a.dir ? kindOf(a) - kindOf(b) : 0) || name(a, b)
    })
  }
  function lined(list) { var p = {}, c = 0, r = 0; list.forEach(function(e) { while (c < columns - 1 && covered(c, r)) if (++r >= rows) { r = 0; c++ } p[e.name] = [c, r]; if (++r >= rows) { r = 0; c = Math.min(columns - 1, c + 1) } }); return p }
  // One after the other, like cards being dealt.
  property bool wave: false
  Timer { id: calm; interval: 1100; onTriggered: root.wave = false }
  function organize(by) { wave = true; calm.restart(); chosen = ({}); keep(lined(ordered(by))) }
  function hold(by) { Look.choose("deskSort", sorted === by ? "" : by) }
  // Also when it was chosen in the settings.
  onSortedChanged: if (sorted && entries.length) organize(sorted)
  // While it is kept in order, whatever comes or goes finds its place by itself.
  onEntriesChanged: if (sorted) { var p = lined(ordered(sorted)); if (JSON.stringify(p) !== JSON.stringify(places)) { wave = true; calm.restart(); keep(p) } }
  // The loose files go into a folder for each kind, and can come back.
  property var flying: ({})
  readonly property int loose: entries.filter(function(e) { return !e.dir }).length
  function gather() {
    var args = [], fly = {}, p = Object.assign({}, places), free = lined(entries.filter(function(e) { return e.dir }).concat(shelves.map(function(s, i) { return { name: "\n" + i } }))), n = 0
    chosen = ({})
    for (var i = 0; i <= shelves.length; i++) {
      var word = Store.t("desk.kind." + (i < shelves.length ? shelves[i][0] : "other")), list = entries.filter(function(e) { return !e.dir && kindOf(e) === i })
      if (!list.length) continue
      var own = entries.filter(function(e) { return e.dir && e.name === word })[0], at = own ? spots[own.path] : free["\n" + n++]
      if (!own) p[word] = at
      args.push("=" + word); list.forEach(function(e) { args.push(e.path); fly[e.path] = at })
    }
    if (!args.length) return
    wave = true; calm.restart(); flying = fly; landing.args = ["group", dir].concat(args); landing.places = p; landing.restart()
  }
  Timer { id: landing; property var args: []; property var places: ({}); interval: 620; onTriggered: { root.keep(places); root.run(args, function() { root.flying = ({}) }); giveUp.restart() } }
  Timer { id: giveUp; interval: 2500; onTriggered: root.flying = ({}) }

  // ---- what can be done
  Process {
    id: work
    property var then: null
    property bool undoing: false
    stdout: StdioCollector { onStreamFinished: {
      var r = { ok: false }; try { r = JSON.parse(text) } catch (e) {}
      if (!r.ok) root.flying = ({})
      if (!r.ok) Quickshell.execDetached(["omarchy-notification-send", "-g", "󰀦", Store.t("desk.failed"), r.error || ""])
      else if (!work.undoing && r.undo && r.undo.length) root.back = root.back.concat([r.undo]).slice(-20)
      var f = work.then; work.then = null; if (f && r.ok) f(r); later.restart()
    } }
  }
  function run(args, after, undoing) { if (work.running) return; work.then = after || null; work.undoing = !!undoing; work.command = [home + "/.local/share/skerry/skerry-core", "files"].concat(args); work.running = true }
  function undo() { if (!back.length) return; var u = back[back.length - 1]; back = back.slice(0, -1); run(u, null, true) }
  // The desktop becomes a folder of its own the first time something is made on it.
  Process {
    id: making
    property var after: null
    command: ["bash", "-c", "mkdir -p \"$1\" && if [ \"$(xdg-user-dir DESKTOP)\" != \"$1\" ] && command -v xdg-user-dirs-update >/dev/null; then xdg-user-dirs-update --set DESKTOP \"$1\"; fi", "bash", root.dir]
    onExited: function(code) { if (code) return; root.ready = true; var f = after; after = null; if (f) f() }
  }
  function ensure(f) { if (ready) f(); else { making.after = f; making.running = true } }
  // Made where the person asked for it.
  function make(kind, x, y) { ensure(function() { root.run([kind, root.dir, Store.t("desk.new." + kind) + (kind === "file" ? ".txt" : "")], function(r) { var p = r.made[0]; root.soon = p; root.settle([p.split("/").pop()], root.cellAt(x, y)); later.restart() }) }) }
  function open(list) { list.slice(0, 12).forEach(function(e) { if (e.dir) Quickshell.execDetached([home + "/.local/bin/skerry-files", e.path]); else Quickshell.execDetached(["xdg-open", e.path]) }) }
  function rename(p) { soon = ""; renaming = p; root.listen() }
  function named(e, to) { renaming = ""; to = to.trim(); if (to && to !== e.name) run(["rename", e.path, to], function(r) { var n = r.made && r.made[0]; if (!n) return; var p = Object.assign({}, root.places); p[n.split("/").pop()] = root.spots[e.path] || p[e.name]; delete p[e.name]; root.keep(p); root.pick([n]) }) }
  function trash(list) { if (list.length) run(["trash"].concat(list.map(function(e) { return e.path })), function() { root.chosen = ({}) }) }
  function carry(list, cut) { if (list.length) Quickshell.execDetached(["bash", "-c", "printf %s \"$1\" | wl-copy --type x-special/gnome-copied-files", "bash", (cut ? "cut\n" : "copy\n") + list.map(function(e) { return uri(e.path) }).join("\n")]) }
  function terminal(at) { ensure(function() { Quickshell.execDetached(["bash", "-c", "cd \"$1\" && exec setsid xdg-terminal-exec", "bash", at || root.dir]) }) }
  property var pasteAt: [0, 0]
  Process {
    id: taking
    command: ["bash", "-c", "t=$(timeout 2 wl-paste --list-types); case $t in *x-special/gnome-copied-files*) timeout 3 wl-paste --type x-special/gnome-copied-files;; *text/uri-list*) echo copy; timeout 3 wl-paste --type text/uri-list;; esac"]
    stdout: StdioCollector {
      onStreamFinished: {
        var l = text.split(/\r?\n/).filter(Boolean), cut = l[0] === "cut"
        root.bring(l.slice(1), cut, root.pasteAt, function() { if (cut) Quickshell.execDetached(["wl-copy", "--clear"]) })
      }
    }
  }
  function paste(x, y) { pasteAt = x === undefined ? [0, 0] : cellAt(x, y); taking.running = true }
  function paths(urls) { return urls.map(function(u) { return String(u) }).filter(function(x) { return x.indexOf("file://") === 0 }).map(function(x) { return decodeURIComponent(x.slice(7)) }) }
  function bring(urls, move, at, after) {
    var list = paths(urls)
    if (list.length) ensure(function() { root.run([move ? "move" : "copy", root.dir].concat(list), function(r) { var n = r.made.map(function(p) { return p.split("/").pop() }); root.settle(n, at); root.pick(r.made); if (after) after() }) })
  }
  // What is under a point of the screen, for the menu: the ones chosen, when it is one of them.
  function filesAt(px, py) {
    if (!win.visible) return []
    var hit = entries.filter(function(e) { var s = spotOf(spots[e.path]); return px >= s.x && py >= s.y && px < s.x + cell && py < s.y + tallCell })[0]
    if (!hit) { chosen = ({}); return [] }
    if (!chosen[hit.path]) pick([hit.path])
    return picked
  }
  Component.onCompleted: Store.shelves[screenName] = root
  onScreenNameChanged: Store.shelves[screenName] = root

  // The keyboard comes with the first thing chosen, and goes with the first window that is touched.
  property bool listening: false
  function listen() { primed.done = false; listening = true; primed.restart(); field.forceActiveFocus() }
  onPickedChanged: if (!picked.length && !renaming) listening = false
  Timer { id: primed; property bool done: false; interval: 140; onTriggered: done = true }
  Connections { target: ToplevelManager; function onActiveToplevelChanged() { if (ToplevelManager.activeToplevel && root.listening && primed.done) { root.listening = false; root.renaming = ""; root.chosen = ({}) } } }

  PanelWindow {
    id: win
    screen: root.screen
    visible: root.shown
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; right: true; bottom: true; left: true }
    WlrLayershell.namespace: "skerry-files"
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.keyboardFocus: !root.listening ? WlrKeyboardFocus.None : primed.done ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive

    Item {
      id: field
      anchors.fill: parent; focus: true
      Keys.onPressed: function(e) {
        if (root.renaming) return
        var ctrl = e.modifiers & Qt.ControlModifier, one = root.picked[0]
        e.accepted = true
        if (e.key === Qt.Key_Escape) root.chosen = ({})
        else if (e.key === Qt.Key_Delete) root.trash(root.picked)
        else if (e.key === Qt.Key_F2 && root.picked.length === 1) root.rename(one.path)
        else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && one) root.open(root.picked)
        else if (ctrl && e.key === Qt.Key_A) root.pick(root.entries.map(function(x) { return x.path }))
        else if (ctrl && e.key === Qt.Key_C) root.carry(root.picked, false)
        else if (ctrl && e.key === Qt.Key_X) root.carry(root.picked, true)
        else if (ctrl && e.key === Qt.Key_V) root.paste()
        else if (ctrl && e.key === Qt.Key_Z) root.undo()
        else if ([Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down].indexOf(e.key) >= 0 && one) {
          var from = root.spots[one.path], dx = e.key === Qt.Key_Left ? 1 : e.key === Qt.Key_Right ? -1 : 0, dy = e.key === Qt.Key_Down ? 1 : e.key === Qt.Key_Up ? -1 : 0, best = null, near = 1e9
          root.entries.forEach(function(x) { var s = root.spots[x.path], a = (s[0] - from[0]) * dx + (s[1] - from[1]) * dy, b = Math.abs((s[0] - from[0]) * dy) + Math.abs((s[1] - from[1]) * dx); if (a > 0 && a + b * 3 < near) { near = a + b * 3; best = x.path } })
          if (best) root.pick([best])
        } else e.accepted = false
      }

      // ---- the empty part: chooses what the rectangle touches, and takes what is dropped
      MouseArea {
        id: ground
        property point from
        property var had: ({})
        property bool pulling: false
        anchors.fill: parent; acceptedButtons: Qt.LeftButton
        onPressed: function(m) { root.renaming = ""; from = Qt.point(m.x, m.y); had = m.modifiers & (Qt.ControlModifier | Qt.ShiftModifier) ? root.chosen : ({}); pulling = false; if (root.picked.length && !(m.modifiers & Qt.ControlModifier)) root.chosen = ({}) }
        onPositionChanged: function(m) {
          if (!pulling && Math.hypot(m.x - from.x, m.y - from.y) < 6) return
          pulling = true
          band.x = Math.min(from.x, m.x); band.y = Math.min(from.y, m.y); band.width = Math.abs(m.x - from.x); band.height = Math.abs(m.y - from.y)
          var c = Object.assign({}, had), same = true
          root.entries.forEach(function(e) { var s = root.spotOf(root.spots[e.path]); if (s.x + 18 < band.x + band.width && s.x + root.cell - 18 > band.x && s.y + 8 < band.y + band.height && s.y + 96 > band.y) c[e.path] = true })
          var a = Object.keys(c), b = Object.keys(root.chosen)
          if (a.length !== b.length || a.some(function(k) { return !root.chosen[k] })) root.chosen = c
        }
        onReleased: { pulling = false; if (root.picked.length) root.listen() }
        // Omarchy opens the wallpapers this way, and this surface takes its clicks.
        onDoubleClicked: Store.run("uwsm-app -- $HOME/.local/bin/skerry-wallpapers")
        onCanceled: pulling = false
      }
      DropArea {
        anchors.fill: parent; keys: ["text/uri-list"]
        onDropped: function(d) {
          var at = root.cellAt(d.x, d.y)
          if (d.source && d.source.carried) { root.settle(d.source.carried.map(function(e) { return e.name }), at, d.source.carried.map(function(e) { var a = root.spots[e.path], b = root.spots[d.source.modelData]; return [a[0] - b[0], a[1] - b[1]] })); d.accept(Qt.MoveAction); return }
          root.bring(d.urls, d.formats.indexOf("application/x-skerry-files") >= 0 && !(d.modifiers & Qt.ControlModifier), at)
          d.accept(Qt.CopyAction)
        }
      }

      Repeater {
        model: ScriptModel { values: root.entries.map(function(e) { return e.path }) }
        Item {
          id: file
          required property string modelData
          required property int index
          readonly property var one: root.entries.find(function(e) { return e.path === file.modelData }) || ({ name: "", path: "", dir: false })
          readonly property bool here: root.chosen[modelData] === true
          readonly property bool renamed: root.renaming === modelData
          readonly property var trip: root.flying[modelData] || null
          readonly property point spot: root.spotOf(trip || root.spots[modelData] || [0, 0])
          readonly property int turn: root.wave ? Math.min(420, index * 26) : 0
          property var carried: null
          x: spot.x; y: spot.y; z: renamed ? 2 : 0; width: root.cell; height: root.tallCell
          Behavior on x { enabled: come.value > 0.98; SequentialAnimation { PauseAnimation { duration: file.turn } NumberAnimation { duration: root.wave ? 420 : 260; easing.type: root.wave ? Easing.OutBack : Easing.OutCubic; easing.overshoot: 0.9 } } }
          Behavior on y { enabled: come.value > 0.98; SequentialAnimation { PauseAnimation { duration: file.turn } NumberAnimation { duration: root.wave ? 420 : 260; easing.type: root.wave ? Easing.OutBack : Easing.OutCubic; easing.overshoot: 0.9 } } }
          opacity: Math.min(1, come.value * 1.4) * (file.Drag.active || root.lifted && file.here ? 0.35 : 1); scale: (0.7 + 0.3 * come.value) * squeeze.value * tuck.value
          Spring { id: tuck; target: file.trip ? 0.35 : 1; frequency: 13; damping: 0.9 }
          Spring { id: come; target: 0; frequency: 17; damping: 0.7; Component.onCompleted: late.start() }
          Timer { id: late; interval: 30 + Math.min(12, file.index) * 30; onTriggered: come.target = 1 }
          Spring { id: squeeze; target: into.containsDrag ? 1.08 : area.pressed ? 0.94 : 1; frequency: 32; damping: 0.5 }

          Drag.dragType: Drag.Automatic
          Drag.supportedActions: Qt.CopyAction | Qt.MoveAction
          Drag.proposedAction: Qt.CopyAction
          Drag.hotSpot: Qt.point(root.cell / 2, 38)
          Drag.onDragFinished: { Drag.active = false; root.lifted = false; carried = null }
          readonly property string load: (here ? root.picked.map(function(e) { return e.path }) : [modelData]).map(root.uri).join("\r\n")
          Drag.mimeData: ({ "text/uri-list": load, "text/plain": load, "application/x-skerry-files": "1" })

          Item {
            id: look
            anchors.fill: parent
            Rectangle { x: 14; y: 4; width: parent.width - 28; height: 68; radius: 16; border.width: into.containsDrag ? 2 : 0; border.color: Look.accent; color: file.here || into.containsDrag ? Qt.rgba(1, 1, 1, 0.2) : area.containsMouse ? Qt.rgba(1, 1, 1, 0.1) : "transparent"; Behavior on color { ColorAnimation { duration: 120 } } }
            FileFace { anchors.horizontalCenter: parent.horizontalCenter; y: 8; width: 60; height: 60; pixels: 96; entry: file.one }
            // The name lies on the wallpaper: white with a shade of its own, whatever the picture.
            Rectangle { visible: file.here && !file.renamed; anchors.centerIn: name; width: Math.min(file.width - 4, name.contentWidth + 14); height: name.height + 4; radius: 8; color: Look.accent }
            Label {
              id: name
              visible: !file.renamed
              x: 4; y: 75; width: parent.width - 8; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; maximumLineCount: 2; lineHeight: 0.95
              text: file.one.name; font.pixelSize: 12; font.weight: Font.Medium; color: file.here ? Look.accentText : "#ffffff"; style: file.here ? Text.Normal : Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.75)
            }
            Rectangle { visible: root.lifting && root.picked.length > 1; x: 64; y: 2; width: Math.max(22, count.implicitWidth + 12); height: 22; radius: 11; color: Look.accent; Label { id: count; anchors.centerIn: parent; text: root.picked.length; font.pixelSize: 12; font.weight: Font.DemiBold; color: Look.accentText } }
          }
          MouseArea {
            id: area
            property point from
            property bool taken: false
            anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton
            onPressed: function(m) {
              if (file.renamed) return
              root.renaming = ""; from = Qt.point(m.x, m.y); taken = false
              if (m.modifiers & Qt.ControlModifier) { var c = Object.assign({}, root.chosen); if (c[file.modelData]) delete c[file.modelData]; else c[file.modelData] = true; root.chosen = c }
              else if (!file.here) root.pick([file.modelData])
            }
            onPositionChanged: function(m) {
              if (!pressed || taken || file.renamed || Math.hypot(m.x - from.x, m.y - from.y) < 8) return
              taken = true
              if (!file.here) root.pick([file.modelData])
              file.carried = root.picked.slice(); root.lifting = true
              look.grabToImage(function(r) { root.lifting = false; if (!area.pressed) return; file.Drag.imageSource = r.url; root.lifted = true; file.Drag.active = true })
            }
            onReleased: { root.lifting = false; if (root.picked.length) root.listen() }
            onClicked: function(m) { if (!taken && !(m.modifiers & Qt.ControlModifier)) root.pick([file.modelData]) }
            onDoubleClicked: root.open([file.one])
          }
          // A folder takes what is dropped on it.
          DropArea {
            id: into
            anchors.fill: parent; keys: ["text/uri-list"]
            enabled: file.one.dir && !file.Drag.active && !(root.lifted && file.here)
            onDropped: function(d) { var l = root.paths(d.urls), ours = d.source !== null || d.formats.indexOf("application/x-skerry-files") >= 0; if (l.length) root.run([ours && !(d.modifiers & Qt.ControlModifier) ? "move" : "copy", file.modelData].concat(l)); d.accept(Qt.CopyAction) }
          }
          Loader {
            active: file.renamed; visible: active; x: -10; y: 74; width: parent.width + 20; height: 28
            sourceComponent: Item {
              Rectangle { anchors.fill: parent; radius: 9; color: Look.solid; border.width: 1; border.color: Look.accent }
              Field { id: edit; bare: true; anchors.fill: parent; size: 12; onAccepted: root.named(file.one, text); input.Keys.onEscapePressed: root.renaming = ""; Component.onCompleted: { text = file.one.name; Qt.callLater(function() { edit.input.forceActiveFocus(); var dot = file.one.dir ? -1 : file.one.name.lastIndexOf("."); if (dot > 0) edit.input.select(0, dot); else edit.input.selectAll() }) } }
            }
          }
        }
      }
      Rectangle { id: band; visible: opacity > 0; opacity: ground.pulling ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 110 } } radius: 6; color: Qt.alpha(Look.accent, 0.18); border.width: 1; border.color: Qt.alpha(Look.accent, 0.8) }
    }
  }
  // The picture of the pointer is being taken, and then carried.
  property bool lifting: false
  property bool lifted: false
}
