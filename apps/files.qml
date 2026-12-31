//@ pragma AppId skerry-files
//@ pragma UseQApplication
import QtQuick
import QtQuick.Controls.Basic as C
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import qs.Commons as Commons
import "Kit"

ShellRoot {
  id: app
  readonly property string home: Quickshell.env("HOME")
  readonly property string bin: home + "/.local/share/skerry"
  readonly property string trashDir: home + "/.local/share/Trash/files"
  Follow {}
  Words { id: strings; directory: Qt.resolvedUrl("i18n") }
  function t(k) { return strings.t(k) }
  // There is somebody to ask about a file only while the assistant is on.
  readonly property bool aide: !!Look.prefs.assistant && Look.prefs.assistant.on === true && (Look.prefs.assistant.hands || []).length > 0

  Renew { keep: ({ tabs: app.tabs, current: app.current }); busy: work.running || app.renaming !== ""; onRestored: function(k) { app.tabs = k.tabs; app.current = k.current } }
  // ---- tabs and places
  property var tabs: [{ path: "/", back: [], ahead: [] }]
  Component.onCompleted: change({ path: Quickshell.env("SKERRY_FOLDER") || home })
  property int current: 0
  readonly property string path: tabs && tabs[current] ? tabs[current].path : "/"
  readonly property bool inTrash: path === trashDir
  function change(patch) { var n = tabs.slice(); n[current] = Object.assign({}, n[current], patch); tabs = n }
  function go(to) {
    if (!to || to === path) return
    var c = tabs[current]
    change({ path: to, back: c.back.concat([c.path]).slice(-60), ahead: [] })
  }
  function goBack() { var c = tabs[current]; if (c.back.length) change({ path: c.back[c.back.length - 1], back: c.back.slice(0, -1), ahead: [c.path].concat(c.ahead) }) }
  function goAhead() { var c = tabs[current]; if (c.ahead.length) change({ path: c.ahead[0], ahead: c.ahead.slice(1), back: c.back.concat([c.path]) }) }
  function goUp() { if (path !== "/") { var from = path; go(path.replace(/\/[^/]+$/, "") || "/"); wanted = from } }
  function openTab(p) { tabs = tabs.concat([{ path: p, back: [], ahead: [] }]); current = tabs.length - 1 }
  function closeTab(i) { if (tabs.length === 1) { Qt.quit(); return } var c = i < current || current === tabs.length - 1 ? Math.max(0, current - 1) : current, rest = tabs.filter(function(_, n) { return n !== i }); if (i <= current) current = Math.min(c, rest.length - 1); tabs = rest }
  function title(p) { return p === home ? t("home") : p === trashDir ? t("trash") : p === "/" ? t("disk") : p.split("/").pop() }
  onPathChanged: { chosen = ({}); anchor = -1; cursor = -1; query = ""; found = []; menu.close() }
  onCurrentChanged: { chosen = ({}); query = "" }

  // ---- what is shown
  property bool grid: true
  property bool hidden: false
  property bool details: false
  property string sort: "name"
  property bool reversed: false
  property string query: ""
  property var found: []
  property string wanted: ""
  property var entries: []
  readonly property var order: ({ compare: function(a, b) { var x = a.toLowerCase(), y = b.toLowerCase(), p = /(\d+)|(\D+)/g, u = x.match(p) || [], v = y.match(p) || []; for (var i = 0; i < Math.min(u.length, v.length); i++) { if (u[i] === v[i]) continue; if (/^\d/.test(u[i]) && /^\d/.test(v[i]) && Number(u[i]) !== Number(v[i])) return Number(u[i]) - Number(v[i]); return u[i].localeCompare(v[i]) } return u.length - v.length } })
  onSortChanged: later.restart()
  onReversedChanged: later.restart()

  FolderListModel {
    id: folder
    folder: "file://" + app.path.split("/").map(encodeURIComponent).join("/")
    showDirsFirst: true; showDotAndDotDot: false; showHidden: app.hidden; caseSensitive: false; showOnlyReadable: false
    sortField: FolderListModel.Unsorted
    onStatusChanged: later.restart()
    onCountChanged: later.restart()
    onDataChanged: later.restart()
    onLayoutChanged: later.restart()
  }
  Timer { id: later; interval: 25; onTriggered: app.read() }
  function read() {
    if (folder.status !== FolderListModel.Ready) return
    var out = []
    for (var i = 0; i < folder.count; i++) {
      var p = folder.get(i, "filePath")
      out.push({ path: p, name: folder.get(i, "fileName"), dir: folder.get(i, "fileIsDir"), size: folder.get(i, "fileSize"), time: folder.get(i, "fileModified").getTime() })
    }
    out.sort(function(a, b) {
      if (a.dir !== b.dir) return a.dir ? -1 : 1
      var ea = kindOf(a), eb = kindOf(b)
      var d = sort === "date" ? b.time - a.time : sort === "size" ? b.size - a.size : sort === "type" ? (ea < eb ? -1 : ea > eb ? 1 : 0) : 0
      return (d || order.compare(a.name, b.name)) * (reversed ? -1 : 1)
    })
    entries = out
    var keep = {}
    for (i = 0; i < out.length; i++) if (chosen[out[i].path] || (made.indexOf(out[i].path) >= 0)) keep[out[i].path] = true
    if (made.length) { made = []; chosen = keep } else chosen = keep
    if (wanted) { for (i = 0; i < shown.length; i++) if (shown[i].path === wanted) { chosen = pick(wanted); cursor = i; Qt.callLater(function() { view.item.positionViewAtIndex(app.cursor, GridView.Contain) }) } wanted = "" }
  }
  readonly property var shown: {
    if (!query) return entries
    var q = query.toLowerCase()
    var here = entries.filter(function(e) { return e.name.toLowerCase().indexOf(q) >= 0 })
    var have = {}
    here.forEach(function(e) { have[e.path] = true })
    return here.concat(found.filter(function(e) { return !have[e.path] }))
  }
  onQueryChanged: { found = []; if (query.length > 1) searching.restart(); else searching.stop() }
  Timer { id: searching; interval: 220; onTriggered: { fd.running = false; fd.asked = app.query; fd.running = true } }
  Process {
    id: fd
    property string asked: ""
    command: ["bash", "-c", "timeout 6 \"$@\" | head -z -n 200 | xargs -0r stat --printf '%F\\t%s\\t%Y\\t%n\\n'", "bash", "fd", "--ignore-case", "--fixed-strings", "--absolute-path", "--print0", "--exclude", "node_modules", "--", asked, app.path]
    stdout: StdioCollector {
      onStreamFinished: if (fd.asked === app.query) app.found = text.split("\n").filter(Boolean).map(function(l) {
        var v = l.split("\t"), p = v.slice(3).join("\t").replace(/\/$/, "")
        return { path: p, name: p.split("/").pop(), dir: v[0] === "directory", size: Number(v[1]), time: Number(v[2]) * 1000 }
      })
    }
  }

  // ---- choosing
  property var chosen: ({})
  property int cursor: -1
  property int anchor: -1
  readonly property var paths: Object.keys(chosen)
  readonly property var single: paths.length === 1 ? shown.filter(function(e) { return e.path === paths[0] })[0] || null : null
  function pick(p) { var c = {}; c[p] = true; return c }
  function choose(i, mods) {
    var e = shown[i]
    if (!e) return
    if (mods & Qt.ShiftModifier && anchor >= 0) { var c = {}; for (var n = Math.min(anchor, i); n <= Math.max(anchor, i); n++) c[shown[n].path] = true; chosen = c }
    else if (mods & Qt.ControlModifier) { var k = Object.assign({}, chosen); if (k[e.path]) delete k[e.path]; else k[e.path] = true; chosen = k; anchor = i }
    else { chosen = pick(e.path); anchor = i }
    cursor = i
  }
  function openAt(i) {
    var e = shown[i]
    if (!e) return
    if (e.dir) go(e.path)
    else if (!inTrash) Quickshell.execDetached(["xdg-open", e.path])
  }

  // ---- doing
  property var undo: []
  property var made: []
  property string word: ""
  property bool bad: false
  function say(text, wrong) { word = text; bad = !!wrong; hush.restart() }
  Timer { id: hush; interval: 4500; onTriggered: app.word = "" }
  Process {
    id: work
    property bool undoing: false
    property var after: null
    stdout: StdioCollector {
      onStreamFinished: {
        var r = { ok: false, error: "?", made: [], undo: [] }
        try { r = JSON.parse(text) } catch (e) {}
        if (!r.ok) app.say(r.error, true)
        else {
          if (r.undo.length && !work.undoing) app.undo = app.undo.concat([r.undo]).slice(-30)
          app.made = r.made
          if (work.after) work.after(r)
        }
        later.restart()
      }
    }
  }
  function run(args, after, undoing) {
    if (work.running) { say("...", true); return }
    work.after = after || null; work.undoing = !!undoing
    work.command = [bin + "/skerry-core", "files"].concat(args); work.running = true
  }
  function takeBack() { if (!undo.length) return; var u = undo[undo.length - 1]; undo = undo.slice(0, -1); run(u, function() { say(t("undone")) }, true) }
  function remove() { if (paths.length && !inTrash) run(["trash"].concat(paths), function() { app.say(app.t("trashed")) }) }
  // For good: it is asked first, and there is no way back.
  property var doomed: []
  function erase(list) { if (inTrash && list.length) doomed = list }
  function erased() { var l = doomed; doomed = []; if (l.length) run(["erase"].concat(l), function() { app.say(app.t("erased")) }) }
  function empty() { erase(entries.map(function(e) { return e.path })) }
  function create(kind) { run([kind, path, kind === "folder" ? t("new.folder") : t("new.file") + ".txt"], function(r) { app.wanted = r.made[0]; app.renameSoon = r.made[0] }) }
  property string renameSoon: ""
  property string renaming: ""
  Timer { running: app.renameSoon !== "" && app.wanted === ""; interval: 120; onTriggered: { app.renaming = app.renameSoon; app.renameSoon = "" } }

  // The clipboard is the desktop's own, so files travel to and from other programs.
  property var cutting: []
  function uri(p) { return "file://" + p.split("/").map(encodeURIComponent).join("/") }
  function carry(cut) {
    if (!paths.length) return
    cutting = cut ? paths : []
    var body = (cut ? "cut" : "copy") + "\n" + paths.map(uri).join("\n")
    Quickshell.execDetached(["bash", "-c", "printf %s \"$1\" | wl-copy --type x-special/gnome-copied-files", "bash", body])
  }
  Process {
    id: taking
    command: ["bash", "-c", "t=$(timeout 2 wl-paste --list-types); case $t in *x-special/gnome-copied-files*) timeout 3 wl-paste --type x-special/gnome-copied-files;; *text/uri-list*) echo copy; timeout 3 wl-paste --type text/uri-list;; esac"]
    stdout: StdioCollector {
      onStreamFinished: {
        var l = text.split(/\r?\n/).filter(Boolean), cut = l[0] === "cut"
        var list = l.slice(1).filter(function(x) { return x.indexOf("file://") === 0 }).map(function(x) { return decodeURIComponent(x.slice(7)) })
        if (list.length) app.run([cut ? "move" : "copy", app.path].concat(list), function() { if (cut) { app.cutting = []; Quickshell.execDetached(["wl-copy", "--clear"]) } })
      }
    }
  }
  function refresh() { folder.folder = "file:///proc/self/fdinfo"; folder.folder = Qt.binding(function() { return app.uri(app.path) }); diskProc.running = true }
  function terminal() { Quickshell.execDetached(["bash", "-c", "cd \"$1\" && exec setsid xdg-terminal-exec", "bash", path]) }

  // ---- words
  function bytes(n) { var u = ["B", "KB", "MB", "GB", "TB"], i = 0; while (n >= 1000 && i < 4) { n /= 1000; i++ } return (i && n < 10 ? n.toFixed(1) : Math.round(n)) + " " + u[i] }
  function when(ms) { return Qt.locale(strings.formats).toString(new Date(ms), "dd/MM/yyyy HH:mm") }
  function kindOf(e) { return e.dir ? t("folder") : e.name.lastIndexOf(".") > 0 ? e.name.split(".").pop().toUpperCase() : t("file") }

  property var disks: []
  Process {
    id: diskProc; running: true
    command: ["bash", "-c", "df -B1 --output=size,avail,target -x tmpfs -x devtmpfs -x efivarfs -x overlay 2>/dev/null | tail -n +2 | awk '$3==\"/\" || $3 ~ /^\\/(run\\/media|mnt|media)\\// {s=$1;a=$2;$1=\"\";$2=\"\";sub(/^ +/,\"\");print s\"\\t\"a\"\\t\"$0}'"]
    stdout: StdioCollector { onStreamFinished: app.disks = text.split("\n").filter(Boolean).map(function(l) { var v = l.split("\t"); return { size: Number(v[0]), free: Number(v[1]), path: v[2] } }) }
  }
  Timer { interval: 15000; running: true; repeat: true; onTriggered: diskProc.running = true }
  property var places: []
  Process {
    running: true
    command: ["bash", "-c", "for d in DESKTOP DOWNLOAD PICTURES DOCUMENTS MUSIC VIDEOS; do p=$(xdg-user-dir $d); [ -d \"$p\" ] && [ \"$p\" != \"$HOME\" ] && printf '%s\\t%s\\n' $d \"$p\"; done; true"]
    stdout: StdioCollector {
      onStreamFinished: {
        var look = { DESKTOP: ["desktop", "󰍹"], DOWNLOAD: ["downloads", "󰁅"], PICTURES: ["pictures", "󰥶"], DOCUMENTS: ["documents", "󰈤"], MUSIC: ["music", "󰽴"], VIDEOS: ["videos", "󰯜"] }
        app.places = [{ name: "home", glyph: "󰚡", path: app.home }].concat(text.split("\n").filter(Boolean).map(function(l) { var v = l.split("\t"); return { name: look[v[0]][0], glyph: look[v[0]][1], path: v[1] } })).concat([{ name: "trash", glyph: "󰩺", path: app.trashDir }])
      }
    }
  }

  FloatingWindow {
    id: win
    title: app.title(app.path)
    implicitWidth: 1080; implicitHeight: 680
    minimumSize: Qt.size(560, 380)
    color: Look.body
    onClosed: Qt.quit()

    component Tool: Press {
      id: tool
      property string glyph: ""
      property string tip: ""
      property bool can: true
      property bool on: false
      width: 34; height: 34; radius: 10; enabled: can; opacity: can ? 1 : 0.35; activeFocusOnTab: false
      base: on ? Look.fillHover : "transparent"
      Glyph { anchors.fill: parent; text: tool.glyph; font.pixelSize: 17 }
      Tip { visible: tool.hovered && tool.tip !== ""; text: tool.tip; y: tool.height + 6; x: (tool.width - width) / 2 }
    }
    component Split: Rectangle { width: 1; height: 20; color: Look.line; anchors.verticalCenter: parent ? parent.verticalCenter : undefined }

    Item {
      id: root
      anchors.fill: parent
      focus: true
      readonly property int columns: app.grid && view.item ? Math.max(1, Math.floor(view.item.width / view.item.cellWidth)) : 1
      function step(d, mods) { var n = Math.max(0, Math.min(app.shown.length - 1, (app.cursor < 0 ? (d > 0 ? -1 : 0) : app.cursor) + d)); app.choose(n, mods & Qt.ShiftModifier); view.item.positionViewAtIndex(n, GridView.Contain) }
      property string typed: ""
      Timer { id: typing; interval: 900; onTriggered: root.typed = "" }
      Keys.onPressed: function(e) { if (quick.open && quick.key(e)) e.accepted = true; else press(e) }
      function press(e) {
        var ctrl = e.modifiers & Qt.ControlModifier, alt = e.modifiers & Qt.AltModifier
        e.accepted = true
        if (alt && e.key === Qt.Key_Left) app.goBack()
        else if (alt && e.key === Qt.Key_Right) app.goAhead()
        else if ((alt && e.key === Qt.Key_Up) || e.key === Qt.Key_Backspace) app.goUp()
        else if (e.key === Qt.Key_Right) step(1, e.modifiers)
        else if (e.key === Qt.Key_Left) step(-1, e.modifiers)
        else if (e.key === Qt.Key_Down) step(root.columns, e.modifiers)
        else if (e.key === Qt.Key_Up) step(-root.columns, e.modifiers)
        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) app.openAt(app.cursor)
        else if (e.key === Qt.Key_Delete) app.remove()
        else if (e.key === Qt.Key_F2) { if (app.single && !app.inTrash) app.renaming = app.single.path }
        else if (e.key === Qt.Key_F5) app.refresh()
        else if (e.key === Qt.Key_Escape) { if (menu.visible) menu.close(); else if (app.query) app.query = ""; else app.chosen = ({}) }
        else if (ctrl && e.key === Qt.Key_A) { var c = {}; app.shown.forEach(function(x) { c[x.path] = true }); app.chosen = c }
        else if (ctrl && e.key === Qt.Key_C) app.carry(false)
        else if (ctrl && e.key === Qt.Key_X) app.carry(true)
        else if (ctrl && e.key === Qt.Key_V) { if (!app.inTrash) taking.running = true }
        else if (ctrl && e.key === Qt.Key_Z) app.takeBack()
        else if (ctrl && e.key === Qt.Key_T) app.openTab(app.path)
        else if (ctrl && e.key === Qt.Key_W) app.closeTab(app.current)
        else if (ctrl && e.key === Qt.Key_F) search.input.forceActiveFocus()
        else if (ctrl && e.key === Qt.Key_L) crumbs.editing = true
        else if (ctrl && e.key === Qt.Key_H) app.hidden = !app.hidden
        else if (ctrl && (e.modifiers & Qt.ShiftModifier) && e.key === Qt.Key_N) app.create("folder")
        // A space in the middle of a name being typed is part of the name.
        else if (e.key === Qt.Key_Space && !ctrl && !alt && typed === "") { menu.close(); if (!e.isAutoRepeat) quick.toggle(app.single || (app.paths.length ? app.shown[app.cursor] : null)) }
        else if (!ctrl && !alt && e.text && e.text >= " ") {
          typed += e.text.toLowerCase(); typing.restart()
          for (var i = 0; i < app.shown.length; i++) if (app.shown[i].name.toLowerCase().indexOf(typed) === 0) { app.choose(i, 0); view.item.positionViewAtIndex(i, GridView.Contain); break }
        } else e.accepted = false
      }

      TopBar { window: win; middle: 26 }

      // tabs
      Rectangle { id: tabMark; readonly property real w: Math.min(200, (root.width - 152) / app.tabs.length); x: 86 + tabAt.value; y: 10; width: tabWide.value; height: 32; radius: 10; color: Look.fillHover; Spring { id: tabAt; target: app.current * (tabMark.w + 4); frequency: 26; damping: 0.76; rest: 0.05 } Spring { id: tabWide; target: tabMark.w; frequency: 26; damping: 0.85; rest: 0.05 } }
      Row {
        id: strip
        x: 86; y: 10; height: 32; spacing: 4
        Repeater {
          model: app.tabs.length
          Press {
            id: tab
            required property int index
            width: Math.min(200, (root.width - 152) / app.tabs.length); height: 32; radius: 10; activeFocusOnTab: false
            opacity: Math.min(1, born.value * 1.5); transform: Translate { y: (1 - born.value) * 14 }
            Spring { id: born; property bool set: false; target: set ? 1 : 0; frequency: 24; damping: 0.7; Component.onCompleted: set = true }
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
            onClicked: function(m) { if (m.button === Qt.MiddleButton) app.closeTab(index); else app.current = index }
            Label { x: 13; width: parent.width - 42; height: parent.height; text: app.tabs[tab.index] ? app.title(app.tabs[tab.index].path) : ""; color: tab.index === app.current ? Look.text : Look.dim }
            Press { visible: tab.hovered || hovered || tab.index === app.current; anchors.right: parent.right; anchors.rightMargin: 5; anchors.verticalCenter: parent.verticalCenter; width: 22; height: 22; radius: 8; activeFocusOnTab: false; onClicked: app.closeTab(tab.index); Glyph { anchors.fill: parent; text: "󰅖"; font.pixelSize: 12; color: Look.dim } }
          }
        }
        Tool { width: 32; height: 32; glyph: "󰐕"; onClicked: app.openTab(app.path) }
      }

      // tools
      Row {
        id: tools
        x: 12; y: strip.y + 38; height: 36; spacing: 3
        Tool { glyph: "󰁍"; tip: app.t("back"); can: (app.tabs[app.current] || { back: [] }).back.length > 0; onClicked: app.goBack() }
        Tool { glyph: "󰁔"; tip: app.t("forward"); can: (app.tabs[app.current] || { ahead: [] }).ahead.length > 0; onClicked: app.goAhead() }
        Tool { glyph: "󰁝"; tip: app.t("up"); can: app.path !== "/"; onClicked: app.goUp() }
        Tool { glyph: "󰑐"; tip: app.t("refresh"); onClicked: app.refresh() }
        Split {}
        Press {
          id: fresh
          width: newWord.width + 54; height: 34; radius: 10; activeFocusOnTab: false; enabled: !app.inTrash; opacity: enabled ? 1 : 0.35
          onClicked: { var p = mapToItem(root, 0, height + 4); menu.show(p.x, p.y, [["󰮝", app.t("new.folder"), function() { app.create("folder") }], ["󰻭", app.t("new.file"), function() { app.create("file") }]]) }
          Glyph { x: 9; width: 17; height: parent.height; text: "󰐕"; font.pixelSize: 16 }
          Label { id: newWord; x: 30; height: parent.height; text: app.t("new") }
          Glyph { anchors.right: parent.right; anchors.rightMargin: 5; width: 14; height: parent.height; text: "󰅀"; font.pixelSize: 13; color: Look.dim }
        }
        Tool { glyph: "󰆐"; tip: app.t("cut"); can: app.paths.length > 0 && !app.inTrash; onClicked: app.carry(true) }
        Tool { glyph: "󰆏"; tip: app.t("copy"); can: app.paths.length > 0; onClicked: app.carry(false) }
        Tool { glyph: "󰆒"; tip: app.t("paste"); can: !app.inTrash; onClicked: taking.running = true }
        Tool { glyph: "󰘎"; tip: app.t("rename"); can: app.paths.length === 1 && !app.inTrash; onClicked: app.renaming = app.paths[0] }
        Tool { visible: !app.inTrash; glyph: "󰩺"; tip: app.t("delete"); can: app.paths.length > 0; onClicked: app.remove() }
        Tool { visible: app.inTrash; glyph: "󰦛"; tip: app.t("restore"); can: app.paths.length > 0; onClicked: app.run(["restore"].concat(app.paths)) }
        Tool { visible: app.inTrash; glyph: "󰩹"; tip: app.t("empty.trash"); can: app.entries.length > 0; onClicked: app.empty() }
        Tool { visible: root.width > 700; glyph: "󰞷"; tip: app.t("terminal"); onClicked: app.terminal() }
        Tool { visible: root.width > 770; glyph: "󰕌"; tip: app.t("undo"); can: app.undo.length > 0; onClicked: app.takeBack() }
      }
      Row {
        id: right
        anchors.right: parent.right; anchors.rightMargin: 12; y: tools.y; height: 36; spacing: 3
        Field {
          id: search
          width: Math.max(120, Math.min(230, root.width - tools.width - 220)); height: 34; icon: "󰍉"; hint: app.t("search"); size: 13
          input.onTextEdited: app.query = text.trim()
          input.Keys.onEscapePressed: { app.query = ""; root.forceActiveFocus() }
          onAccepted: { root.forceActiveFocus(); if (app.shown.length) app.choose(0, 0) }
          Connections { target: app; function onQueryChanged() { if (app.query === "" && search.text !== "") search.text = "" } }
        }
        Tool { glyph: app.grid ? "󰋁" : "󰉹"; tip: app.t("view"); onClicked: app.grid = !app.grid }
        Tool { glyph: "󰋽"; tip: app.t("details"); on: app.details; onClicked: app.details = !app.details }
        Tool {
          glyph: "󰇘"
          onClicked: {
            var p = mapToItem(root, width, height + 4), mark = function(k) { return app.sort === k ? (app.reversed ? "󰁅" : "󰁝") : "" }
            var by = function(k) { return function() { if (app.sort === k) app.reversed = !app.reversed; else { app.sort = k; app.reversed = false } } }
            menu.show(p.x - 210, p.y, [[mark("name"), app.t("sort.name"), by("name")], [mark("date"), app.t("sort.date"), by("date")], [mark("size"), app.t("sort.size"), by("size")], [mark("type"), app.t("sort.type"), by("type")], null, [app.hidden ? "󰄬" : "", app.t("hidden"), function() { app.hidden = !app.hidden }]])
          }
        }
      }

      // where
      Rectangle {
        id: crumbs
        property bool editing: false
        x: 12; y: tools.y + 42; width: parent.width - 24; height: 36; radius: 10; color: Look.fill; clip: true
        onEditingChanged: if (editing) { address.text = app.path; address.forceActiveFocus(); address.selectAll() } else root.forceActiveFocus()
        MouseArea { anchors.fill: parent; onClicked: crumbs.editing = true }
        Glyph { x: 11; width: 18; height: parent.height; text: "󰉖"; font.pixelSize: 16; color: Look.dim }
        Row {
          visible: !crumbs.editing
          x: Math.min(36, crumbs.width - width - 8); height: parent.height
          Repeater {
            model: {
              var p = app.path, base = p === app.home || p.indexOf(app.home + "/") === 0 ? app.home : "/", out = [base]
              p.slice(base.length).split("/").filter(Boolean).forEach(function(s) { out.push((out[out.length - 1] === "/" ? "" : out[out.length - 1]) + "/" + s) })
              return out
            }
            Row {
              id: crumb
              required property string modelData
              required property int index
              height: parent.height
              Glyph { visible: crumb.index > 0; width: 16; height: parent.height; text: "󰅂"; font.pixelSize: 13; color: Look.faint }
              Press { width: name.implicitWidth + 16; height: 28; anchors.verticalCenter: parent.verticalCenter; radius: 8; activeFocusOnTab: false; onClicked: app.go(crumb.modelData); Label { id: name; x: 8; height: parent.height; text: app.title(crumb.modelData); color: crumb.modelData === app.path ? Look.text : Look.dim } }
            }
          }
        }
        TextInput {
          id: address
          visible: crumbs.editing
          x: 38; width: parent.width - 50; height: parent.height; verticalAlignment: TextInput.AlignVCenter; clip: true
          color: Look.text; selectionColor: Look.accent; selectedTextColor: Look.accentText; font.family: Look.font; font.pixelSize: 13
          onAccepted: { app.go(text.trim().replace(/^~/, app.home).replace(/(.)\/+$/, "$1")); crumbs.editing = false }
          Keys.onEscapePressed: crumbs.editing = false
          onActiveFocusChanged: if (!activeFocus) crumbs.editing = false
        }
      }
      Rectangle { x: 0; y: crumbs.y + 46; width: parent.width; height: 1; color: Look.line }

      // sidebar
      Flickable {
        id: side
        property bool noPlaces: false
        property bool noDrives: false
        visible: root.width > 640
        x: 0; y: crumbs.y + 47; width: visible ? 206 : 0; height: foot.y - y
        contentHeight: sideList.height + 16; clip: true; boundsBehavior: Flickable.StopAtBounds
        Rectangle {
          readonly property int at: app.places.findIndex(function(p) { return p.path === app.path })
          x: 8; y: sideList.y + 29 + placeAt.value; width: sideList.width; height: 34; radius: 10; color: Look.fillHover
          opacity: at >= 0 && !side.noPlaces ? 1 : 0
          Behavior on opacity { NumberAnimation { duration: 140 } }
          onAtChanged: if (at >= 0) placeAt.target = at * 35
          Component.onCompleted: if (at >= 0) placeAt.jump(placeAt.target = at * 35)
          Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 3; height: 16; radius: 1.5; color: Look.accent }
          Spring { id: placeAt; frequency: 25; damping: 0.76; rest: 0.05 }
        }
        Column {
          id: sideList
          x: 8; y: 10; width: parent.width - 16; spacing: 1
          Fold { text: app.t("quick"); shut: side.noPlaces; onClicked: side.noPlaces = !side.noPlaces }
          Repeater {
            model: side.noPlaces ? [] : app.places
            Press {
              id: place
              required property var modelData
              width: sideList.width; height: 34; radius: 10; activeFocusOnTab: false
              acceptedButtons: Qt.LeftButton | Qt.MiddleButton
              onClicked: function(m) { if (m.button === Qt.MiddleButton) app.openTab(modelData.path); else app.go(modelData.path) }
              Glyph { x: 9; height: parent.height; width: 20; text: place.modelData.glyph; font.pixelSize: 16; color: app.path === place.modelData.path ? Look.accent : Look.dim }
              Label { x: 40; width: parent.width - 48; height: parent.height; text: app.t(place.modelData.name) }
            }
          }
          Item { width: 1; height: 8 }
          Fold { text: app.t("drives"); shut: side.noDrives; onClicked: side.noDrives = !side.noDrives }
          Repeater {
            model: side.noDrives ? [] : app.disks
            Press {
              id: drive
              required property var modelData
              width: sideList.width; height: 54; radius: 10; activeFocusOnTab: false; base: app.path === modelData.path ? Look.fillHover : Look.fill
              onClicked: app.go(modelData.path)
              Image { x: 8; y: 7; width: 22; height: 22; source: "icons/drive.svg"; sourceSize.width: 64; sourceSize.height: 64 }
              Label { x: 40; y: 7; width: parent.width - 48; text: app.title(drive.modelData.path) }
              Label { x: 40; y: 24; width: parent.width - 48; font.pixelSize: 11; color: Look.dim; text: app.t("free").arg(app.bytes(drive.modelData.free)).arg(app.bytes(drive.modelData.size)) }
              Rectangle { x: 40; y: 43; width: parent.width - 52; height: 4; radius: 2; color: Look.line; Rectangle { height: 4; radius: 2; width: parent.width * (1 - drive.modelData.free / drive.modelData.size); color: drive.modelData.free / drive.modelData.size < 0.08 ? Look.crit : Look.accent } }
            }
          }
        }
      }
      Rectangle { visible: side.visible; x: side.width; y: side.y; width: 1; height: side.height; color: Look.line }

      // the files
      Item {
        id: field
        property bool pending: true
        function call() { if (!pending || !app.shown.length) return; pending = false; come.jump(0); come.running = true }
        function due(n) { return n > 40 || come.value >= 1 ? 1 : Math.max(0, Math.min(1, come.value * 3.2 - n * 0.055)) }
        Spring { id: come; target: 1; frequency: 8; damping: 0.98; rest: 0.002 }
        Connections { target: app; function onPathChanged() { field.pending = true } function onGridChanged() { field.pending = true; Qt.callLater(field.call) } function onShownChanged() { Qt.callLater(field.call) } }
        Component.onCompleted: Qt.callLater(call)
        x: side.width + 1; y: side.y; width: root.width - x - aside.wide; height: foot.y - y
        MouseArea {
          id: ground
          property point from
          property bool pulling: false
          anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton
          onPressed: function(m) { root.forceActiveFocus(); from = Qt.point(m.x, m.y); pulling = false; if (!(m.modifiers & Qt.ControlModifier)) app.chosen = ({}) }
          onPositionChanged: function(m) { if (pressedButtons & Qt.LeftButton) { pulling = true; band.to = Qt.point(m.x, m.y); band.take() } }
          onReleased: pulling = false
          onClicked: function(m) { if (m.button === Qt.RightButton) { var p = mapToItem(root, m.x, m.y); root.groundMenu(p.x, p.y) } }
        }
        Loader { id: view; anchors.fill: parent; anchors.margins: 8; sourceComponent: app.grid ? gridView : listView }
        Rectangle {
          id: band
          property point to
          visible: ground.pulling
          x: Math.min(ground.from.x, to.x); y: Math.min(ground.from.y, to.y); width: Math.abs(to.x - ground.from.x); height: Math.abs(to.y - ground.from.y)
          color: Qt.alpha(Look.accent, 0.18); border.width: 1; border.color: Look.accent; radius: 5
          function take() {
            var v = view.item, c = {}, kids = v.contentItem.children
            for (var i = 0; i < kids.length; i++) {
              var k = kids[i]
              if (!k.modelData) continue
              var p = k.mapToItem(field, 0, 0)
              if (p.x < x + width && p.x + k.width > x && p.y < y + height && p.y + k.height > y) c[k.modelData.path] = true
            }
            app.chosen = c
          }
        }
        Column {
          visible: app.shown.length === 0 && folder.status === FolderListModel.Ready && !fd.running
          anchors.centerIn: parent; spacing: 10
          Image { visible: app.query === ""; anchors.horizontalCenter: parent.horizontalCenter; width: 72; height: 72; opacity: 0.5; source: "icons/folder.svg"; sourceSize.width: 144; sourceSize.height: 144 }
          Label { text: app.query ? app.t("nothing") : app.t("empty"); color: Look.dim }
        }
      }

      // One file, in either view: chosen, opened, dragged out, renamed in place.
      component Fold: Press { id: fold; property alias text: foldName.text; property bool shut: false; width: 190; height: 28; radius: 8; activeFocusOnTab: false; Label { id: foldName; x: 10; height: parent.height; font.pixelSize: 12; color: Look.dim } Glyph { anchors.right: parent.right; anchors.rightMargin: 7; width: 16; height: parent.height; text: "󰅀"; font.pixelSize: 14; color: Look.dim; rotation: fold.shut ? -90 : 0; Behavior on rotation { NumberAnimation { duration: 140 } } } }
      component Entry: Item {
        id: entry
        required property var modelData
        required property int index
        readonly property bool on: app.chosen[modelData.path] === true
        readonly property bool renaming: app.renaming === modelData.path
        property alias name: naming
        property Item face: null
        readonly property real here: field.due(index)
        opacity: (app.cutting.indexOf(modelData.path) >= 0 ? 0.45 : 1) * here
        transform: Translate { y: (1 - entry.here) * 22 }
        Rectangle { anchors.fill: parent; anchors.margins: app.grid ? 4 : 0; radius: 10; color: entry.on ? Qt.alpha(Look.accent, 0.3) : over.containsMouse || drop.containsDrag ? Look.fill : "transparent"; border.width: drop.containsDrag ? 2 : 0; border.color: Look.accent }
        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.CopyAction | Qt.MoveAction
        Drag.proposedAction: Qt.CopyAction
        Drag.onDragFinished: Drag.active = false
        readonly property string load: (entry.on ? app.paths : [modelData.path]).map(app.uri).join("\r\n")
        Drag.mimeData: ({ "text/uri-list": load, "text/plain": load, "application/x-skerry-files": "1" })
        MouseArea {
          id: over
          property point from
          property bool lifted: false
          anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
          onPressed: function(m) { root.forceActiveFocus(); lifted = false; from = Qt.point(m.x, m.y); if (!entry.on || m.modifiers) app.choose(entry.index, m.modifiers); menu.close() }
          onPositionChanged: function(m) { if ((pressedButtons & Qt.LeftButton) && !lifted && !entry.renaming && Math.hypot(m.x - from.x, m.y - from.y) > 10) { lifted = true; entry.grabToImage(function(r) { if (!over.pressed) return; entry.Drag.imageSource = r.url; entry.Drag.active = true }, Qt.size(72, 72 * entry.height / entry.width)) } }
          onClicked: function(m) {
            if (m.button === Qt.MiddleButton) { if (entry.modelData.dir) app.openTab(entry.modelData.path) }
            else if (m.button === Qt.RightButton) { var p = mapToItem(root, m.x, m.y); root.entryMenu(p.x, p.y, entry.index) }
            else if (!m.modifiers) app.choose(entry.index, 0)
          }
          onDoubleClicked: function(m) { if (m.button === Qt.LeftButton) app.openAt(entry.index) }
        }
        DropArea {
          id: drop
          anchors.fill: parent; enabled: entry.modelData.dir && !entry.on && !app.inTrash; keys: ["text/uri-list"]
          onDropped: function(d) { root.land(d, entry.modelData.path) }
        }
        TextInput {
          id: naming
          visible: entry.renaming; z: 2
          color: Look.text; selectionColor: Look.accent; selectedTextColor: Look.accentText; font.family: Look.font; font.pixelSize: 13; clip: true
          horizontalAlignment: app.grid ? TextInput.AlignHCenter : TextInput.AlignLeft; verticalAlignment: TextInput.AlignVCenter
          onVisibleChanged: if (visible) { text = entry.modelData.name; forceActiveFocus(); var dot = entry.modelData.dir ? -1 : text.lastIndexOf("."); if (dot > 0) select(0, dot); else selectAll() }
          onAccepted: { var old = entry.modelData; app.renaming = ""; root.forceActiveFocus(); if (text !== old.name) app.run(["rename", old.path, text], function(r) { app.wanted = r.made[0] }) }
          Keys.onEscapePressed: { app.renaming = ""; root.forceActiveFocus() }
          onActiveFocusChanged: if (!activeFocus && visible) app.renaming = ""
          Rectangle { z: -1; anchors.fill: parent; anchors.margins: -3; radius: 8; color: Commons.Color.background; border.width: 1; border.color: Look.accent }
        }
      }
      function land(d, where) {
        var list = d.urls.map(function(u) { return decodeURIComponent(String(u).replace(/^file:\/\//, "")) }).filter(function(p) { return p.charAt(0) === "/" })
        if (!list.length) return
        // What comes from the desktop or from another window of this program moves, as it does here.
        var own = d.source !== null || d.formats.indexOf("application/x-skerry-files") >= 0
        app.run([own && !(d.modifiers & Qt.ControlModifier) ? "move" : "copy", where].concat(list))
        d.accept(Qt.CopyAction)
      }
      DropArea { x: field.x; y: field.y; width: field.width; height: field.height; z: -1; keys: ["text/uri-list"]; enabled: !app.inTrash; onDropped: function(d) { if (d.source === null) root.land(d, app.path) } }

      Component {
        id: gridView
        GridView {
          cellWidth: Math.floor(width / Math.max(1, Math.floor(width / 128))); cellHeight: 138
          clip: true; boundsBehavior: Flickable.StopAtBounds; cacheBuffer: 400; interactive: false
          model: Steady { objectProp: "path"; list: app.shown }
          C.ScrollBar.vertical: C.ScrollBar { policy: C.ScrollBar.AsNeeded }
          WheelHandler { onWheel: function(w) { var v = view.item; v.contentY = Math.max(0, Math.min(Math.max(0, v.contentHeight - v.height), v.contentY - w.angleDelta.y)) } }
          delegate: Entry {
            id: cell
            width: GridView.view.cellWidth; height: GridView.view.cellHeight
            face: pic
            Icon { id: pic; entry: cell.modelData; home: app.home; anchors.horizontalCenter: parent.horizontalCenter; y: 12; width: 84; height: 80; pixels: 96 }
            Label { visible: !cell.renaming; x: 10; y: 96; width: parent.width - 20; height: 34; text: cell.modelData.name; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignTop; wrapMode: Text.Wrap; maximumLineCount: 2; font.pixelSize: 12 }
            name.x: 10; name.y: 96; name.width: width - 20; name.height: 22
          }
        }
      }
      Component {
        id: listView
        ListView {
          clip: true; boundsBehavior: Flickable.StopAtBounds; interactive: false
          model: Steady { objectProp: "path"; list: app.shown }
          C.ScrollBar.vertical: C.ScrollBar { policy: C.ScrollBar.AsNeeded }
          WheelHandler { onWheel: function(w) { var v = view.item; v.contentY = Math.max(0, Math.min(Math.max(0, v.contentHeight - v.height), v.contentY - w.angleDelta.y)) } }
          delegate: Entry {
            id: line
            width: ListView.view.width; height: 34
            face: mark
            Icon { id: mark; entry: line.modelData; home: app.home; x: 8; anchors.verticalCenter: parent.verticalCenter; width: 22; height: 22; pixels: 32 }
            Label { visible: !line.renaming; x: 40; width: parent.width - 370; height: parent.height; text: app.query ? line.modelData.path.replace(app.path + "/", "") : line.modelData.name; elide: Text.ElideMiddle }
            Label { anchors.right: parent.right; anchors.rightMargin: 180; width: 140; height: parent.height; text: app.when(line.modelData.time); color: Look.dim; font.pixelSize: 12 }
            Label { anchors.right: parent.right; anchors.rightMargin: 90; width: 80; height: parent.height; text: app.kindOf(line.modelData); color: Look.dim; font.pixelSize: 12 }
            Label { anchors.right: parent.right; anchors.rightMargin: 14; width: 70; height: parent.height; horizontalAlignment: Text.AlignRight; text: line.modelData.dir ? "" : app.bytes(line.modelData.size); color: Look.dim; font.pixelSize: 12 }
            name.x: 40; name.y: 6; name.width: width - 380; name.height: 22
          }
        }
      }

      // details
      Item {
        id: aside
        readonly property real wide: Math.max(0, open.value)
        Spring { id: open; target: app.details ? 250 : 0; frequency: 23; damping: 0.88; rest: 0.1 }
        visible: wide > 1
        x: root.width - wide; y: side.y; width: 250; height: foot.y - y
        Rectangle { width: 1; height: parent.height; color: Look.line }
        Column {
          visible: app.single !== null
          x: 18; y: 18; width: parent.width - 36; spacing: 12
          Icon { width: parent.width; height: 150; entry: app.single || { path: "", name: "", dir: false }; home: app.home; pixels: 256 }
          Label { width: parent.width; wrapMode: Text.Wrap; text: app.single ? app.single.name : ""; font.pixelSize: 14; font.weight: Font.DemiBold }
          Repeater {
            model: app.single ? [[app.t("kind"), app.kindOf(app.single)], [app.t("size"), app.single.dir ? "" : app.bytes(app.single.size)], [app.t("modified"), app.when(app.single.time)], [app.t("place"), app.single.path.replace(/\/[^/]+$/, "").replace(app.home, "~") || "/"]].filter(function(r) { return r[1] !== "" }) : []
            Column { id: fact; required property var modelData; width: parent.width; spacing: 2; Label { text: fact.modelData[0]; font.pixelSize: 11; color: Look.dim } Label { width: parent.width; wrapMode: Text.WrapAnywhere; text: fact.modelData[1] } }
          }
        }
        Label { visible: app.single === null; anchors.centerIn: parent; color: Look.faint; text: app.paths.length ? app.t("selected").arg(app.paths.length) : app.t("details") }
      }

      // foot
      Item {
        id: foot
        y: parent.height - 30; width: parent.width; height: 30
        Rectangle { width: parent.width; height: 1; color: Look.line }
        Label { x: 14; height: parent.height; font.pixelSize: 12; color: Look.dim; text: (app.shown.length === 1 ? app.t("item") : app.t("items").arg(app.shown.length)) + (app.paths.length ? "    " + app.t("selected").arg(app.paths.length) : "") }
        Label { anchors.right: parent.right; anchors.rightMargin: 14; width: Math.min(implicitWidth, parent.width / 2); height: parent.height; font.pixelSize: 12; color: app.bad ? Look.warn : Look.dim; text: app.word }
      }

      function faceOf(path) {
        var v = view.item, all = v ? v.contentItem.children : []
        for (var i = 0; i < all.length; i++) { var k = all[i]; if (!k.modelData || k.modelData.path !== path || !k.face) continue; return k.y + k.height > v.contentY && k.y < v.contentY + v.height ? k.face : null }
        return null
      }
      Preview { id: quick; app: app; faceOf: root.faceOf; onPass: function(e) { root.press(e) } }
      // The preview goes along with what is chosen, and away with it.
      Connections { target: app; enabled: quick.open; function onChosenChanged() { Qt.callLater(root.along) } function onPathChanged() { quick.close() } }
      function along() { if (!quick.open) return; if (app.single) quick.follow(app.single); else if (!app.paths.length) quick.close() }

      function groundMenu(x, y) {
        if (app.inTrash) { if (app.entries.length) menu.show(x, y, [["󰒆", app.t("selectAll"), function() { var c = {}; app.shown.forEach(function(e) { c[e.path] = true }); app.chosen = c }], null, ["󰩺", app.t("empty.trash"), app.empty]]); return }
        menu.show(x, y, [["󰮝", app.t("new.folder"), function() { app.create("folder") }], ["󰻭", app.t("new.file"), function() { app.create("file") }], null, ["󰆒", app.t("paste"), function() { taking.running = true }], ["󰒆", app.t("selectAll"), function() { var c = {}; app.shown.forEach(function(e) { c[e.path] = true }); app.chosen = c }], ["󰞷", app.t("terminal"), app.terminal]])
      }
      function entryMenu(x, y, i) {
        var e = app.shown[i], one = app.paths.length === 1, l = []
        if (app.inTrash) { menu.show(x, y, [["󰦛", app.t("restore"), function() { app.run(["restore"].concat(app.paths)) }], null, ["󰩺", app.t("erase"), function() { app.erase(app.paths) }], ["󰩹", app.t("empty.trash"), app.empty]]); return }
        if (one) l.push(["󰏌", app.t("open"), function() { app.openAt(i) }])
        if (one) l.push(["󰈈", app.t("p.look"), function() { quick.toggle(e) }])
        if (one && e.dir) l.push(["󰓩", app.t("openTab"), function() { app.openTab(e.path) }])
        if (l.length) l.push(null)
        l.push(["󰆐", app.t("cut"), function() { app.carry(true) }], ["󰆏", app.t("copy"), function() { app.carry(false) }])
        if (one) l.push(["󰌹", app.t("copyPath"), function() { Quickshell.clipboardText = e.path }], ["󰘎", app.t("rename"), function() { app.renaming = e.path }])
        if (app.aide) l.push(null, ["󰭹", app.t("ask"), function() { Quickshell.execDetached([app.home + "/.local/bin/skerry-ask", "files"].concat(app.paths)) }])
        l.push(null, ["󰩺", app.t("delete"), app.remove])
        menu.show(x, y, l)
      }
      // ---- the question before what cannot be undone
      Rectangle {
        id: asked
        anchors.fill: parent; z: 40; visible: opacity > 0; opacity: app.doomed.length ? 1 : 0; color: Qt.rgba(0, 0, 0, 0.4); Behavior on opacity { NumberAnimation { duration: 140 } }
        onVisibleChanged: if (visible) no.forceActiveFocus(); else root.forceActiveFocus()
        property int n: 0
        Connections { target: app; function onDoomedChanged() { if (app.doomed.length) asked.n = app.doomed.length } }
        MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onClicked: app.doomed = []; onWheel: function(w) { w.accepted = true } }
        Rectangle {
          anchors.centerIn: parent; width: 380; height: words.height + 104; radius: 22; color: Look.solid; border.width: 1; border.color: Look.line; scale: rise.value
          Spring { id: rise; target: app.doomed.length ? 1 : 0.94; frequency: 26; damping: 0.7 }
          MouseArea { anchors.fill: parent }
          Column {
            id: words
            x: 24; y: 24; width: parent.width - 48; spacing: 8
            Label { width: parent.width; wrapMode: Text.WordWrap; font.pixelSize: 16; font.weight: Font.DemiBold; text: asked.n === 1 ? app.t("erase.one") : app.t("erase.many").arg(asked.n) }
            Label { width: parent.width; wrapMode: Text.WordWrap; elide: Text.ElideNone; color: Look.dim; text: app.t("erase.note") }
          }
          Row {
            anchors.right: parent.right; anchors.rightMargin: 20; anchors.bottom: parent.bottom; anchors.bottomMargin: 20; spacing: 8
            Press { id: no; width: noWord.implicitWidth + 32; height: 36; radius: 18; base: Look.fill; onClicked: app.doomed = []; Keys.onEscapePressed: app.doomed = []; Label { id: noWord; anchors.centerIn: parent; text: app.t("cancel"); font.weight: Font.Medium } }
            Press { width: yesWord.implicitWidth + 32; height: 36; radius: 18; base: Look.crit; hover: Qt.darker(Look.crit, 1.1); onClicked: app.erased(); Keys.onEscapePressed: app.doomed = []; Label { id: yesWord; anchors.centerIn: parent; text: app.t("erase"); font.weight: Font.DemiBold; color: "#ffffff" } }
          }
        }
      }
      MouseArea { anchors.fill: parent; visible: menu.visible; acceptedButtons: Qt.AllButtons; onPressed: menu.close() }
      Item {
        id: menu
        property var rows: []
        visible: rows.length > 0
        width: 224; height: list.height + 12
        function show(px, py, r) { rows = r; x = Math.max(8, Math.min(root.width - width - 8, px)); y = Math.max(8, Math.min(root.height - list.implicitHeight - 20, py)); grow.jump(0.92); grow.target = 0.921; grow.target = 1 }
        function close() { rows = [] }
        scale: grow.value; transformOrigin: Item.TopLeft
        Spring { id: grow; target: 1; value: 1; frequency: 34; damping: 0.75 }
        Glass { anchors.fill: parent; radius: 16; tint: Qt.alpha(Qt.lighter(Commons.Color.background, 1.35), 0.98) }
        Column {
          id: list
          x: 6; y: 6; width: parent.width - 12
          Repeater {
            model: menu.rows
            Item {
              id: row
              required property var modelData
              width: list.width; height: modelData ? 34 : 9
              Rectangle { visible: !row.modelData; x: 8; y: 4; width: parent.width - 16; height: 1; color: Look.line }
              Press {
                visible: !!row.modelData; anchors.fill: parent; radius: 10; activeFocusOnTab: false
                onClicked: { var f = row.modelData[2]; menu.close(); f() }
                Glyph { x: 8; width: 20; height: parent.height; text: row.modelData ? row.modelData[0] : ""; font.pixelSize: 15; color: Look.dim }
                Label { x: 38; width: parent.width - 46; height: parent.height; text: row.modelData ? row.modelData[1] : "" }
              }
            }
          }
        }
      }
    }
  }
}
