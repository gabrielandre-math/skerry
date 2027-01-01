import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "."
import "Dropped.js" as Dropped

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
      var fly = {}, some = false; out.forEach(function(e) { if (root.flying[e.path]) { fly[e.path] = root.flying[e.path]; some = true } }); if (some || Object.keys(root.flying).length) root.flying = fly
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
  readonly property real side: Math.max(Store.docked(screen, "right"), Store.edge === "right" && !Look.prefs.hide ? Look.sideWidth + Look.sideMargin : 0) + 14
  readonly property real head: Math.max(Store.docked(screen, "top"), Store.edge === "top" && !Look.prefs.hide ? Store.band : 0) + 16
  readonly property int rows: Math.max(1, Math.floor(((screen ? screen.height : 1080) - head - 100) / tallCell))
  readonly property int columns: Math.max(1, Math.floor(((screen ? screen.width : 1920) - side - 14 - Store.docked(screen, "left")) / cell))
  function spotOf(at) { return Qt.point((screen ? screen.width : 1920) - side - cell * (at[0] + 1), head + tallCell * at[1]) }
  // A gadget is lying there.
  function covered(c, r) { var d = Store.desks[screenName], s = spotOf([c, r]); return d && typeof d.covers === "function" ? d.covers(s.x + 8, s.y + 8, cell - 16, tallCell - 16) : false }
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
    if (!names.length) return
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
  Timer { id: giveUp; interval: 2500; onTriggered: if (root.asked) restart(); else root.flying = ({}) }

  // ---- what can be done: one thing after the other, with its progress while it takes long
  readonly property string tool: home + "/.local/share/skerry/skerry-core"
  property var queue: []
  property var job: null
  property var ahead: []
  // elsewhere: asked from another place, which keeps the keyboard.
  function run(args, after, way, elsewhere) { queue = queue.concat([{ args: args, then: after || null, way: way || "", elsewhere: elsewhere === true, began: Date.now(), at: 0, of: 0, done: 0, all: 0, name: "" }]); next() }
  function next() { if (job || work.running || !queue.length) return; job = queue[0]; queue = queue.slice(1); work.last = null; work.running = true }
  function stop() { if (work.running) work.write("stop\n") }
  // The question that waits for the person. The time it waits is not time the job took.
  property var asked: null
  function answer(word, all) {
    var a = asked
    if (!a) return
    asked = null
    if (job) job = Object.assign({}, job, { began: job.began + Date.now() - a.since })
    if (work.running) work.write(word === "stop" ? "stop\n" : word + (all ? " all\n" : "\n"))
  }
  Process {
    id: work
    property var last: null
    command: [root.tool, "files", "live"]
    stdinEnabled: true
    onStarted: write(JSON.stringify(root.job.args) + "\n")
    stdout: SplitParser {
      onRead: function(line) {
        var d
        try { d = JSON.parse(line) } catch (e) { return }
        if (d.ok !== undefined) work.last = d
        else if (d.ask) root.asked = Object.assign({ since: Date.now(), job: root.job ? root.job.args : null }, d.ask)
        else if (root.job) root.job = Object.assign({}, root.job, { at: d.at, of: d.of, done: d.done, all: d.all, name: d.name || "" })
      }
    }
    onExited: Qt.callLater(root.finish)
  }
  function finish() {
    var r = work.last || { ok: false, error: "" }, j = job
    job = null; asked = null
    if (!j) return
    if (!r.ok) {
      flying = ({})
      var why = "desk.failed." + r.code
      if (r.code !== "stopped") Quickshell.execDetached(["omarchy-notification-send", "-g", "󰀦", Store.t("desk.failed"), Store.t(why) !== why ? Store.t(why) : r.error || ""])
    }
    if (r.ok ? Date.now() - j.began > 500 : r.code !== "stopped") Store.sound(r.ok ? "copy" : "error")
    if (r.undo && r.undo.length) {
      if (j.way === "undo") ahead = ahead.concat([r.undo]).slice(-20)
      else { back = back.concat([r.undo]).slice(-20); if (!j.way) ahead = [] }
    }
    // Stopped half way, what was done is still there.
    if (j.then && (r.ok || (r.made || []).length)) j.then(r)
    // The keys stay here after what was asked here, unless it took long enough to go elsewhere.
    if (r.ok && !j.elsewhere && Date.now() - j.began < 1500) { regret.restart(); listen() }
    Pail.count(); later.restart(); next()
  }
  function undo() { if (!back.length) return; var u = back[back.length - 1]; back = back.slice(0, -1); run(u, null, "undo") }
  function redo() { if (!ahead.length) return; var u = ahead[ahead.length - 1]; ahead = ahead.slice(0, -1); run(u, null, "redo") }
  // A word at the foot of the desktop, for what leaves no other mark.
  property string word: ""
  function tell(w) { word = w; told.restart() }
  Timer { id: told; interval: 2600; onTriggered: root.word = "" }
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
  function open(list) { Qt.callLater(hush); list.slice(0, 12).forEach(function(e) { if (e.dir) Quickshell.execDetached([home + "/.local/bin/skerry-files", e.path]); else Quickshell.execDetached(["xdg-open", e.path]) }) }
  function rename(p) { soon = ""; renaming = p; root.listen() }
  function named(e, to) { renaming = ""; to = to.trim(); if (to && to !== e.name) run(["rename", e.path, to], function(r) { var n = r.made && r.made[0]; if (!n) return; var p = Object.assign({}, root.places); p[n.split("/").pop()] = root.spots[e.path] || p[e.name]; delete p[e.name]; root.keep(p); root.pick([n]) }) }
  // To the dock they go by themselves, in an arc, and then into the trash.
  function trash(list) {
    var gone = list.map(function(e) { return e.path }), dock = Store.pourers[screenName]
    if (!gone.length || sinking.running) return
    if (Look.prefs.bin === false || Look.prefs.calm || !Pace.still(100) || !dock || !shown) { run(["trash"].concat(gone), function() { root.chosen = ({}) }); return }
    var at = dock.aim("bin"), fly = {}
    gone.forEach(function(p) { fly[p] = at })
    sinking.gone = gone; flying = fly; sinking.restart()
  }
  Timer { id: sinking; property var gone: []; interval: Pace.still(400); onTriggered: { root.run(["trash"].concat(gone), function() { root.chosen = ({}) }); giveUp.restart() } }
  // Let go over the trash of the dock.
  function throwIn(paths) {
    var out = paths.filter(function(p) { return p.indexOf(Pail.folder + "/") !== 0 })
    if (out.length) run(["trash"].concat(out), function() { root.chosen = ({}) }, "", !out.every(function(p) { return p.indexOf(root.dir + "/") === 0 }))
  }
  function empty() { run(["empty"], function() { root.tell(Store.t("desk.emptied")) }) }
  function pathsOf(list) { return list.map(function(e) { return e.path }) }
  // What is born beside something lies close to it.
  function beside(r, e) { if (!r.made || !r.made.length) return; root.settle(r.made.map(function(p) { return p.split("/").pop() }), e && root.spots[e.path] || [0, 0]); root.pick(r.made); later.restart() }
  function duplicate(list) { if (list.length) run(["copy", dir].concat(pathsOf(list)), function(r) { root.beside(r, list[0]) }) }
  function link(list) { if (list.length) run(["link", dir, Store.t("desk.link.word")].concat(pathsOf(list)), function(r) { root.beside(r, list[0]) }) }
  function gatherIn(list) { var at = spots[list[0].path]; run(["gather", dir, Store.t("desk.new.folder")].concat(pathsOf(list)), function(r) { var p = r.made[0]; root.soon = p; root.settle([p.split("/").pop()], at); later.restart() }) }
  function packed(n) { return /\.(zip|7z|rar|tar|tgz|tbz2?|txz|tzst|gz|bz2|xz|zst|iso|cab|jar)$/i.test(n) }
  function pack(list, ext) { var e = list[0], n = list.length > 1 ? Store.t("desk.pack.name") : e.dir ? e.name : e.name.replace(/(.)\.[^.]+$/, "$1"); run(["pack", dir + "/" + n + "." + ext].concat(pathsOf(list)), function(r) { root.beside(r, e) }) }
  function unpack(list) { run(["unpack", dir].concat(pathsOf(list)), function(r) { root.beside(r, list[0]) }) }
  function copyPath(list) { Quickshell.clipboardText = pathsOf(list).join("\n"); tell(Store.t("desk.path.copied")) }
  function wall(e) { Quickshell.execDetached([home + "/.local/bin/skerry", "paper", e.path]) }
  function openWith(id, list) { Qt.callLater(hush); Quickshell.execDetached(["uwsm-app", "--", "gtk-launch", id].concat(pathsOf(list))) }
  // The window of the files, with these ones chosen; what: "props" or "with" opens that card over it.
  function reveal(list, what) {
    Qt.callLater(hush)
    var p = list.length ? pathsOf(list) : [dir], of = p[0].slice(0, p[0].lastIndexOf("/")) || "/"
    Quickshell.execDetached({ command: [home + "/.local/bin/skerry-files", of], environment: { SKERRY_ITEM: p.join("\n"), SKERRY_OPEN: what || "" } })
  }
  function openTrash() { Qt.callLater(hush); Quickshell.execDetached(["bash", "-c", "mkdir -p \"$1\" && exec \"$2\" \"$1\"", "bash", home + "/.local/share/Trash/files", home + "/.local/bin/skerry-files"]) }
  function carry(list, cut) { if (list.length) Quickshell.execDetached(["bash", "-c", "printf %s \"$1\" | wl-copy --type x-special/gnome-copied-files", "bash", (cut ? "cut\n" : "copy\n") + list.map(function(e) { return uri(e.path) }).join("\n")]) }
  function terminal(at) { Qt.callLater(hush); ensure(function() { Quickshell.execDetached(["bash", "-c", "cd \"$1\" && exec setsid xdg-terminal-exec", "bash", at || root.dir]) }) }
  property var pasteAt: [0, 0]
  Process {
    id: taking
    command: ["bash", "-c", "t=$(timeout 2 wl-paste --list-types); case $t in *x-special/gnome-copied-files*) timeout 3 wl-paste --type x-special/gnome-copied-files;; *text/uri-list*) echo copy; timeout 3 wl-paste --type text/uri-list;; esac"]
    stdout: StdioCollector {
      onStreamFinished: {
        var l = text.split(/\r?\n/).filter(Boolean), cut = l[0] === "cut"
        if (root.linking) { var from = root.paths(l.slice(1)); root.linking = false; if (from.length) root.ensure(function() { root.run(["link", root.dir, Store.t("desk.link.word")].concat(from), function(r) { root.settle(r.made.map(function(p) { return p.split("/").pop() }), root.pasteAt); root.pick(r.made) }) }); return }
        root.bring(root.paths(l.slice(1)), cut ? "move" : "", root.pasteAt, function() { if (cut) Quickshell.execDetached(["wl-copy", "--clear"]) })
      }
    }
  }
  property bool linking: false
  function paste(x, y, links) { pasteAt = x === undefined ? [0, 0] : cellAt(x, y); linking = links === true; taking.running = true }
  function paths(urls) { return urls.map(function(u) { return String(u) }).filter(function(x) { return x.indexOf("file://") === 0 }).map(function(x) { return decodeURIComponent(x.slice(7)) }) }
  function bring(list, move, at, after) {
    if (list.length) ensure(function() { root.run([move ? move : "copy", root.dir].concat(list), function(r) { var n = r.made.map(function(p) { return p.split("/").pop() }); root.settle(n, at); root.pick(r.made); if (after) after() }) })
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
  onPickedChanged: rest()
  function rest() { if (!picked.length && !renaming && !regret.running) listening = false }
  // What was just thrown away can still be called back from the keyboard.
  Timer { id: regret; interval: 8000; onTriggered: root.rest() }
  Timer { id: primed; property bool done: false; interval: 140; onTriggered: done = true }
  // A window that opens takes the keyboard: while this layer held it, the new one came without it.
  Connections { target: ToplevelManager.toplevels; function onObjectInsertedPost(top) { if (root.listening) { root.hush(); hand.to = top; hand.restart() } } }
  Timer { id: hand; property var to: null; interval: 90; onTriggered: { if (to && !ToplevelManager.activeToplevel) to.activate(); to = null } }
  function hush() { regret.stop(); listening = false; renaming = ""; chosen = ({}) }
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
    // The question about two of one name has it meanwhile.
    WlrLayershell.keyboardFocus: !root.listening || root.asked ? WlrKeyboardFocus.None : primed.done ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive

    Item {
      id: field
      anchors.fill: parent; focus: true
      Keys.onPressed: function(e) {
        if (root.renaming) return
        var ctrl = e.modifiers & Qt.ControlModifier, shift = e.modifiers & Qt.ShiftModifier, one = root.picked[0]
        e.accepted = true
        if (e.key === Qt.Key_Escape) root.chosen = ({})
        else if (e.key === Qt.Key_Delete) root.trash(root.picked)
        else if (e.key === Qt.Key_F2 && root.picked.length === 1) root.rename(one.path)
        else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && one) { if (e.modifiers & Qt.AltModifier) root.reveal(root.picked, "props"); else root.open(root.picked) }
        else if (ctrl && e.key === Qt.Key_A) root.pick(root.entries.map(function(x) { return x.path }))
        else if (ctrl && shift && e.key === Qt.Key_C && one) root.copyPath(root.picked)
        else if (ctrl && shift && e.key === Qt.Key_N) root.make("folder", win.width / 2, win.height / 2)
        else if (ctrl && e.key === Qt.Key_D && one) root.duplicate(root.picked)
        else if (ctrl && (e.key === Qt.Key_Y || shift && e.key === Qt.Key_Z)) root.redo()
        else if (ctrl && e.key === Qt.Key_C) root.carry(root.picked, false)
        else if (ctrl && e.key === Qt.Key_X) root.carry(root.picked, true)
        else if (ctrl && e.key === Qt.Key_V) root.paste()
        else if (ctrl && e.key === Qt.Key_Z) root.undo()
        else if ([Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down].indexOf(e.key) >= 0 && one) {
          var from = root.spots[one.path], dx = e.key === Qt.Key_Left ? 1 : e.key === Qt.Key_Right ? -1 : 0, dy = e.key === Qt.Key_Down ? 1 : e.key === Qt.Key_Up ? -1 : 0, best = null, near = 1e9
          root.entries.forEach(function(x) { var s = root.spots[x.path], a = (s[0] - from[0]) * dx + (s[1] - from[1]) * dy, b = Math.abs((s[0] - from[0]) * dy) + Math.abs((s[1] - from[1]) * dx); if (a > 0 && a + b * 3 < near) { near = a + b * 3; best = x.path } })
          if (best) root.pick([best])
        } else if (!ctrl && !(e.modifiers & Qt.AltModifier) && e.text && e.text > " ") {
          // Typing finds by the name.
          typed.text += e.text.toLowerCase(); typed.restart()
          var hit = root.entries.filter(function(x) { return x.name.toLowerCase().indexOf(typed.text) === 0 })[0]
          if (hit) root.pick([hit.path])
        } else e.accepted = false
      }

      Timer { id: typed; property string text: ""; interval: 900; onTriggered: text = "" }

      // ---- the empty part: chooses what the rectangle touches, and takes what is dropped
      Lasso {
        id: ground
        property var had: ({})
        anchors.fill: parent
        onBegan: function(mods) { root.renaming = ""; had = mods & (Qt.ControlModifier | Qt.ShiftModifier) ? root.chosen : ({}); if (root.picked.length && !(mods & Qt.ControlModifier)) root.chosen = ({}) }
        onSwept: function(band) {
          var c = Object.assign({}, had)
          root.entries.forEach(function(e) { var s = root.spotOf(root.spots[e.path]); if (s.x + 18 < band.x + band.width && s.x + root.cell - 18 > band.x && s.y + 8 < band.y + band.height && s.y + 96 > band.y) c[e.path] = true })
          var a = Object.keys(c), b = Object.keys(root.chosen)
          if (a.length !== b.length || a.some(function(k) { return !root.chosen[k] })) root.chosen = c
        }
        onEnded: if (root.picked.length) root.listen()
      }
      DropArea {
        anchors.fill: parent; keys: ["text/uri-list"]
        onDropped: function(d) {
          var at = root.cellAt(d.x, d.y)
          if (d.source && d.source.carried) { root.settle(d.source.carried.map(function(e) { return e.name }), at, d.source.carried.map(function(e) { var a = root.spots[e.path], b = root.spots[d.source.modelData]; return [a[0] - b[0], a[1] - b[1]] })); d.accept(Qt.MoveAction); return }
          root.bring(Dropped.paths(d), d.formats.indexOf("application/x-skerry-files") >= 0 && !(d.modifiers & Qt.ControlModifier) ? "take" : "", at)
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
          readonly property bool here: root.chosen[modelData] === true && !trip
          readonly property bool renamed: root.renaming === modelData
          readonly property var trip: root.flying[modelData] || null
          // To a place of the grid, or to a point of the screen: the trash of the dock.
          readonly property bool sunk: trip !== null && trip.x !== undefined
          readonly property point spot: sunk ? Qt.point(trip.x - root.cell / 2, trip.y - 38) : root.spotOf(trip || root.spots[modelData] || [0, 0])
          readonly property int turn: root.wave ? Math.min(420, index * 26) : 0
          property var carried: null
          x: spot.x; y: spot.y; z: renamed ? 2 : sunk ? 3 : 0; width: root.cell; height: root.tallCell
          Behavior on x { enabled: come.value > 0.98; SequentialAnimation { PauseAnimation { duration: file.turn } NumberAnimation { duration: file.sunk ? Pace.still(360) : root.wave ? Pace.still(420) : Pace.turn; easing.type: file.sunk ? Easing.OutSine : root.wave ? Easing.OutBack : Easing.OutCubic; easing.overshoot: 0.9 } } }
          Behavior on y { enabled: come.value > 0.98; SequentialAnimation { PauseAnimation { duration: file.turn } NumberAnimation { duration: file.sunk ? Pace.still(360) : root.wave ? Pace.still(420) : Pace.turn; easing.type: file.sunk ? Easing.InQuad : root.wave ? Easing.OutBack : Easing.OutCubic; easing.overshoot: 0.9 } } }
          opacity: Math.min(1, come.value * 1.4) * (file.Drag.active || root.lifted && file.here ? 0.35 : 1) * (sunk ? Math.min(1, Math.hypot(spot.x - x, spot.y - y) / 70) : 1); scale: (0.7 + 0.3 * come.value) * squeeze.value * tuck.value
          Spring { id: tuck; target: file.sunk ? 0.28 : file.trip ? 0.35 : 1; kind: Pace.fill }
          Spring { id: come; target: 0; kind: Pace.open; Component.onCompleted: late.start() }
          Timer { id: late; interval: 30 + Math.min(12, file.index) * 30; onTriggered: come.target = 1 }
          Spring { id: squeeze; target: into.containsDrag ? 1.08 : area.pressed ? 0.94 : 1; kind: Pace.press }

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
            Rectangle { x: 14; y: 4; width: parent.width - 28; height: 68; radius: 16; border.width: into.containsDrag ? 2 : 0; border.color: Look.accent; color: file.here || into.containsDrag ? Qt.rgba(1, 1, 1, 0.2) : area.containsMouse ? Qt.rgba(1, 1, 1, 0.1) : "transparent"; Behavior on color { id: tone; ColorAnimation { duration: tone.targetValue && tone.targetValue.a > 0 ? Pace.lit : Pace.unlit } } }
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
            onDropped: function(d) { var l = Dropped.paths(d), ours = d.source !== null || d.formats.indexOf("application/x-skerry-files") >= 0; if (l.length) root.run([ours && !(d.modifiers & Qt.ControlModifier) ? "take" : "copy", file.modelData].concat(l)); d.accept(Qt.CopyAction) }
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

      // ---- what is taking long, and the word of what was just done
      Item {
        id: foot
        readonly property bool long: root.job !== null && slow.over && !root.asked
        readonly property bool up: long || root.word !== ""
        property string said: ""
        property var seen: null
        Connections { target: root; function onWordChanged() { if (root.word) foot.said = root.word } function onJobChanged() { if (root.job) foot.seen = root.job; else slow.over = false } }
        Timer { id: slow; property bool over: false; interval: 500; running: root.job !== null && !root.asked; onTriggered: over = true }
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height - 116 - height + (1 - show.value) * 16; z: 4
        width: long ? 320 : Math.min(360, tale.implicitWidth + 36); height: long ? 76 : 38
        visible: show.value > 0.01; opacity: Math.min(1, show.value * 1.3); scale: 0.94 + 0.06 * show.value
        Spring { id: show; target: foot.up ? 1 : 0; kind: foot.up ? Pace.open : Pace.close }
        Behavior on width { NumberAnimation { duration: Pace.turn; easing.type: Easing.OutCubic } }
        Behavior on height { NumberAnimation { duration: Pace.turn; easing.type: Easing.OutCubic } }
        Rectangle { anchors.fill: parent; radius: 16; color: Look.solid; border.width: 1; border.color: Look.line }
        Label { id: tale; visible: !foot.long; anchors.centerIn: parent; text: foot.said }
        Item {
          visible: foot.long; anchors.fill: parent; clip: true
          readonly property var j: foot.seen || ({ args: [""], at: 0, of: 0, done: 0, all: 0, name: "" })
          readonly property real part: j.all > 300 && j.of / j.all < 65536 ? j.done / j.all : j.of > 0 ? j.at / j.of : 0
          id: going
          Label { x: 16; y: 11; width: parent.width - 60; text: { var k = "desk.busy." + going.j.args[0].replace("take", "copy"), w = Store.t(k); return w === k ? Store.t("desk.busy") : w } font.weight: Font.DemiBold }
          Label { x: 16; y: 31; width: parent.width - 60; text: going.j.name; font.pixelSize: 12; color: Look.dim; elide: Text.ElideMiddle }
          Rectangle { x: 16; y: 57; width: parent.width - 32; height: 4; radius: 2; color: Look.fill; Rectangle { width: parent.width * Math.max(0.02, Math.min(1, going.part)); height: 4; radius: 2; color: Look.accent; Behavior on width { NumberAnimation { duration: Pace.ms(180) } } } }
          Press { anchors.right: parent.right; anchors.rightMargin: 10; y: 11; width: 28; height: 28; radius: 9; activeFocusOnTab: false; onClicked: root.stop(); Glyph { anchors.fill: parent; text: "󰅖"; font.pixelSize: 13; color: Look.dim } }
        }
      }
    }
  }
  DeskClash { shelf: root }
  // The picture of the pointer is being taken, and then carried.
  property bool lifting: false
  property bool lifted: false
}
