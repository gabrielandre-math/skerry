//@ pragma AppId skerry-wallpapers
//@ pragma UseQApplication
import QtQuick
import QtQuick.Controls.Basic as C
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.Commons as Commons
import "Kit"

// The wallpapers of each theme, and the library they come from. skerry-wallpapers-engine does the work, one question at a time, and leaves.
ShellRoot {
  id: app
  Words { id: strings; directory: Qt.resolvedUrl("i18n/wallpapers") }
  function t(k) { return strings.t(k) }
  IpcHandler { target: "wallpapers"; function go(to: string): void { app.large = ""; app.place = to; if (app.searching) Qt.callLater(app.write) } }
  signal write()
  Renew { keep: ({ place: app.place }); busy: app.jobs.length > 0 || doing.running || app.renaming !== ""; onRestored: function(k) { app.place = k.place } }
  readonly property string home: Quickshell.env("HOME")
  readonly property string engine: home + "/.local/share/skerry/skerry-wallpapers-engine"
  function url(p) { return p ? "file://" + String(p).split("/").map(encodeURIComponent).join("/") : "" }

  // One question to the engine, or to another program: a line of JSON for each step, and the last one with the answer.
  component Ask: Process {
    id: ask
    property var after: null
    property var step: null
    property string body: ""
    property bool told: false
    property var program: []
    function go(args, then, onStep, text) { after = then || null; step = onStep || null; body = text || ""; told = false; stdinEnabled = body !== ""; command = (program.length ? program : [app.engine]).concat(args); running = true }
    onStarted: if (body !== "") { write(body + "\n"); stdinEnabled = false }
    stdout: SplitParser {
      onRead: function(line) {
        var r
        try { r = JSON.parse(line) } catch (e) { return }
        if (r.ok === undefined) { if (ask.step) ask.step(r) } else { ask.told = true; ask.last = r }
      }
    }
    property var last: null
    onExited: { var r = told ? last : { ok: false, error: "stopped" }, f = after; after = null; if (f) f(r) }
  }

  // ---- places
  property string place: Quickshell.env("SKERRY_THEME") || ""
  readonly property bool searching: place === "search"
  readonly property bool inTheme: place !== "" && place !== "library" && place !== "all" && !searching
  property string current: ""
  property var themes: []
  readonly property var groups: {
    var now = themes.filter(function(x) { return x.id === current }), rest = themes.filter(function(x) { return x.id !== current })
    return [["now", now], ["ours", rest.filter(function(x) { return x.ours })], ["theirs", rest.filter(function(x) { return !x.ours })]].filter(function(g) { return g[1].length })
  }
  function themeName(id) { var x = themes.find(function(y) { return y.id === id }); return x ? x.name : id }
  Process {
    id: asking; running: true; command: [app.engine, "themes"]
    stdout: SplitParser { onRead: function(line) { var r = JSON.parse(line); app.themes = r.themes; var was = app.current; app.current = r.current; if (app.place === "" || (was && app.place === was && was !== r.current)) app.place = r.current } }
  }
  Follow { onChanged: { asking.running = true; app.refresh() } }
  onPlaceChanged: { cursor = -1; renaming = ""; lively = ""; if (place !== "search") { items = []; loaded = false; refresh() } }

  // ---- what is shown
  property var items: []
  property bool loaded: false
  property bool showHidden: false
  property var library: ({ bytes: 0, count: 0 })
  readonly property int hiddenCount: items.filter(function(i) { return i.hidden }).length
  readonly property var shown: searching ? found : items.filter(function(i) { return (!i.hidden || showHidden) && (place !== "all" || i.everywhere) })
  readonly property var byKey: { var m = {}; shown.forEach(function(i) { m[i.key] = i }); return m }
  function refresh() { if (place === "") return; if (listing.running) listing.again = true; else listing.start() }
  Process {
    id: listing
    property bool again: false
    property string asked: ""
    function start() { asked = app.place === "search" || app.place === "all" ? "library" : app.place; command = [app.engine, "list", asked]; running = true }
    stdout: SplitParser {
      onRead: function(line) {
        var r = JSON.parse(line)
        if (!r.items) return
        app.library = { bytes: r.bytes, count: r.count }
        if (app.place === "search" || r.place !== (app.place === "all" ? "library" : app.place)) return
        app.items = r.items; app.loaded = true
        if (app.wanted) { var w = app.shown.findIndex(function(i) { return i.key === app.wanted }); if (w >= 0) { app.cursor = w; app.wanted = ""; Qt.callLater(function() { grid.positionViewAtIndex(app.cursor, GridView.Contain) }) } }
      }
    }
    onExited: if (again) { again = false; Qt.callLater(start) }
  }
  property string wanted: ""
  // The wallpaper changed, here or anywhere else.
  Connections { target: Look; function onPaperChanged() { app.waiting = ""; soon.restart() } }
  Timer { id: soon; interval: 120; onTriggered: app.refresh() }

  // ---- doing
  property var undo: []
  property string word: ""
  property bool bad: false
  property bool undoable: false
  function say(text, wrong, back) { word = text; bad = !!wrong; undoable = !!back; hush.interval = back ? 8000 : 5000; hush.restart() }
  Timer { id: hush; onTriggered: app.word = "" }
  function why(r) { var k = "e." + r.error, x = t(k); return x === k ? t("e.other") : r.error === "net" || r.error === "calm" ? x.arg(t("src." + source)) : x }
  property var pending: []
  Ask { id: doing }
  function run(args, after, undoing) { pending = pending.concat([[args, after, undoing]]); if (!doing.running) next() }
  function next() {
    if (!pending.length) return
    var p = pending[0]; pending = pending.slice(1)
    doing.go(p[0], function(r) {
      if (!r.ok) say(why(r), true)
      else { if (r.undo && r.undo.length && !p[2]) undo = undo.concat([r.undo]).slice(-40); if (p[1]) p[1](r) }
      refresh(); Qt.callLater(next)
    })
  }
  function takeBack() { if (!undo.length) return; var u = undo[undo.length - 1]; undo = undo.slice(0, -1); run(u, function() { say(t("undone")) }, true) }
  property string waiting: ""
  function use(i) { if (!i || i.used) return; waiting = i.key; Quickshell.execDetached([home + "/.local/bin/skerry", "paper", i.path]); patience.restart() }
  Timer { id: patience; interval: 7000; onTriggered: { app.waiting = ""; app.refresh() } }
  function remove(i) {
    if (!i || searching) return
    if (i.hidden) { run(["show", place, i.key]); return }
    var where = inTheme ? place : "library"
    run(["take", where, i.key], function(r) { say(t("did." + r.what).arg(i.name), false, true) })
  }
  property string renaming: ""
  function rename(i, name) { renaming = ""; root.forceActiveFocus(); if (name.trim() && name.trim() !== i.name) { wanted = i.key; run(["name", i.key, name.trim()]) } }
  function move(key, to) {
    var keys = shown.map(function(i) { return i.key }), from = keys.indexOf(key)
    if (from < 0 || from === to) return
    keys.splice(from, 1); keys.splice(to, 0, key)
    var hid = items.filter(function(i) { return keys.indexOf(i.key) < 0 }), all = items
    items = keys.map(function(k) { return byKey[k] }).concat(hid)
    run(["order", place].concat(items.map(function(i) { return i.key })))
  }

  // ---- coming in, one at a time
  property var jobs: []
  property int count: 0
  readonly property string target: inTheme || place === "all" ? place : "library"
  function add(paths, to) { jobs = jobs.concat(paths.map(function(p) { return { id: ++count, file: p, name: p.split("/").pop().replace(/(.)\.[^.]+$/, "$1"), to: to, stage: "queue", done: 0 } })); work() }
  function fetch(r) {
    if (jobs.some(function(j) { return j.found && j.found.key === r.key })) return
    jobs = jobs.concat([{ id: ++count, found: r, name: r.title, to: saveTo === "theme" ? current : saveTo, stage: "queue", done: 0 }]); work()
  }
  Ask { id: making }
  property int working: 0
  function change(id, patch) { jobs = jobs.map(function(j) { return j.id === id ? Object.assign({}, j, patch) : j }) }
  function work() {
    if (making.running || !jobs.length) return
    var j = jobs[0]; working = j.id
    making.go(j.found ? ["download", j.to] : ["import", j.to, j.file], function(r) {
      var gone = !jobs.some(function(x) { return x.id === j.id })
      jobs = jobs.filter(function(x) { return x.id !== j.id }); working = 0
      if (r.ok) {
        undo = undo.concat([r.undo]).slice(-40); wanted = r.key
        if (j.found) app.found = app.found.map(function(f) { return f.key === j.found.key ? Object.assign({}, f, { kept: r.key }) : f })
        say(r.remark ? t("remark." + r.remark) : r.soft ? t("added.soft").arg(j.name) : r.grow > 1.1 ? t("added.small").arg(j.name) : t("added").arg(j.name), r.soft || r.grow > 1.1, true)
        refresh()
      } else if (gone) { say(t("cancelled")); doing.running || run(["sweep"]) }
      else say(j.name + ": " + why(r), true)
      Qt.callLater(work)
    }, function(s) { change(j.id, { stage: s.stage, done: s.done }) }, j.found ? JSON.stringify(j.found) : "")
  }
  function cancel(id) { var on = working === id; jobs = jobs.filter(function(j) { return j.id !== id }); if (on) making.signal(15) }
  function urls(list) { return list.map(function(u) { return String(u) }).filter(function(u) { return u.indexOf("file://") === 0 }).map(function(u) { return decodeURIComponent(u.slice(7).replace(/[?#].*$/, "")) }) }

  // ---- finding more
  property var found: []
  // Asked in words, the assistant looks in all the libraries and keeps what fits. The libraries are still there one by one.
  readonly property bool helped: Services.on
  readonly property bool byWords: source === "assistant"
  property string source: helped ? "assistant" : "commons"
  property int least: 1920
  property string saveTo: "theme"
  property var kin: null
  property string words: ""
  property string asked: ""
  property string trouble: ""
  property var sources: []
  readonly property var origin: sources.find(function(s) { return s.id === source }) || { key: false, ready: true }
  property var looking: null
  Process { id: knowing; running: true; command: [app.engine, "sources"]; stdout: SplitParser { onRead: function(line) { app.sources = JSON.parse(line).sources } } }
  Ask { id: seeking }
  property var due: null
  // The newest question wins: the one on its way is dropped.
  function seek() {
    if (!origin.ready) { found = []; trouble = ""; return }
    if (!kin && !words) return
    var k = kin, args = k ? ["alike", source, String(least), k.place, k.key] : byWords ? ["paper", String(least), words] : ["search", source, String(least), words]
    due = args; trouble = ""; found = []; looking = { stage: byWords ? "think" : "search", done: 0 }; cursor = -1
    if (seeking.running) seeking.signal(15); else Qt.callLater(ask)
  }
  function ask() {
    if (!due) return
    var a = due; due = null
    seeking.program = a[0] === "paper" ? [home + "/.local/share/skerry/skerry-core", "team"] : []
    seeking.go(a, function(r) {
      if (due) { Qt.callLater(ask); return }
      looking = null
      if (!r.ok) { if (r.error !== "stopped") trouble = why(r); return }
      asked = r.words
      if (kin) { words = r.words; seekField.text = r.words }
      found = r.results.map(function(x) { x.key = x.source + ":" + x.id; x.name = x.title; x.found = true; return x })
      if (!found.length) trouble = t(byWords ? "none.as" : "none")
    }, function(s) { looking = s })
  }
  function alike(i) { kin = { place: inTheme ? place : "library", key: i.key, name: i.name, face: i.face }; large = ""; place = "search"; if (byWords) source = "commons"; else seek() }
  onSourceChanged: seek()
  onLeastChanged: seek()

  // ---- the one under the pointer moves, from a small copy made once
  property string lively: ""
  property string film: ""
  property string under: ""
  onUnderChanged: { lively = ""; film = ""; if (under) rest.restart(); else rest.stop() }
  Timer { id: rest; interval: 380; onTriggered: { var i = app.byKey[app.under]; if (!i || app.dragging || !(i.video || i.found)) return; if (moving.running) { retry.restart(); return } moving.key = i.key; moving.go(i.found ? ["net-preview"] : ["preview", i.video], function(r) { if (r.ok && app.under === moving.key) { app.film = r.path; app.lively = moving.key } }, null, i.found ? JSON.stringify(i) : "") } }
  Timer { id: retry; interval: 300; onTriggered: if (app.under) rest.restart() }
  Ask { id: moving; property string key: "" }
  property bool dragging: false

  // ---- words for numbers
  function size(b) { if (!b) return ""; var u = ["B", "KB", "MB", "GB"], n = 0; while (b >= 1000 && n < 3) { b /= 1000; n++ } return Number(b).toLocaleString(Qt.locale(strings.formats), "f", b < 10 && n > 1 ? 1 : 0) + " " + u[n] }
  function clock(s) { s = Math.max(1, Math.round(s)); return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0") }
  function dots(i) { return i.w ? Math.round(i.w) + " × " + Math.round(i.h) : "" }
  function note(i) { return i.soft ? t("soft") : i.grow > 1.1 ? t("small") : "" }

  property int cursor: -1
  readonly property var picked: cursor >= 0 && cursor < shown.length ? shown[cursor] : null
  property string large: ""
  readonly property var big: large ? byKey[large] || null : null

  FloatingWindow {
    id: win
    title: app.t("title")
    implicitWidth: 1120; implicitHeight: 720
    minimumSize: Qt.size(760, 480)
    color: Look.body
    onClosed: Qt.quit()

    component Button: Press {
      id: button
      property string text: ""
      property bool main: false
      width: word.implicitWidth + 28; height: 34; radius: 10; base: main ? Look.accent : Look.fill; hover: main ? Qt.lighter(Look.accent, 1.08) : Look.fillHover; opacity: enabled ? 1 : 0.4
      Label { id: word; anchors.centerIn: parent; text: button.text; color: button.main ? Look.accentText : Look.text; font.weight: button.main ? Font.DemiBold : Font.Normal }
    }
    component Badge: Rectangle {
      id: badge
      property string text: ""
      property color ink: "#ffffff"
      width: said.implicitWidth + 14; height: 21; radius: 7; color: Qt.rgba(0, 0, 0, 0.58)
      Label { id: said; anchors.centerIn: parent; text: badge.text; font.pixelSize: 11; color: badge.ink; font.features: ({ tnum: 1 }) }
    }
    component Head: Label { height: 32; leftPadding: 12; font.pixelSize: 11; color: Look.dim; verticalAlignment: Text.AlignBottom; bottomPadding: 6 }
    component Bar: Rectangle {
      id: bar
      property real done: 0
      height: 4; radius: 2; color: Look.fillHover
      Rectangle { height: parent.height; radius: 2; color: Look.accent; width: parent.width * run.value; Spring { id: run; target: Math.max(0.02, bar.done); frequency: 14; damping: 1 } }
    }
    component Picture: ClippingRectangle {
      id: pic
      property string file: ""
      property int stamp: 0
      property int pixels: 420
      color: Look.fill
      Image { id: im; anchors.fill: parent; source: pic.file ? app.url(pic.file) + "?" + pic.stamp : ""; asynchronous: true; cache: false; fillMode: Image.PreserveAspectCrop; sourceSize.height: pic.pixels; opacity: status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 160 } } }
    }

    Item {
      id: root
      anchors.fill: parent
      focus: true
      TopBar { window: win; middle: 22 }
      function step(d) { if (!app.shown.length) return; app.cursor = Math.max(0, Math.min(app.shown.length - 1, app.cursor < 0 ? 0 : app.cursor + d)); grid.positionViewAtIndex(app.cursor, GridView.Contain); if (app.large) app.large = app.shown[app.cursor].key }
      Keys.onPressed: function(e) {
        var ctrl = e.modifiers & Qt.ControlModifier
        e.accepted = true
        if (picker.open || where.item) { if (e.key === Qt.Key_Escape) { picker.close(); app.whereOf = "" } else if (picker.open && (e.key === Qt.Key_Return || e.key === Qt.Key_Enter)) picker.take(); else e.accepted = false; return }
        if (e.key === Qt.Key_Escape) { if (menu.visible) menu.close(); else if (app.large) app.large = ""; else if (app.cursor >= 0) app.cursor = -1; else if (!app.jobs.length) Qt.quit() }
        else if (e.key === Qt.Key_Right) step(1)
        else if (e.key === Qt.Key_Left) step(-1)
        else if (e.key === Qt.Key_Down) step(grid.columns)
        else if (e.key === Qt.Key_Up) step(-grid.columns)
        else if (e.key === Qt.Key_Space && app.picked) app.large = app.large ? "" : app.picked.key
        else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && app.picked) { if (app.picked.found) app.fetch(app.picked); else app.use(app.picked) }
        else if (e.key === Qt.Key_Delete) app.remove(app.picked)
        else if (e.key === Qt.Key_F2 && app.picked && app.picked.key.indexOf("a:") === 0) app.renaming = app.picked.key
        else if (ctrl && e.key === Qt.Key_Z) app.takeBack()
        else if (ctrl && e.key === Qt.Key_O) picker.show()
        else if (ctrl && e.key === Qt.Key_F) { app.place = "search"; seekField.input.forceActiveFocus() }
        else e.accepted = false
      }

      // ---- side
      Mark { x: 22; y: 50; width: 24 }
      Label { x: 58; y: 46; height: 32; text: app.t("title"); font.pixelSize: 16; font.weight: Font.DemiBold }
      Flickable {
        id: side
        x: 0; y: 98; width: 230; height: parent.height - y; clip: true; contentHeight: menuList.height + 16; boundsBehavior: Flickable.StopAtBounds
        C.ScrollBar.vertical: C.ScrollBar { policy: C.ScrollBar.AsNeeded }
        component Entry: Press {
          id: entry
          property string to: ""
          property string word: ""
          property string more: ""
          property string glyph: ""
          property var tones: null
          x: 12; width: 206; height: 38; radius: 11; activeFocusOnTab: false
          base: app.place === to ? Look.fillHover : "transparent"
          onClicked: { app.place = to; root.forceActiveFocus() }
          Rectangle { visible: app.place === entry.to; anchors.verticalCenter: parent.verticalCenter; width: 3; height: 18; radius: 1.5; color: Look.accent }
          Glyph { visible: entry.glyph !== ""; x: 13; width: 18; height: parent.height; text: entry.glyph; font.pixelSize: 16; color: app.place === entry.to ? Look.accent : Look.dim }
          // The colours of the theme: its page and its accent.
          Rectangle { visible: entry.tones !== null; x: 14; anchors.verticalCenter: parent.verticalCenter; width: 16; height: 16; radius: 8; color: entry.tones ? entry.tones[0] : "transparent"; border.width: 1; border.color: Look.line; Rectangle { anchors.centerIn: parent; width: 8; height: 8; radius: 4; color: entry.tones ? entry.tones[1] : "transparent" } }
          Label { x: 42; width: parent.width - x - 12 - (extra.visible ? extra.width + 6 : 0); height: parent.height; text: entry.word }
          Label { id: extra; visible: text !== ""; anchors.right: parent.right; anchors.rightMargin: 12; height: parent.height; text: entry.more; font.pixelSize: 11; color: Look.dim }
        }
        Column {
          id: menuList
          width: parent.width; spacing: 2
          Entry { to: "library"; word: app.t("library"); glyph: "󰉏"; more: app.library.count || "" }
          Entry { to: "all"; word: app.t("everywhere"); glyph: "󰌨" }
          Entry { to: "search"; word: app.t("find"); glyph: "󰍉" }
          Repeater {
            model: app.groups
            Column {
              id: group
              required property var modelData
              width: menuList.width; spacing: 2
              Head { x: 12; text: app.t("group." + group.modelData[0]) }
              Repeater { model: group.modelData[1]; Entry { required property var modelData; to: modelData.id; word: modelData.name; tones: [modelData.back, modelData.accent] } }
            }
          }
        }
      }
      Rectangle { x: 230; width: 1; height: parent.height; color: Look.line }

      // ---- top
      Item {
        id: top
        x: 252; y: 18; width: parent.width - x - 20; height: app.searching ? (app.kin ? 126 : 84) : 34
        Label { visible: !app.searching; width: parent.width - buttons.width - 16; height: 34; text: app.place === "library" ? app.t("library") : app.place === "all" ? app.t("everywhere") : app.themeName(app.place); font.family: Look.display; font.pixelSize: 20 }
        Row {
          id: buttons
          visible: !app.searching; anchors.right: parent.right; spacing: 8
          Button { text: app.t("find.like"); visible: app.shown.length > 0; onClicked: { var i = app.picked || app.shown.find(function(x) { return x.used }) || app.shown[0]; app.alike(i) } }
          Button { text: app.t("add"); main: true; onClicked: picker.show() }
        }
        Field {
          id: seekField
          visible: app.searching; width: parent.width - go.width - 8; height: 36; icon: "󰍉"; hint: app.t(app.byWords ? "find.hint.as" : "find.hint")
          Connections { target: app; function onWrite() { seekField.input.forceActiveFocus() } }
          onAccepted: { if (text.trim() === "") return; app.kin = null; app.words = text.trim(); app.seek(); root.forceActiveFocus() }
          input.Keys.onEscapePressed: root.forceActiveFocus()
        }
        Button { id: go; visible: app.searching; anchors.right: parent.right; height: 36; text: app.t("search"); main: true; onClicked: seekField.accepted() }
        Row {
          visible: app.searching; y: 46; spacing: 10
          Segments { cell: 28; size: 12; pad: 22; options: (app.helped ? [["assistant", Services.name]] : []).concat(app.sources.map(function(s) { return [s.id, app.t("src." + s.id)] })); value: app.source; onChosen: function(to) { app.source = to } }
          Segments { cell: 28; size: 12; pad: 22; options: [[1920, app.t("least.any")], [2560, "2K"], [3800, "4K"]]; value: app.least; onChosen: function(to) { app.least = to } }
        }
        Row {
          visible: app.searching && app.kin !== null; y: 92; height: 34; spacing: 10
          Picture { width: 54; height: 32; radius: 7; pixels: 64; file: app.kin ? app.kin.face : "" }
          Label { height: 32; text: app.kin ? app.t("kin").arg(app.kin.name) : ""; color: Look.dim }
          Press { width: 28; height: 28; y: 2; radius: 8; onClicked: { app.kin = null; seekField.input.forceActiveFocus() } Glyph { anchors.fill: parent; text: "󰅖"; font.pixelSize: 13; color: Look.dim } }
        }
      }

      // ---- the wallpapers
      GridView {
        id: grid
        readonly property int columns: Math.max(2, Math.floor(width / 236))
        x: 245; y: top.y + top.height + 10; width: parent.width - x - 12; height: works.y - y; clip: true
        cellWidth: Math.floor((width - 2) / columns); cellHeight: Math.round((cellWidth - 14) * 9 / 16) + 60
        boundsBehavior: Flickable.StopAtBounds; cacheBuffer: 200
        C.ScrollBar.vertical: C.ScrollBar { policy: C.ScrollBar.AsNeeded }
        model: ScriptModel { values: app.shown.map(function(i) { return i.key }) }
        displaced: Transition { NumberAnimation { properties: "x,y"; duration: 220; easing.type: Easing.OutCubic } NumberAnimation { property: "opacity"; to: 1; duration: 120 } }
        move: Transition { NumberAnimation { properties: "x,y"; duration: 220; easing.type: Easing.OutCubic } NumberAnimation { property: "opacity"; to: 1; duration: 120 } }
        add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 180 } }
        MouseArea { anchors.fill: parent; z: -1; onClicked: { app.cursor = -1; app.renaming = ""; root.forceActiveFocus() } }
        delegate: Item {
          id: tile
          required property string modelData
          required property int index
          readonly property var it: app.byKey[modelData] || ({ name: "", key: "", face: "" })
          readonly property bool here: app.cursor === index
          readonly property var job: it.found ? app.jobs.find(function(j) { return j.found && j.found.key === tile.modelData }) || null : null
          width: grid.cellWidth; height: grid.cellHeight
          z: lifting ? 5 : 0
          property bool lifting: false
          property point off: Qt.point(0, 0)
          Item {
            id: card
            x: 7 + tile.off.x; y: 7 + tile.off.y; width: parent.width - 14; height: parent.height - 14
            scale: squeeze.value; opacity: tile.it.hidden ? 0.45 : tile.lifting ? 0.9 : 1
            Spring { id: squeeze; target: tile.lifting ? 1.04 : area.pressed ? 0.97 : 1; frequency: 34; damping: 0.6 }
            Picture { id: pic; width: parent.width; height: Math.round(width * 9 / 16); radius: 12; file: tile.it.face || ""; stamp: tile.it.stamp || 0 }
            Loader { anchors.fill: pic; active: app.lively === tile.modelData; sourceComponent: ClippingRectangle { radius: 12; color: "transparent"; AnimatedImage { anchors.fill: parent; cache: false; fillMode: Image.PreserveAspectCrop; source: app.url(app.film) } } }
            Rectangle { anchors.fill: pic; anchors.margins: -3; radius: 15; color: "transparent"; border.width: 2; border.color: tile.it.used ? Look.accent : tile.here ? Look.dim : "transparent" }
            Badge { visible: !!tile.it.length; x: pic.width - width - 7; y: pic.height - height - 7; text: app.clock(tile.it.length || 0) }
            Badge { visible: !!tile.it.used || app.waiting === tile.modelData; x: 7; y: 7; text: tile.it.used ? app.t("used") : app.t("using"); color: tile.it.used ? Look.accent : Qt.rgba(0, 0, 0, 0.58); ink: tile.it.used ? Look.accentText : "#ffffff" }
            Badge { visible: !!tile.it.found && !!tile.it.kept; x: 7; y: 7; text: app.t("kept") }
            Bar { visible: tile.job !== null; x: 10; y: pic.height - 12; width: pic.width - 20 - (tile.it.length ? 52 : 0); done: tile.job ? tile.job.done / 100 : 0 }
            Label { visible: app.renaming !== tile.modelData; x: 3; y: pic.height + 7; width: parent.width - 34; text: tile.it.name; font.weight: tile.here || tile.it.used ? Font.DemiBold : Font.Normal }
            Label {
              x: 3; y: pic.height + 25; width: parent.width - 34; font.pixelSize: 11
              readonly property string alert: app.note(tile.it)
              color: alert ? Look.warn : Look.dim
              text: tile.job ? app.t("stage." + tile.job.stage) : tile.it.note && !alert ? tile.it.note : [alert || app.dots(tile.it), tile.it.found ? tile.it.license : alert ? app.dots(tile.it) : app.size(tile.it.bytes)].filter(Boolean).join(", ")
            }
          }
          MouseArea {
            id: area
            anchors.fill: parent; anchors.margins: 4
            hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; preventStealing: app.inTheme
            property point from
            property bool moved: false
            onEntered: app.under = tile.modelData
            onExited: if (app.under === tile.modelData) app.under = ""
            onPressed: function(m) { from = Qt.point(m.x, m.y); moved = false; if (app.renaming !== tile.modelData) { app.renaming = ""; root.forceActiveFocus() } }
            onPositionChanged: function(m) {
              if (!pressed || !(m.buttons & Qt.LeftButton) || !app.inTheme || app.renaming) return
              if (!moved && Math.hypot(m.x - from.x, m.y - from.y) < 12) return
              moved = true; tile.lifting = true; app.dragging = true; app.lively = ""
              tile.off = Qt.point(m.x - from.x, m.y - from.y)
              var p = mapToItem(grid, m.x, m.y)
              if (p.y < 40) grid.contentY = Math.max(0, grid.contentY - 9); else if (p.y > grid.height - 40) grid.contentY = Math.max(0, Math.min(grid.contentHeight - grid.height, grid.contentY + 9))
            }
            onReleased: function(m) {
              if (!moved) return
              var p = mapToItem(grid.contentItem, m.x, m.y), to = Math.floor(p.y / grid.cellHeight) * grid.columns + Math.max(0, Math.min(grid.columns - 1, Math.floor(p.x / grid.cellWidth)))
              tile.lifting = false; tile.off = Qt.point(0, 0); app.dragging = false
              app.move(tile.modelData, Math.max(0, Math.min(app.shown.length - 1, to)))
            }
            onCanceled: { tile.lifting = false; tile.off = Qt.point(0, 0); app.dragging = false }
            onClicked: function(m) {
              if (moved) return
              app.cursor = tile.index
              if (m.button === Qt.RightButton) { var p = mapToItem(root, m.x, m.y); root.tileMenu(p.x, p.y, tile.it) }
              else if (tile.it.found) app.large = tile.modelData
              else if (!tile.it.hidden) app.use(tile.it)
            }
          }
          Press { x: tile.width - 38; y: 7 + pic.height + 8; width: 30; height: 30; radius: 9; activeFocusOnTab: false; onClicked: { app.cursor = tile.index; var p = mapToItem(root, 0, height + 2); root.tileMenu(p.x - 200, p.y, tile.it) } Glyph { anchors.fill: parent; text: "󰇙"; font.pixelSize: 16; color: Look.dim } }
          Loader {
            active: app.renaming === tile.modelData
            x: 5; y: 7 + pic.height + 2; width: tile.width - 44; height: 28
            onLoaded: { item.text = tile.it.name; Qt.callLater(function() { if (!item) return; item.input.forceActiveFocus(); item.input.selectAll() }) }
            sourceComponent: Field { id: edit; size: 13; onAccepted: app.rename(tile.it, text); input.Keys.onEscapePressed: { app.renaming = ""; root.forceActiveFocus() } }
          }
        }
      }

      // ---- nothing here yet
      Column {
        visible: !app.shown.length && !(app.searching && !app.origin.ready) && (app.searching || app.loaded)
        anchors.horizontalCenter: grid.horizontalCenter; y: grid.y + Math.max(20, (grid.height - height) / 2 - 20); width: Math.min(460, grid.width - 40); spacing: 10
        Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; font.family: Look.display; font.pixelSize: 19; text: !app.searching ? app.t(app.hiddenCount ? "empty.hidden" : app.place === "all" ? "empty.every" : "empty") : app.looking ? app.t("stage." + app.looking.stage) : app.trouble ? app.t("find.none") : app.t(app.byWords ? "find.start.as" : "find.start") }
        Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; color: Look.dim; lineHeight: 1.25; text: !app.searching ? app.t(app.hiddenCount ? "empty.hidden.note" : app.place === "all" ? "empty.every.note" : "empty.note") : app.looking ? "" : app.trouble || app.t(app.byWords ? "find.start.note.as" : "find.start.note"); visible: text !== "" }
        Bar { visible: app.searching && app.looking !== null; width: 260; anchors.horizontalCenter: parent.horizontalCenter; done: app.looking ? app.looking.done / 100 : 0 }
        Row {
          visible: !app.searching; anchors.horizontalCenter: parent.horizontalCenter; spacing: 8; topPadding: 8
          Button { visible: app.hiddenCount > 0; text: app.t("show.hidden").arg(app.hiddenCount); onClicked: app.showHidden = true }
          Button { text: app.t("add.pick"); main: true; onClicked: picker.show() }
          Button { text: app.t("find"); onClicked: { app.place = "search"; seekField.input.forceActiveFocus() } }
        }
        Row {
          visible: app.searching && !app.looking && !app.trouble && !app.words; anchors.horizontalCenter: parent.horizontalCenter; spacing: 8; topPadding: 8
          Repeater { model: app.byWords ? ["ex.as.1", "ex.as.2", "ex.as.3"] : ["ex.1", "ex.2", "ex.3", "ex.4"]; Button { required property string modelData; text: app.t(modelData); onClicked: { app.kin = null; seekField.text = text; app.words = text; app.seek() } } }
        }
      }
      // ---- a source that asks for the user's own key
      Column {
        visible: app.searching && !app.origin.ready
        anchors.horizontalCenter: grid.horizontalCenter; y: grid.y + 50; width: Math.min(480, grid.width - 40); spacing: 12
        Label { width: parent.width; wrapMode: Text.Wrap; font.family: Look.display; font.pixelSize: 19; text: app.t("key.head").arg(app.t("src." + app.source)) }
        Label { width: parent.width; wrapMode: Text.Wrap; color: Look.dim; lineHeight: 1.25; text: app.t("key.note").arg(app.t("src." + app.source)) }
        Row {
          width: parent.width; spacing: 8
          Field { id: keyField; width: parent.width - keep.width - 8; height: 36; hint: app.t("key.hint"); input.echoMode: TextInput.Password; onAccepted: keep.clicked({}) }
          Button { id: keep; height: 36; main: true; enabled: keyField.text.trim() !== "" && !keying.running; text: app.t("key.save"); onClicked: { var k = keyField.text.trim(); keyField.text = ""; keying.go(["key", app.source], function(r) { if (!r.ok) { app.say(app.why(r), true); return } knowing.running = true; later.restart() }, null, k) } }
          Ask { id: keying }
          Timer { id: later; interval: 300; onTriggered: app.seek() }
        }
        Button { text: app.t("key.open").arg(app.t("src." + app.source)); onClicked: Quickshell.execDetached(["xdg-open", app.source === "pexels" ? "https://www.pexels.com/api/" : "https://pixabay.com/api/docs/"]) }
      }

      // ---- what is being prepared
      Column {
        id: works
        x: 231; width: parent.width - x; anchors.bottom: foot.top
        Repeater {
          model: app.jobs.slice(0, 3)
          Item {
            id: job
            required property var modelData
            width: works.width; height: 40
            Rectangle { width: parent.width; height: 1; color: Look.line }
            Label { x: 21; width: parent.width * 0.42; height: parent.height; text: job.modelData.name }
            Label { x: parent.width * 0.46; width: 170; height: parent.height; font.pixelSize: 12; color: Look.dim; text: app.t("stage." + job.modelData.stage) + (job.modelData.done ? " " + job.modelData.done + "%" : "") }
            Bar { x: parent.width * 0.46 + 170; width: parent.width - x - 56; anchors.verticalCenter: parent.verticalCenter; done: job.modelData.done / 100 }
            Press { id: stop; anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; width: 28; height: 28; radius: 8; activeFocusOnTab: false; onClicked: app.cancel(job.modelData.id); Glyph { anchors.fill: parent; text: "󰅖"; font.pixelSize: 13; color: Look.dim } Tip { visible: stop.hovered; text: app.t("cancel"); y: -height - 6 } }
          }
        }
        Label { visible: app.jobs.length > 3; x: 21; height: 26; font.pixelSize: 12; color: Look.dim; text: app.t("more").arg(app.jobs.length - 3) }
      }

      // ---- foot
      Item {
        id: foot
        x: 231; y: parent.height - 46; width: parent.width - x; height: 46
        Rectangle { width: parent.width; height: 1; color: Look.line }
        Row {
          x: 21; height: parent.height; spacing: 10
          Label { visible: app.word === ""; height: parent.height; font.pixelSize: 12; color: Look.dim; text: !app.searching && !app.shown.length ? "" : app.searching ? (app.found.length ? app.t("found").arg(app.found.length) : "") : (app.shown.length === 1 ? app.t("one") : app.t("many").arg(app.shown.length)) + (app.place !== "library" || !app.library.bytes ? "" : app.t("disk").arg(app.size(app.library.bytes))) }
          Label { visible: app.word !== ""; height: parent.height; width: Math.min(implicitWidth, foot.width - right.width - 130 - (hidden.visible ? hidden.width + 10 : 0)); font.pixelSize: 12; color: app.bad ? Look.warn : Look.text; text: app.word }
          Press { visible: app.word !== "" && app.undoable && app.undo.length > 0; width: undoWord.implicitWidth + 16; height: 28; radius: 8; anchors.verticalCenter: parent.verticalCenter; activeFocusOnTab: false; onClicked: { app.word = ""; app.takeBack() } Label { id: undoWord; anchors.centerIn: parent; font.pixelSize: 12; color: Look.accent; text: app.t("undo") } }
          Press { id: hidden; visible: !app.searching && app.hiddenCount > 0; width: hid.implicitWidth + 16; height: 28; radius: 8; anchors.verticalCenter: parent.verticalCenter; activeFocusOnTab: false; onClicked: app.showHidden = !app.showHidden; Label { id: hid; anchors.centerIn: parent; font.pixelSize: 12; color: Look.accent; text: app.showHidden ? app.t("hide.hidden") : app.t("show.hidden").arg(app.hiddenCount) } }
        }
        Row {
          id: right
          anchors.right: parent.right; anchors.rightMargin: 14; height: parent.height; spacing: 10
          Label { height: parent.height; font.pixelSize: 12; color: Look.dim; text: app.searching ? app.t("save.in") : app.t("rotate"); visible: win.width > 900 }
          Segments { visible: !app.searching; anchors.verticalCenter: parent.verticalCenter; cell: 24; size: 11; pad: 18; options: [[0, app.t("never")], [10, "10 min"], [30, "30 min"], [60, "1 h"], [180, "3 h"]]; value: Number(Look.prefs.rotate); onChosen: function(to) { Look.choose("rotate", Number(to)) } }
          Segments { visible: app.searching; anchors.verticalCenter: parent.verticalCenter; cell: 24; size: 11; pad: 18; options: [["theme", app.themeName(app.current)], ["all", app.t("save.all")], ["library", app.t("save.library")]]; value: app.saveTo; onChosen: function(to) { app.saveTo = to } }
        }
      }

      // ---- files dropped from anywhere
      DropArea {
        id: drop
        anchors.fill: parent; keys: ["text/uri-list"]; enabled: !picker.open
        onDropped: function(d) { var l = app.urls(d.urls.length ? d.urls : (d.getDataAsString("text/uri-list") || d.text).split(/\r?\n/)); if (l.length) { d.accept(Qt.CopyAction); if (app.searching) app.place = app.current; app.add(l, app.target) } }
        Rectangle {
          visible: drop.containsDrag; x: 240; y: 10; width: parent.width - 250; height: parent.height - 20; radius: 18; color: Qt.alpha(Look.solid, 0.92); border.width: 2; border.color: Look.accent
          Label { anchors.centerIn: parent; font.family: Look.display; font.pixelSize: 19; text: app.t("drop").arg(app.inTheme ? app.themeName(app.place) : app.t(app.place === "all" ? "everywhere" : "library")) }
        }
      }

      // ---- one of them, large
      Rectangle {
        id: stage
        readonly property var it: app.big || ({ name: "" })
        visible: app.big !== null
        anchors.fill: parent; color: Look.solid
        MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onWheel: function(w) { root.step(w.angleDelta.y < 0 ? 1 : -1) } }
        TopBar { window: win; middle: 22 }
        Item {
          id: screenOf
          x: 20; y: 44; width: parent.width - 40; height: parent.height - y - sheet.height
          Image { id: still; anchors.fill: parent; asynchronous: true; cache: false; fillMode: Image.PreserveAspectFit; sourceSize.width: 1920; source: app.big ? app.url(app.big.face) : "" }
          Loader { anchors.fill: parent; active: app.big !== null && !!app.big.video && !app.big.found; source: "Cinema.qml"; onLoaded: item.file = Qt.binding(function() { return app.big ? app.big.video || "" : "" }) }
          Loader { anchors.fill: parent; active: app.big !== null && !!app.big.found && app.lively === app.large; sourceComponent: AnimatedImage { cache: false; fillMode: Image.PreserveAspectFit; source: app.url(app.film) } }
          Timer { running: app.big !== null && !!app.big.found && app.lively !== app.large; interval: 60; onTriggered: { app.under = ""; app.under = app.large } }
        }
        Item {
          id: sheet
          width: parent.width; height: 96; anchors.bottom: parent.bottom
          Column {
            x: 24; anchors.verticalCenter: parent.verticalCenter; width: parent.width - acts.width - 64; spacing: 4
            Label { width: parent.width; text: stage.it.name; font.pixelSize: 16; font.weight: Font.DemiBold }
            Label { width: parent.width; font.pixelSize: 12; color: Look.dim; text: [app.dots(stage.it), stage.it.fps ? app.t("fps").arg(Math.round(stage.it.fps)) : "", stage.it.length ? app.clock(stage.it.length) : "", app.size(stage.it.bytes), stage.it.faded ? app.t("faded") : stage.it.seam && stage.it.seam <= 2 ? app.t("closes") : ""].filter(Boolean).join(", ") }
            Label { width: parent.width; font.pixelSize: 12; color: stage.it.found && stage.it.grow <= 1.1 ? Look.dim : app.note(stage.it) ? Look.warn : Look.dim; visible: text !== ""; text: stage.it.found && stage.it.grow <= 1.1 ? app.t("preview") : stage.it.soft ? app.t("soft.long") : stage.it.grow > 1.1 ? app.t("small.long").arg(Number(stage.it.grow).toLocaleString(Qt.locale(strings.formats), "f", 1)) : "" }
            Label {
              id: credit
              readonly property var o: stage.it.found ? stage.it : stage.it.origin || null
              visible: text !== ""; width: parent.width; font.pixelSize: 12; color: Look.dim
              text: !o ? "" : o.work ? app.t("credit.short").arg(o.author).arg(o.license) : o.license ? app.t("credit").arg(o.author || app.t("nobody")).arg(app.t("src." + o.source)).arg(o.license) : app.t("own")
            }
          }
          Row {
            id: acts
            anchors.right: parent.right; anchors.rightMargin: 20; anchors.verticalCenter: parent.verticalCenter; spacing: 8
            Button { visible: !!(credit.o && credit.o.page); text: app.t("page"); onClicked: if (/^https:\/\//.test(credit.o.page)) Quickshell.execDetached(["xdg-open", credit.o.page]) }
            Button { visible: !stage.it.found; text: app.t("like"); onClicked: app.alike(stage.it) }
            Button { visible: !stage.it.found; main: true; enabled: !stage.it.used; text: app.t(stage.it.used ? "used" : "use"); onClicked: app.use(stage.it) }
            Button { visible: !!stage.it.found; main: true; readonly property var job: app.jobs.find(function(j) { return j.found && j.found.key === app.large }) || null; enabled: !job && !stage.it.kept; text: stage.it.kept ? app.t("kept") : job ? app.t("stage." + job.stage) + (job.done ? " " + job.done + "%" : "") : app.t("download"); onClicked: app.fetch(stage.it) }
          }
        }
        Press { anchors.right: parent.right; anchors.rightMargin: 14; y: 12; width: 34; height: 34; radius: 17; base: Qt.rgba(0, 0, 0, 0.45); hover: Qt.rgba(0, 0, 0, 0.65); onClicked: app.large = ""; Glyph { anchors.fill: parent; text: "󰅖"; font.pixelSize: 15; color: "#ffffff" } }
      }

      // ---- in which themes
      Loader {
        id: where
        anchors.fill: parent; active: app.whereOf !== ""
        sourceComponent: Rectangle {
          id: sheetWhere
          readonly property var it: app.items.find(function(i) { return i.key === app.whereOf }) || ({ name: "", themes: [], except: [] })
          property bool every: it.everywhere === true
          function has(t) { return every ? (it.except || []).indexOf(t) < 0 : (it.themes || []).indexOf(t) >= 0 }
          function put(e, on, off) { app.run(["in", app.whereOf, JSON.stringify({ everywhere: e, themes: on, except: off })]) }
          function flip(t) {
            var l = (every ? it.except : it.themes) || [], n = l.indexOf(t) >= 0 ? l.filter(function(x) { return x !== t }) : l.concat([t])
            if (every) put(true, it.themes || [], n); else put(false, n, it.except || [])
          }
          color: Qt.rgba(0, 0, 0, 0.35)
          MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onClicked: app.whereOf = ""; onWheel: function(w) { w.accepted = true } }
          Rectangle {
            anchors.centerIn: parent; width: 420; height: Math.min(parent.height - 60, 560); radius: 20; color: Look.solid; border.width: 1; border.color: Look.line
            MouseArea { anchors.fill: parent }
            Label { x: 22; y: 18; width: parent.width - 80; text: app.t("where").arg(sheetWhere.it.name); font.pixelSize: 15; font.weight: Font.DemiBold }
            Press { anchors.right: parent.right; anchors.rightMargin: 14; y: 12; width: 30; height: 30; radius: 9; onClicked: app.whereOf = ""; Glyph { anchors.fill: parent; text: "󰅖"; font.pixelSize: 14; color: Look.dim } }
            component Line: Press {
              id: lineOf
              property string word: ""
              property bool on: false
              width: parent ? parent.width : 0; height: 38; radius: 10; activeFocusOnTab: false
              Label { x: 12; width: parent.width - 60; height: parent.height; text: lineOf.word }
              Glyph { anchors.right: parent.right; anchors.rightMargin: 12; width: 20; height: parent.height; visible: lineOf.on; text: "󰄬"; font.pixelSize: 17; color: Look.accent }
            }
            Line { x: 12; y: 54; width: parent.width - 24; word: app.t("everywhere"); on: sheetWhere.every; onClicked: sheetWhere.put(!sheetWhere.every, sheetWhere.it.themes || [], sheetWhere.it.except || []) }
            Rectangle { x: 22; y: 96; width: parent.width - 44; height: 1; color: Look.line }
            Flickable {
              x: 12; y: 102; width: parent.width - 24; height: parent.height - y - 12; clip: true; contentHeight: lines.height; boundsBehavior: Flickable.StopAtBounds
              C.ScrollBar.vertical: C.ScrollBar { policy: C.ScrollBar.AsNeeded }
              Column { id: lines; width: parent.width; Repeater { model: app.groups.reduce(function(all, g) { return all.concat(g[1]) }, []); Line { required property var modelData; word: modelData.name; on: sheetWhere.has(modelData.id); onClicked: sheetWhere.flip(modelData.id) } } }
            }
          }
        }
      }

      // ---- choosing files
      Rectangle {
        id: picker
        property bool open: false
        property var places: []
        property string path: ""
        property var entries: []
        property var faces: ({})
        property var chosen: ({})
        readonly property var picked: Object.keys(chosen)
        function show() { if (app.searching) app.place = app.current; app.large = ""; open = true; chosen = ({}); if (!places.length) knowPlaces.running = true; else go(path || places[0].path); root.forceActiveFocus() }
        function close() { open = false; reading.running = false; entries = []; faces = ({}) }
        function go(p) { path = p; reading.running = false; turning.restart() }
        function take() { if (!picked.length) return; app.add(picked, app.target); close() }
        function flip(p) { var c = Object.assign({}, chosen); if (c[p]) delete c[p]; else c[p] = true; chosen = c }
        visible: open; anchors.fill: parent; color: Look.solid
        Timer { id: turning; interval: 10; onTriggered: { picker.entries = []; picker.faces = ({}); reading.command = [app.engine, "folder", picker.path]; reading.running = true } }
        Process { id: knowPlaces; command: [app.engine, "places"]; stdout: SplitParser { onRead: function(line) { picker.places = JSON.parse(line).places; picker.go(picker.places[0].path) } } }
        Process { id: reading; stdout: SplitParser { onRead: function(line) { var r = JSON.parse(line); if (r.entries) { if (r.path === picker.path) picker.entries = r.entries } else if (r.of) { var f = Object.assign({}, picker.faces); f[r.of] = r.face; picker.faces = f } } } }
        MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onWheel: function(w) { w.accepted = true } }
        TopBar { window: win; middle: 22 }
        Label { x: 22; y: 46; height: 32; text: app.t("pick"); font.pixelSize: 16; font.weight: Font.DemiBold }
        Column {
          x: 12; y: 98; width: 206; spacing: 2
          Repeater { model: picker.places; Press { id: spot; required property var modelData; width: 206; height: 38; radius: 11; activeFocusOnTab: false; base: picker.path === modelData.path ? Look.fillHover : "transparent"; onClicked: picker.go(modelData.path); Glyph { x: 13; width: 18; height: parent.height; text: ({ pictures: "󰋩", videos: "󰕧", downloads: "󰇚", home: "󰋜" })[spot.modelData.id]; font.pixelSize: 16; color: Look.dim } Label { x: 42; height: parent.height; text: app.t("place." + spot.modelData.id) } } }
        }
        Rectangle { x: 230; width: 1; height: parent.height; color: Look.line }
        Press { x: 250; y: 18; width: 34; height: 34; radius: 10; activeFocusOnTab: false; enabled: picker.path !== "/"; onClicked: picker.go(picker.path.replace(/\/[^/]+$/, "") || "/"); Glyph { anchors.fill: parent; text: "󰁝"; font.pixelSize: 17 } }
        Label { x: 294; y: 18; width: parent.width - x - 20; height: 34; elide: Text.ElideLeft; color: Look.dim; text: picker.path.replace(app.home, "~") }
        GridView {
          id: files
          readonly property int columns: Math.max(3, Math.floor(width / 168))
          x: 245; y: 62; width: parent.width - x - 12; height: parent.height - y - 60; clip: true; cellWidth: Math.floor((width - 2) / columns); cellHeight: Math.round((cellWidth - 12) * 9 / 16) + 36; boundsBehavior: Flickable.StopAtBounds
          C.ScrollBar.vertical: C.ScrollBar { policy: C.ScrollBar.AsNeeded }
          model: picker.entries
          delegate: Item {
            id: file
            required property var modelData
            readonly property bool on: !!picker.chosen[modelData.path]
            width: files.cellWidth; height: files.cellHeight
            Press {
              anchors.fill: parent; anchors.margins: 4; radius: 12; activeFocusOnTab: false; base: file.on ? Look.fillHover : "transparent"
              onClicked: if (file.modelData.dir) picker.go(file.modelData.path); else picker.flip(file.modelData.path)
              Picture { id: face; x: 4; y: 4; width: parent.width - 8; height: parent.height - 32; radius: 9; pixels: 200; file: file.modelData.video ? picker.faces[file.modelData.path] || "" : file.modelData.face; Icon { visible: file.modelData.dir; anchors.centerIn: parent; width: 52; height: 52; home: app.home; entry: file.modelData } Glyph { visible: !file.modelData.dir && face.file === ""; anchors.centerIn: parent; width: 30; height: 30; text: file.modelData.video ? "󰕧" : "󰋩"; font.pixelSize: 24; color: Look.faint } }
              Badge { visible: !!file.modelData.video; x: 10; y: face.height - 20; text: app.t("video") }
              Rectangle { anchors.fill: face; radius: 9; color: "transparent"; border.width: file.on ? 2 : 0; border.color: Look.accent }
              Rectangle { visible: file.on; x: face.width - 20; y: 10; width: 20; height: 20; radius: 10; color: Look.accent; Glyph { anchors.fill: parent; text: "󰄬"; font.pixelSize: 13; color: Look.accentText } }
              Label { x: 6; y: parent.height - 26; width: parent.width - 12; height: 22; font.pixelSize: 12; text: file.modelData.name; elide: Text.ElideMiddle }
            }
          }
        }
        Label { visible: !picker.entries.length && !reading.running && !turning.running; anchors.centerIn: files; color: Look.dim; text: app.t("pick.none") }
        Item {
          x: 231; y: parent.height - 54; width: parent.width - x; height: 54
          Rectangle { width: parent.width; height: 1; color: Look.line }
          Label { x: 21; height: parent.height; width: parent.width - pickActs.width - 60; color: Look.dim; font.pixelSize: 12; text: app.t("pick.to").arg(app.inTheme ? app.themeName(app.place) : app.t(app.place === "all" ? "everywhere" : "library")) }
          Row { id: pickActs; anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; spacing: 8; Button { text: app.t("cancel"); onClicked: picker.close() } Button { main: true; enabled: picker.picked.length > 0; text: picker.picked.length > 1 ? app.t("add.n").arg(picker.picked.length) : app.t("add"); onClicked: picker.take() } }
        }
      }

      // ---- what each one can do
      function tileMenu(x, y, i) {
        if (i.found) { menu.show(x, y, [["󰇚", app.t("download"), function() { app.fetch(i) }], ["󰊓", app.t("large"), function() { app.large = i.key }], null, ["󰖟", app.t("page"), function() { if (/^https:\/\//.test(i.page)) Quickshell.execDetached(["xdg-open", i.page]) }]]); return }
        var own = i.key.indexOf("a:") === 0, l = []
        if (!i.hidden) l.push(["󰸉", app.t("use"), function() { app.use(i) }])
        l.push(["󰊓", app.t("large"), function() { app.large = i.key }], ["󰍉", app.t("like"), function() { app.alike(i) }], null)
        if (app.inTheme && !i.hidden) l.push(["󰏘", app.t("opens"), function() { app.run(["open", app.place, i.key], function() { app.say(app.t("did.open").arg(app.themeName(app.place)).arg(i.name), false, true) }) }])
        if (own) l.push(["󰌨", app.t("where.menu"), function() { app.whereOf = i.key }], ["󰘎", app.t("rename"), function() { app.renaming = i.key }])
        if (l[l.length - 1] !== null) l.push(null)
        if (i.hidden) l.push(["󰈈", app.t("show"), function() { app.remove(i) }])
        else l.push(i.key.indexOf("t:") === 0 ? ["󰈉", app.t("hide"), function() { app.remove(i) }] : own && app.inTheme ? ["󰍴", app.t("take"), function() { app.remove(i) }] : ["󰩺", app.t("trash"), function() { app.remove(i) }])
        if (own && app.inTheme) l.push(["󰩺", app.t("trash"), function() { app.run(["delete", i.key], function(r) { app.say(app.t("did." + r.what).arg(i.name), false, true) }) }])
        menu.show(x, y, l)
      }
      MouseArea { anchors.fill: parent; visible: menu.visible; acceptedButtons: Qt.AllButtons; hoverEnabled: true; onPressed: menu.close() }
      Item {
        id: menu
        property var rows: []
        visible: rows.length > 0
        width: 250; height: list.height + 12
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
  property string whereOf: ""
}
