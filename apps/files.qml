//@ pragma AppId skerry-files
//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons as Commons
import "Kit"
import "Kit/Dropped.js" as Dropped

ShellRoot {
  id: app
  readonly property string home: Quickshell.env("HOME")
  readonly property string bin: home + "/.local/share/skerry"
  readonly property string tool: bin + "/skerry-core"
  readonly property string trashDir: home + "/.local/share/Trash/files"
  Follow {}
  Words { id: strings; directory: Qt.resolvedUrl("i18n") }
  function t(k) { return strings.t(k) }
  // There is somebody to ask about a file only while the assistant is on.
  readonly property bool aide: !!Look.prefs.assistant && Look.prefs.assistant.on === true && (Look.prefs.assistant.hands || []).length > 0
  readonly property bool menuUp: menu.up
  readonly property bool sheetUp: question !== null || naming.length > 0 || choosing.length > 0 || propsOf.length > 0 || works.asks.length > 0
  Renew { keep: ({ tabs: app.tabs, current: app.current }); busy: works.busy || app.renaming !== "" || app.sheetUp; onRestored: function(k) { app.given = []; app.tabs = k.tabs; app.current = k.current } }

  // ---- what stays from one time to the next
  property bool grid: true
  property real zoom: 76
  property bool hidden: false
  property bool details: false
  property bool sideOn: true
  property bool noPlaces: false
  property bool noDrives: false
  property var pins: []
  property var widths: ({})
  property var views: ({})
  property var usual: ({})
  property bool kept: false
  FileView {
    id: box
    path: app.home + "/.local/state/skerry/files.json"; printErrors: false; blockLoading: true; atomicWrites: true
    onLoaded: app.recall(text())
    onLoadFailed: app.recall("")
  }
  function recall(raw) {
    if (kept) return
    var k = {}
    try { k = JSON.parse(raw) } catch (e) {}
    zoom = k.zoom >= 40 && k.zoom <= 200 ? k.zoom : 76; hidden = k.hidden === true; details = k.details === true; sideOn = k.side !== false; noPlaces = k.noPlaces === true; noDrives = k.noDrives === true
    pins = Array.isArray(k.pins) ? k.pins : []; widths = k.widths || {}; views = k.views || {}; usual = k.usual || {}
    kept = true; seeAs()
  }
  function keep() { if (kept) saving.restart() }
  Timer { id: saving; interval: 400; onTriggered: app.store() }
  function store() { saving.stop(); if (kept) box.setText(JSON.stringify({ zoom: zoom, hidden: hidden, details: details, side: sideOn, noPlaces: noPlaces, noDrives: noDrives, pins: pins, widths: widths, views: views, usual: usual }) + "\n") }
  onZoomChanged: keep()
  onHiddenChanged: keep()
  onDetailsChanged: keep()
  onSideOnChanged: keep()
  onPinsChanged: keep()
  onNoPlacesChanged: keep()
  onNoDrivesChanged: keep()

  // ---- tabs and places
  property int tabIds: 1
  property var tabs: [{ id: 0, path: "/", back: [], ahead: [] }]
  property var closed: []
  Component.onCompleted: { change({ path: Quickshell.env("SKERRY_FOLDER") || home }); given = (Quickshell.env("SKERRY_ITEM") || "").split("\n").filter(Boolean); wanted = given[0] || ""; if (!kept) recall(box.text()) }
  property int current: 0
  readonly property string path: tabs && tabs[current] ? tabs[current].path : "/"
  readonly property bool inTrash: path === trashDir
  readonly property bool canBack: !!tabs[current] && tabs[current].back.length > 0
  readonly property bool canAhead: !!tabs[current] && tabs[current].ahead.length > 0
  // Where one was in each folder, and the side the next one comes from.
  property var spots: ({})
  property real from: 0
  function change(patch) { var n = tabs.slice(); n[current] = Object.assign({}, n[current], patch); tabs = n }
  function leaving() { spots[path] = files.contentY }
  function go(to, from_) {
    if (!to || to === path) { if (to === path) query = ""; return }
    var c = tabs[current]
    leaving(); from = from_ !== undefined ? from_ : to.indexOf(path === "/" ? "/" : path + "/") === 0 ? 26 : path.indexOf(to === "/" ? "/" : to + "/") === 0 ? -26 : 0
    if (from > 0) spots[to] = 0
    change({ path: to, back: c.back.concat([c.path]).slice(-60), ahead: [] })
  }
  function goBack() { goMany("back", 1) }
  function goAhead() { goMany("ahead", 1) }
  function goMany(way, n) {
    var c = tabs[current], all = c.back.concat([c.path], c.ahead), at = c.back.length + (way === "back" ? -n : n)
    if (at < 0 || at >= all.length) return
    leaving(); from = way === "back" ? -26 : 26
    wanted = all[at].length < c.path.length ? step(all[at], c.path) : ""
    change({ path: all[at], back: all.slice(0, at), ahead: all.slice(at + 1) })
  }
  // The folder of `up` that leads to `down`.
  function step(up, down) { var b = up === "/" ? "/" : up + "/"; return down.indexOf(b) === 0 ? b + down.slice(b.length).split("/")[0] : "" }
  function parentOf(p) { return p.replace(/\/[^/]+$/, "") || "/" }
  function goUp() { if (path !== "/") { var was = path; go(inTrash ? home : parentOf(path), -26); wanted = was } }
  function openTab(p, behind) { var n = tabs.slice(); n.splice(current + 1, 0, { id: tabIds++, path: p, back: [], ahead: [] }); leaving(); tabs = n; if (!behind) { from = 0; current++ } }
  function closeTab(i) {
    if (!tabs[i]) return
    if (tabs.length === 1) { quit(); return }
    closed = closed.concat([tabs[i]]).slice(-12)
    var at = i < current || current === tabs.length - 1 && i === current ? Math.max(0, current - 1) : current, rest = tabs.filter(function(_, n) { return n !== i })
    if (at < current) current = at
    tabs = rest
  }
  function closeOthers(i) { closed = closed.concat(tabs.filter(function(_, n) { return n !== i })).slice(-12); var one = tabs[i]; current = 0; tabs = [one] }
  function reopenTab() { if (!closed.length) return; var c = closed[closed.length - 1]; closed = closed.slice(0, -1); tabs = tabs.concat([Object.assign({}, c, { id: tabIds++ })]); current = tabs.length - 1 }
  function moveTab(a, b) { if (!tabs[a] || !tabs[b]) return; var n = tabs.slice(), one = n.splice(a, 1)[0]; n.splice(b, 0, one); var at = current === a ? b : current; tabs = n; current = at }
  function openWindow(p) { Quickshell.execDetached([home + "/.local/bin/skerry-files", p]) }
  // An address that was written: a folder opens, and of a file its folder opens with it chosen.
  function visit(p) {
    if (!p || p.charAt(0) !== "/") { say(t("fm.code.missing"), true); return }
    ask(["card", p], function(d) { if (!d.ok) say(t("fm.code.missing"), true); else if (d.dir) go(p); else reveal(p) })
  }
  function reveal(p) { query = ""; if (parentOf(p) === path) { point(p); return } go(parentOf(p), 0); wanted = p }
  function title(p) { if (!p) return ""; if (p === home) return t("home"); if (p === trashDir) return t("trash"); if (p === "/") return t("disk"); var e = places.find(function(x) { return x.path === p }), d = e ? null : disks.find(function(x) { return x.path === p }); return e ? t(e.name) : d ? diskName(d) : p.split("/").pop() }
  function diskName(d) { return d.root ? t("disk") : d.name || d.path && d.path.split("/").pop() || t("fm.volume").arg(bytes(d.size)) }
  readonly property var trail: {
    if (inTrash) return [trashDir]
    var p = path, d = disks.filter(function(x) { return x.path && x.path !== "/" && (p === x.path || p.indexOf(x.path + "/") === 0) })[0]
    var base = p === home || p.indexOf(home + "/") === 0 ? home : d ? d.path : "/", out = [base]
    p.slice(base.length).split("/").filter(Boolean).forEach(function(s) { out.push((out[out.length - 1] === "/" ? "" : out[out.length - 1]) + "/" + s) })
    return out
  }
  onPathChanged: { chosen = ({}); anchor = -1; cursor = -1; query = ""; renaming = ""; soon = ""; menu.close(); files.pending = true; seeAs() }

  // ---- how this folder is seen
  property string sort: "name"
  property bool reversed: false
  property string group: ""
  readonly property bool falls: sort === "date" || sort === "size" || sort === "gone"
  function seeAs() {
    if (!kept) return
    var v = views[path] || (path === trashDir ? { grid: false, sort: "gone" } : usual)
    grid = v.grid !== false; sort = v.sort || "name"; reversed = v.reversed === true; group = v.group || ""
  }
  function seen() { var n = Object.assign({}, views), keys = Object.keys(n); delete n[path]; if (keys.length > 240) delete n[keys[0]]; n[path] = { grid: grid, sort: sort, reversed: reversed, group: group }; views = n; keep() }
  function setGrid(on) { if (grid === on) return; grid = on; seen() }
  function sortBy(s, fixed) { if (sort === s && !fixed) reversed = !reversed; else if (sort !== s) { sort = s; reversed = false } seen() }
  function setReversed(on) { reversed = on; seen() }
  function setGroup(g) { group = g; seen() }
  function viewEverywhere() { usual = { grid: grid, sort: inTrash ? "name" : sort, reversed: reversed, group: group }; views = {}; keep(); say(t("fm.everywhere.done")) }
  readonly property var steps: [40, 52, 64, 76, 92, 112, 136, 164, 200]
  function enlarge(by) { if (!grid) { if (by > 0) setGrid(true); return } var i = steps.reduce(function(b, s, n) { return Math.abs(s - zoom) < Math.abs(steps[b] - zoom) ? n : b }, 0); if (by < 0 && i === 0) setGrid(false); else zoom = steps[Math.max(0, Math.min(steps.length - 1, i + by))] }
  function enlargeBack() { zoom = 76 }
  readonly property var columns: (inTrash ? [["from", 200], ["gone", 150], ["size", 90]] : query !== "" ? [["from", 220], ["time", 150], ["size", 90]] : [["time", 150], ["kind", 110], ["size", 90]]).map(function(c) { return [c[0], widths[c[0]] || c[1]] })
  function widen(id, w) { var n = Object.assign({}, widths); n[id] = Math.round(w); widths = n }
  function keepColumns() { keep() }
  function resetColumns() { widths = {}; keep() }
  function cell(e, id) { return id === "time" ? when(e.time) : id === "gone" ? e.gone ? when(e.gone) : "" : id === "kind" ? kindOf(e) : id === "size" ? e.dir ? "" : bytes(e.size) : id === "from" ? (inTrash ? e.from : parentOf(e.path)).replace(home, "~") : "" }
  function groupName(k) { return k.length === 1 || /^\d{4}$/.test(k) ? k : t("fm.g." + k) }
  function scrollOf() { return spots[path] || 0 }
  // What has the button down while a menu comes up: the menu goes on with that press.
  property Item finger: null
  function headMenu(p) { menu.show(p.x, p.y, menus.of("head"), finger) }

  // ---- what is shown
  FileReader {
    id: reader
    tool: app.tool; path: app.path; hidden: app.hidden; sort: app.sort; reversed: app.reversed; group: app.group
    onTold: function(fresh) { app.read(fresh) }
  }
  readonly property var entries: reader.entries
  readonly property var parts: reader.parts
  readonly property string code: reader.code
  readonly property var disks: reader.disks
  readonly property int trashCount: reader.trash
  signal refreshed()
  function refresh() { reader.ask(true); reader.lookDisks(); refreshed() }
  property string query: ""
  property var found: []
  property bool foundMore: false
  property string wanted: ""
  // What the window was opened for, chosen as soon as it is there, and the card that comes up with it.
  property var given: []
  function plain(s) { return s.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "") }
  readonly property var shown: {
    if (!query) return entries
    var q = plain(query).split(/\s+/), have = {}
    var here = entries.filter(function(e) { var n = plain(e.name); return q.every(function(w) { return n.indexOf(w) >= 0 }) })
    here.forEach(function(e) { have[e.path] = true })
    return here.concat(found.filter(function(e) { return !have[e.path] }))
  }
  onQueryChanged: { found = []; foundMore = false; seeking.running = false; if (query.length > 1 && !inTrash) searching.restart(); else searching.stop(); files.byKey = false }
  Timer { id: searching; interval: 180; onTriggered: { seeking.asked = app.query; seeking.command = [app.tool, "folders", "find", app.path, app.query].concat(app.hidden ? ["hidden"] : []); seeking.running = true } }
  Process {
    id: seeking
    property string asked: ""
    stdout: SplitParser { onRead: function(l) { if (seeking.asked !== app.query) return; try { var d = JSON.parse(l); if (d.rows.length) app.found = app.found.concat(d.rows.map(function(r) { var e = reader.entry(r.slice(0, 4), ""); e.path = r[4]; return e })); if (d.done) app.foundMore = d.more === true } catch (e) {} } }
  }
  // Keeps what was chosen, as long as it is there, and points at what has just been made.
  property var made: []
  function read(fresh) {
    var now = {}, c = {}, n = 0, want = made
    if (held && !(shown[cursor] && shown[cursor].path === held)) { var at = shown.findIndex(function(e) { return e.path === app.held }); if (at >= 0) { cursor = at; anchor = at } }
    held = shown[cursor] ? shown[cursor].path : ""
    entries.forEach(function(e) { now[e.path] = true })
    if (!fresh && want.length && want.some(function(p) { return now[p] })) { want.forEach(function(p) { if (now[p]) { c[p] = true; n++ } }); made = []; chosen = c; if (!wanted && renaming === "") wanted = want.find(function(p) { return now[p] }) }
    else if (query === "") { var lost = false; for (var k in chosen) if (now[k]) c[k] = true; else lost = true; if (lost) chosen = c }
    if (wanted && now[wanted]) { var w = wanted, all = Object.keys(chosen).length > 1 && chosen[w]; wanted = ""; Qt.callLater(function() { point(w, all) }) } else if (fresh) wanted = ""
    if (given.length && now[given[0]]) { var g = given; given = []; Qt.callLater(function() { var c = {}; g.forEach(function(p) { c[p] = true }); app.chosen = c; var card = Quickshell.env("SKERRY_OPEN"); if (card === "props") app.showProps(g); else if (card === "with") app.choosing = g }) }
  }
  function point(p, among) { var i = shown.findIndex(function(e) { return e.path === p }); if (i < 0) return; if (!among) chosen = pick(p); cursor = i; anchor = i; Qt.callLater(function() { files.reveal(i, !files.settled); if (soon === p) { soon = ""; renaming = p } }) }

  // ---- choosing
  property var chosen: ({})
  property int cursor: -1
  // Which one that is: the order may change under it.
  property string held: ""
  onCursorChanged: held = shown[cursor] ? shown[cursor].path : ""
  property int anchor: -1
  readonly property var paths: Object.keys(chosen)
  readonly property var single: paths.length === 1 ? entryOf(paths[0], true) : null
  readonly property var chosenList: paths.length ? shown.filter(function(e) { return chosen[e.path] === true }) : []
  readonly property bool chosenDirs: chosenList.some(function(e) { return e.dir })
  function entryOf(p, here) { var e = shown.find(function(x) { return x.path === p }); return e || (here ? null : { path: p, name: p.split("/").pop(), dir: p === path || places.some(function(x) { return x.path === p }) || pins.indexOf(p) >= 0 || trail.indexOf(p) >= 0 || disks.some(function(x) { return x.path === p }), size: 0, time: 0 }) }
  function pick(p) { var c = {}; c[p] = true; return c }
  function choose(i, mods) {
    var e = shown[i]
    if (!e) return
    if (mods & Qt.ShiftModifier && anchor >= 0) { var c = mods & Qt.ControlModifier ? Object.assign({}, chosen) : {}; for (var n = Math.min(anchor, i); n <= Math.max(anchor, i); n++) if (shown[n]) c[shown[n].path] = true; chosen = c }
    else if (mods & Qt.ControlModifier) { var k = Object.assign({}, chosen); if (k[e.path]) delete k[e.path]; else k[e.path] = true; chosen = k; anchor = i }
    else { if (!(chosen[e.path] && paths.length === 1)) chosen = pick(e.path); anchor = i }
    cursor = i
  }
  function sweep(c) { var a = Object.keys(c); if (a.length === paths.length && a.every(function(p) { return chosen[p] })) return; chosen = c }
  function chooseAll() { var c = {}; shown.forEach(function(e) { c[e.path] = true }); chosen = c }
  function invert() { var c = {}; shown.forEach(function(e) { if (!chosen[e.path]) c[e.path] = true }); chosen = c }
  function openAt(i) {
    var e = shown[i]
    if (!e) return
    if (inTrash) { restore([e.path]); return }
    if (e.broken) say(t("fm.code.broken").arg(e.name), true)
    else if (e.dir) { if (e.shut) say(t("fm.shut").arg(e.name), true); else go(e.path) }
    else Quickshell.execDetached(["xdg-open", e.path])
  }
  function openChosen() {
    if (inTrash) { restore(paths); return }
    var l = chosenList
    if (l.length === 1) { openAt(shown.indexOf(l[0])); return }
    var docs = l.filter(function(e) { return !e.dir }), dirs = l.filter(function(e) { return e.dir }), go_ = function() { dirs.forEach(function(e) { openTab(e.path, true) }); docs.forEach(function(e) { Quickshell.execDetached(["xdg-open", e.path]) }) }
    // Dozens of windows at once are seldom what was meant.
    if (l.length > 12) question = { title: t("fm.open.many").arg(count(l.length)), note: t("fm.open.many.note"), yes: t("open"), crit: false, run: go_ }
    else go_()
  }
  function look(e) { quick.toggle(e) }

  // ---- doing
  FileWork { id: works; tool: app.tool; onFinished: function(kind, r, way, n) { app.told(kind, r, way, n) } }
  readonly property bool canUndo: works.undo.length > 0
  readonly property bool canRedo: works.redo.length > 0
  function didWord(u) { var w = "fm.did." + u.kind, s = t(w); return s === w ? "" : s }
  readonly property string undoWord: canUndo ? (t("undo") + " " + didWord(works.undo[works.undo.length - 1])).trim() : t("undo")
  readonly property string redoWord: canRedo ? (t("fm.redo") + " " + didWord(works.redo[works.redo.length - 1])).trim() : t("fm.redo")
  function takeBack() { works.take("undo") }
  function doAgain() { works.take("redo") }
  function say(text, wrong, undo) { news.say({ text: text, bad: !!wrong, undo: !!undo }) }
  function many(k, n) { return n === 1 ? t(k + ".one") : t(k).arg(count(n)) }
  function why(r) {
    var k = "fm.code." + (r.code || "other"), s = t(k)
    return s === k ? r.error || t("fm.code.other") : s.indexOf("%1") >= 0 ? s.arg(r.about || "") : s
  }
  function told(kind, r, way, asked) {
    reader.lookAgain()
    if (r.made && r.made.length && way !== "undo" && ["trash", "erase", "empty", "wipe", "mode"].indexOf(kind) < 0) made = r.made.slice(0, 2000)
    else if (way === "undo" && r.made) made = r.made.slice(0, 2000)
    if (!r.ok) { if (r.code === "stopped") { if ((r.made || []).length) say(t("fm.stopped.some"), false, way === ""); else say(t("fm.stopped")) } else say(why(r), true); return }
    var n = kind === "trash" ? asked : (r.made || []).length
    if (way === "undo") say((t("fm.undone") + " " + didWord({ kind: kind })).trim())
    else if (way === "redo") say((t("fm.redone") + " " + didWord({ kind: kind })).trim())
    else if (kind === "erase" || kind === "empty" || kind === "wipe") say(t(kind === "empty" ? "fm.emptied" : "erased"))
    else if (["trash", "move", "copy", "restore", "pack", "unpack", "names", "link", "gather"].indexOf(kind) >= 0 && n) say(kind === "pack" || kind === "gather" ? t("fm.done." + kind) : many("fm.done." + kind, n), false, true)
  }
  function jobWord(j) { var k = "fm.job." + j.kind, s = t(k); return s === k ? t("fm.job.other") : s.indexOf("%1") >= 0 ? s.arg(j.n === 1 ? t("item") : t("items").arg(count(j.n || j.all))) : s }
  function jobRest(j) {
    if (!j.of) return j.all ? t("fm.job.count").arg(count(j.done)).arg(count(j.all)) : t("fm.job.ready")
    // Of many small ones it is the count that tells how far it is.
    if (j.all > 300 && j.of / j.all < 65536) return t("fm.job.count").arg(count(j.done)).arg(t("items").arg(count(j.all)))
    var s = t("fm.job.size").arg(bytes(j.at)).arg(bytes(j.of))
    if (j.rate > 1000 && Date.now() - j.began > 1500) { s += ", " + bytes(j.rate) + "/s"; var left = (j.of - j.at) / j.rate; if (left > 1) s += ", " + (left < 60 ? t("fm.job.secs").arg(Math.ceil(left)) : left < 3600 ? t("fm.job.mins").arg(Math.ceil(left / 60)) : t("fm.job.hours").arg(count(Math.round(left / 360) / 10))) }
    return s
  }

  property var question: null
  property var naming: []
  property var choosing: []
  property var propsOf: []
  function remove() { var l = paths; if (!l.length) return; if (inTrash) { erase(l); return } after(l); works.run(["trash"].concat(l), { n: l.length }) }
  // What is next to the last one that leaves takes its place under the keys.
  function after(l) { if (query !== "") return; var gone = {}; l.forEach(function(p) { gone[p] = true }); for (var i = cursor; i < shown.length; i++) if (shown[i] && !gone[shown[i].path]) { wanted = shown[i].path; return } for (i = Math.min(cursor, shown.length) - 1; i >= 0; i--) if (!gone[shown[i].path]) { wanted = shown[i].path; return } }
  function restore(l) { if (l.length) works.run(["restore"].concat(l), { n: l.length }) }
  function restoreAll() { if (inTrash) { restore(entries.map(function(e) { return e.path })); return } ask(["list", trashDir], function(d) { restore(d.map(function(r) { return r[4] })) }) }
  // For good: it is asked first, and there is no way back.
  function erase(l) {
    if (!l.length) return
    var one = l.length === 1, e = one ? entryOf(l[0]) : null
    question = { title: one ? t("fm.erase.one").arg(e.name) : t("erase.many").arg(count(l.length)), note: t("erase.note"), yes: t("erase"), count: ["size"].concat(l), run: function() { works.run([inTrash ? "erase" : "wipe"].concat(l), { n: l.length }) } }
  }
  function empty() { question = { title: t("fm.empty.title"), note: t("fm.empty.note"), yes: t("fm.empty.yes"), count: ["trash"], run: function() { works.run(["empty"], {}) } } }
  property string soon: ""
  property string renaming: ""
  function create(kind, name, model) { if (code || inTrash) return; query = ""; var args = [kind, path, name || t("new.folder")]; if (model) args.push(model); works.run(args, { kind: kind, n: 1, after: function(r) { app.soon = r.made[0]; app.wanted = r.made[0]; if (reader.entries.some(function(e) { return e.path === r.made[0] })) app.point(r.made[0]) } }) }
  function startRename() { if (inTrash || !paths.length) return; if (paths.length === 1) renaming = paths[0]; else naming = chosenList }
  function rename(p, n) { works.run(["rename", p, n], { kind: "rename", n: 1 }) }
  function renameNext(p) { point(p); renaming = p }
  function renameMany(args, n) { works.run(args, { kind: "names", n: n }) }
  function duplicate() { if (!paths.length || inTrash) return; var l = paths; works.run(["copy", query === "" ? path : parentOf(l[0])].concat(l), { kind: "copy", n: l.length }) }
  function makeLinks() { if (paths.length) works.run(["link", path, t("fm.link.word")].concat(paths), { kind: "link", n: paths.length }) }
  function gather() { if (paths.length) works.run(["gather", path, t("fm.gather.name")].concat(paths), { kind: "gather", n: paths.length, after: function(r) { app.soon = r.made[0]; app.wanted = r.made[0] } }) }
  function pack(ext) { var l = paths, one = l.length === 1, e = one ? entryOf(l[0]) : null, n = one ? (e.dir ? e.name : e.name.replace(/(.)\.[^.]+$/, "$1")) : title(path); works.run(["pack", (path === "/" ? "" : path) + "/" + n.replace(/\//g, " ") + "." + ext].concat(l), { kind: "pack", n: l.length }) }
  function unpack() { var l = paths; works.run(["unpack", parentOf(l[0])].concat(l), { kind: "unpack", n: l.length }) }
  function setMode(p, m) { works.run(["mode", m, p], { kind: "mode", n: 1 }) }
  function copyPaths() { Quickshell.clipboardText = (paths.length ? paths : [path]).join("\n"); say(t("fm.path.copied")) }
  function wall(p) { Quickshell.execDetached([home + "/.local/bin/skerry", "paper", p]); say(t("fm.wall.done")) }
  function askAide() { Quickshell.execDetached([home + "/.local/bin/skerry-ask", "files"].concat(paths)) }
  function terminal(p) { Quickshell.execDetached(["bash", "-c", "cd \"$1\" && exec setsid xdg-terminal-exec", "bash", p]) }
  function showProps(l) { propsOf = l.slice() }
  function pin(p) { if (pins.indexOf(p) < 0) { pins = pins.concat([p]); noPlaces = false; if (!sideOn) sideOn = true } }
  function unpin(p) { pins = pins.filter(function(x) { return x !== p }) }
  function movePin(i, by) { var n = pins.slice(), one = n.splice(i, 1)[0]; n.splice(i + by, 0, one); pins = n }

  // ---- programs
  property var openers: ({ mime: [], usual: "", apps: [] })
  // Asked for at once, so that the list is there when the first menu needs it.
  readonly property int installed: DesktopEntries.applications.values.length
  function program(id) { return id ? DesktopEntries.byId(id.replace(/\.desktop$/, "")) : null }
  function iconOf(name) { return !name ? "" : name.charAt(0) === "/" ? "file://" + name : Quickshell.iconPath(name, true) }
  function openWith(id, l) { Quickshell.execDetached(["uwsm-app", "--", "gtk-launch", id].concat(l)) }
  function setUsual(id, mimes) { mimes.forEach(function(m) { Quickshell.execDetached(["gio", "mime", m, id]) }); openers = { mime: mimes, usual: id, apps: openers.apps }; say(t("fm.with.done").arg(program(id) ? program(id).name : id)) }
  // One question to the helper, for what is asked now and then.
  Component { id: asker; Process { property var then; running: true; stdout: StdioCollector { onStreamFinished: { var d = null; try { d = JSON.parse(text.trim().split("\n").pop()) } catch (e) {} if (d !== null) then(d); } } onExited: destroy() } }
  function ask(args, then) { asker.createObject(app, { command: [tool, "folders"].concat(args), then: then }) }
  function folders(p, all, then) { ask(["children", p].concat(all ? ["hidden"] : []), then) }

  // ---- disks
  property string mounting: ""
  function diskDone(d, r, then) { mounting = ""; reader.lookDisks(); if (r.ok) then(r); else say(t("fm.disk." + (r.code || "other")) === "fm.disk." + r.code ? r.error : t("fm.disk." + r.code).arg(diskName(d)), true) }
  function mount(d, enter) { if (mounting) return; mounting = d.dev; ask(["mount", d.dev], function(r) { diskDone(d, r, function() { if (enter && r.path) go(r.path, 0) }) }) }
  function awayFrom(d) { if (d.path && (path === d.path || path.indexOf(d.path + "/") === 0)) go(home, -26) }
  function unmount(d) { awayFrom(d); mounting = d.dev; ask(["unmount", d.dev], function(r) { diskDone(d, r, function() { say(t("fm.unmounted").arg(diskName(d))) }) }) }
  function eject(d) { awayFrom(d); mounting = d.dev; ask(["eject", d.dev], function(r) { diskDone(d, r, function() { say(t("fm.ejected").arg(diskName(d))) }) }) }
  function diskOf(p) { return disks.filter(function(d) { return d.path && (d.path === "/" || p === d.path || p.indexOf(d.path + "/") === 0) }).sort(function(a, b) { return b.path.length - a.path.length })[0] || null }

  // ---- the clipboard is the desktop's own, so files travel to and from other programs
  property var cutting: []
  property bool pasteable: false
  property bool pasteFiles: false
  function uri(p) { return "file://" + p.split("/").map(encodeURIComponent).join("/") }
  function carry(cut) {
    if (!paths.length) return
    cutting = cut ? paths : []; pasteable = true; pasteFiles = true
    Quickshell.execDetached(["bash", "-c", "printf %s \"$1\" | wl-copy --type x-special/gnome-copied-files", "bash", (cut ? "cut" : "copy") + "\n" + paths.map(uri).join("\n")])
    say(many(cut ? "fm.cut" : "fm.copied", paths.length))
  }
  function paste(where, links) { if (inTrash && !where) return; taking.to = where || path; taking.links = links === true; taking.running = true }
  Process {
    id: taking
    property string to: ""
    property bool links: false
    command: ["bash", "-c", "t=$(timeout 2 wl-paste --list-types 2>/dev/null); case $t in *x-special/gnome-copied-files*) timeout 3 wl-paste --type x-special/gnome-copied-files;; *text/uri-list*) echo copy; timeout 3 wl-paste --type text/uri-list;; *image/png*) echo image;; esac"]
    stdout: StdioCollector {
      onStreamFinished: {
        var l = text.split(/\r?\n/).filter(Boolean), cut = l[0] === "cut", to = taking.to
        if (l[0] === "image" && !taking.links) { imaging.to = to; imaging.running = true; return }
        var list = l.slice(1).filter(function(x) { return x.indexOf("file://") === 0 }).map(function(x) { return decodeURIComponent(x.slice(7)) })
        if (!list.length) { app.say(app.t("fm.nothing.paste")); return }
        if (taking.links) { works.run(["link", to, app.t("fm.link.word")].concat(list), { kind: "link", n: list.length }); return }
        works.run([cut ? "move" : "copy", to].concat(list), { n: list.length, after: function() { if (cut) { app.cutting = []; app.pasteable = false; app.pasteFiles = false; Quickshell.execDetached(["wl-copy", "--clear"]) } } })
      }
    }
  }
  // A picture that was copied becomes a file.
  Process {
    id: imaging
    property string to: ""
    command: ["bash", "-c", "set -C; n=$1/$2; i=2; while ! { : > \"$n.png\"; } 2>/dev/null; do [ -e \"$n.png\" ] || exit 1; n=\"$1/$2 ($i)\"; i=$((i+1)); done; set +C; timeout 10 wl-paste --type image/png > \"$n.png\" && printf %s \"$n.png\"", "bash", to, app.t("fm.image")]
    stdout: StdioCollector { onStreamFinished: { if (!text) { app.say(app.t("fm.code.denied").arg(app.title(imaging.to)), true); return } works.undo = works.keep(works.undo, { args: ["trash", text], kind: "image", n: 1 }); works.redo = []; app.made = [text]; app.say(app.t("fm.done.image"), false, true) } }
  }
  // What a paste would bring, looked at when a menu opens.
  Process { id: holds; command: ["bash", "-c", "timeout 2 wl-paste --list-types 2>/dev/null"]; stdout: StdioCollector { onStreamFinished: { var f = /gnome-copied-files|uri-list/.test(text), any = f || /image\/png/.test(text); if (f !== app.pasteFiles || any !== app.pasteable) { app.pasteFiles = f; app.pasteable = any; if (menu.up && menus.last) menu.refill(menus.of(menus.last[0], menus.last[1])) } } } }

  // ---- what is carried with the pointer
  property var carrying: []
  property string aimed: ""
  property bool aimCopy: false
  function copies(d, where) {
    var own = d && (d.source !== null || d.formats.indexOf("application/x-skerry-files") >= 0), a = d ? Dropped.paths(d)[0] || "" : ""
    // From another disk it is a copy, as everywhere else. On the same one what comes from our own windows moves.
    return !own || (a && diskOf(a) !== diskOf(where)) || d.proposedAction === Qt.CopyAction && (d.supportedActions & Qt.MoveAction) === 0
  }
  // Whether it is a copy comes first: the words are made when the place changes.
  function aim(p, d) { if (p && d) aimCopy = copies(d, p); aimed = p }
  function land(d, where) {
    var list = Dropped.paths(d).filter(function(p) { return p !== where }), copy = copies(d, where)
    d.accept(Qt.CopyAction)
    if (!list.length || !copy && list.every(function(p) { return parentOf(p) === where })) return
    if (where === trashDir) works.run(["trash"].concat(list), { kind: "trash", n: list.length })
    else works.run([copy ? "copy" : "move", where].concat(list), { kind: copy ? "copy" : "move", n: list.length })
  }

  // ---- words
  function count(n) { return local.toString(Number(n), "f", n % 1 ? 1 : 0) }
  function bytes(n) { var u = ["B", "KB", "MB", "GB", "TB"], i = 0; n = Number(n) || 0; while (n >= 1000 && i < 4) { n /= 1000; i++ } return local.toString(i && n < 10 ? n : Math.round(n), "f", i && n < 10 ? 1 : 0) + " " + u[i] }
  readonly property var local: Qt.locale(strings.formats)
  function when(ms) {
    var d = new Date(ms), now = new Date(), day = function(x) { return new Date(x.getFullYear(), x.getMonth(), x.getDate()).getTime() }, n = Math.round((day(now) - day(d)) / 864e5), h = local.toString(d, local.timeFormat(Locale.ShortFormat))
    return n === 0 ? t("fm.today").arg(h) : n === 1 ? t("fm.yesterday").arg(h) : local.toString(d, local.dateFormat(Locale.ShortFormat)) + " " + h
  }
  function kindOf(e) { if (e.dir) return t("folder"); var x = e.name.lastIndexOf(".") > 0 ? e.name.split(".").pop() : ""; return x && x.length < 9 ? t("fm.kind").arg(x.toUpperCase()) : t("file") }

  property var places: []
  property var models: []
  Process {
    running: true
    command: ["bash", "-c", "for d in DESKTOP DOWNLOAD PICTURES DOCUMENTS MUSIC VIDEOS; do p=$(xdg-user-dir $d); [ -d \"$p\" ] && [ \"${p%/}\" != \"$HOME\" ] && printf '%s\\t%s\\n' $d \"${p%/}\"; done; p=$(xdg-user-dir TEMPLATES); p=${p%/}; [ -d \"$p\" ] && [ \"$p\" != \"$HOME\" ] && find \"$p\" -maxdepth 1 -type f ! -name '.*' -printf 'MODEL\\t%p\\n' | sort | head -12; true"]
    stdout: StdioCollector {
      onStreamFinished: {
        var look = { DESKTOP: ["desktop", "󰍹"], DOWNLOAD: ["downloads", "󰁅"], PICTURES: ["pictures", "󰥶"], DOCUMENTS: ["documents", "󰈤"], MUSIC: ["music", "󰽴"], VIDEOS: ["videos", "󰯜"] }, l = text.split("\n").filter(Boolean).map(function(x) { return x.split("\t") })
        app.places = [{ name: "home", glyph: "󰚡", path: app.home }].concat(l.filter(function(v) { return look[v[0]] }).map(function(v) { return { name: look[v[0]][0], glyph: look[v[0]][1], path: v[1] } }))
        app.models = l.filter(function(v) { return v[0] === "MODEL" }).map(function(v) { return { path: v[1], name: v[1].split("/").pop() } })
      }
    }
  }

  // A window that is closed while it copies goes away at once, and the work goes on to the end.
  function quit() { store(); if (works.busy) win.visible = false; else Qt.quit() }
  Connections { target: works; enabled: !win.visible; function onBusyChanged() { if (!works.busy) Qt.quit() } function onAsksChanged() { if (works.asks.length) win.visible = true } }

  readonly property bool sideOpen: root.narrow ? root.over : sideOn
  function turnSide() { if (root.narrow) root.over = !root.over; else sideOn = !sideOn }

  FloatingWindow {
    id: win
    title: app.title(app.path)
    implicitWidth: 1080; implicitHeight: 680
    minimumSize: Qt.size(480, 380)
    color: Look.body
    onClosed: app.quit()

    Item {
      id: root
      Tips {}
      anchors.fill: parent
      focus: true
      readonly property bool narrow: width < 700
      property bool over: false
      onNarrowChanged: over = false
      function summon(x, y, what, thing) {
        if (what === "entry" && !app.inTrash) { app.openers = { mime: [], usual: "", apps: [] }; if (!app.chosenDirs && app.paths.length) app.ask(["programs"].concat(app.paths.slice(0, 40)), function(d) { app.openers = d }) }
        menus.last = [what, thing]
        if (what === "inside") { app.folders(thing, app.hidden, function(l) { menus.within = l; menu.show(x, y, menus.of(what, thing), app.finger) }); return }
        menu.show(x, y, menus.of(what, thing), app.finger); holds.running = true
      }
      // The menu by the keyboard comes up at what is chosen.
      function openHere() { var k = app.cursor >= 0 && app.shown[app.cursor] && app.chosen[app.shown[app.cursor].path] ? files.faceOf(app.shown[app.cursor].path) : null, w = k ? k.mapToItem(null, k.width / 2, k.height / 2) : files.mapToItem(null, 24, 24); if (app.paths.length) summon(w.x, w.y, "entry", Math.max(0, app.cursor)); else summon(w.x, w.y, "ground", undefined) }
      function walk(dx, dy, mods) {
        if (!app.shown.length) return
        files.byKey = true
        var n = files.beside(app.cursor >= app.shown.length ? -1 : app.cursor, dx, dy)
        if (mods & Qt.ControlModifier && !(mods & Qt.ShiftModifier)) app.cursor = n; else app.choose(n, mods & Qt.ShiftModifier)
        files.reveal(n)
      }
      property string typed: ""
      Timer { id: typing; interval: 900; onTriggered: root.typed = "" }
      function find(e) {
        // The same letter again goes to the next one.
        var c = app.plain(e.text), again = typed === c, at = app.cursor, l = app.shown
        if (!again) typed += c
        typing.restart()
        for (var i = 0; i < l.length; i++) { var n = ((again ? at + 1 : typed.length === 1 ? 0 : Math.max(0, at)) + i) % l.length; if (app.plain(l[n].name).indexOf(typed) === 0) { files.byKey = true; app.choose(n, 0); files.reveal(n); return } }
      }
      Keys.onPressed: function(e) { if (quick.open && quick.key(e)) e.accepted = true; else press(e) }
      function press(e) {
        var ctrl = (e.modifiers & Qt.ControlModifier) !== 0, alt = (e.modifiers & Qt.AltModifier) !== 0, shift = (e.modifiers & Qt.ShiftModifier) !== 0, k = e.key
        e.accepted = true
        if (menu.up) menu.key(e)
        else if (alt && k === Qt.Key_Left) app.goBack()
        else if (alt && k === Qt.Key_Right) app.goAhead()
        else if ((alt && k === Qt.Key_Up) || k === Qt.Key_Backspace) app.goUp()
        else if (alt && (k === Qt.Key_Return || k === Qt.Key_Enter)) app.showProps(app.paths.length ? app.paths : [app.path])
        else if (k === Qt.Key_Right) walk(1, 0, e.modifiers)
        else if (k === Qt.Key_Left) walk(-1, 0, e.modifiers)
        else if (ctrl && k === Qt.Key_Down) app.openAt(app.cursor)
        else if (k === Qt.Key_Down) walk(0, 1, e.modifiers)
        else if (k === Qt.Key_Up) walk(0, -1, e.modifiers)
        else if (k === Qt.Key_Home) { app.cursor = 0; walk(-1, 0, e.modifiers) }
        else if (k === Qt.Key_End) { app.cursor = app.shown.length - 1; walk(1, 0, e.modifiers) }
        else if (k === Qt.Key_PageDown || k === Qt.Key_PageUp) { for (var p = 0; p < files.page - 1; p++) app.cursor = files.beside(app.cursor, 0, k === Qt.Key_PageDown ? 1 : -1); walk(0, k === Qt.Key_PageDown ? 1 : -1, e.modifiers) }
        else if (ctrl && (k === Qt.Key_Return || k === Qt.Key_Enter)) app.chosenList.forEach(function(x) { if (x.dir) app.openTab(x.path, true) })
        else if (k === Qt.Key_Return || k === Qt.Key_Enter) { if (app.paths.length) app.openChosen(); else app.openAt(app.cursor) }
        else if (k === Qt.Key_Delete) { if (shift) app.erase(app.paths); else app.remove() }
        else if (k === Qt.Key_Menu || shift && k === Qt.Key_F10) openHere()
        else if (k === Qt.Key_F2) app.startRename()
        else if (k === Qt.Key_F5 || ctrl && k === Qt.Key_R) app.refresh()
        else if (k === Qt.Key_Escape) { if (root.over) root.over = false; else if (app.query) app.query = ""; else if (app.paths.length) app.chosen = ({}); else if (app.cutting.length) { app.cutting = []; Quickshell.execDetached(["wl-copy", "--clear"]) } }
        else if (ctrl && shift && k === Qt.Key_A) app.invert()
        else if (ctrl && k === Qt.Key_A) app.chooseAll()
        else if (ctrl && shift && k === Qt.Key_C) app.copyPaths()
        else if (ctrl && k === Qt.Key_C) app.carry(false)
        else if (ctrl && k === Qt.Key_X) app.carry(true)
        else if (ctrl && k === Qt.Key_V) app.paste("", shift)
        else if (ctrl && (k === Qt.Key_Y || shift && k === Qt.Key_Z)) app.doAgain()
        else if (ctrl && k === Qt.Key_Z) app.takeBack()
        else if (ctrl && k === Qt.Key_D) app.duplicate()
        else if (ctrl && shift && k === Qt.Key_T) app.reopenTab()
        else if (ctrl && k === Qt.Key_T) app.openTab(app.path)
        else if (ctrl && k === Qt.Key_W) app.closeTab(app.current)
        else if (ctrl && (k === Qt.Key_Tab || k === Qt.Key_Backtab)) app.current = (app.current + (shift ? app.tabs.length - 1 : 1)) % app.tabs.length
        else if (ctrl && k === Qt.Key_F || k === Qt.Key_F3) deck.search.input.forceActiveFocus()
        else if (ctrl && k === Qt.Key_L) deck.editing = true
        else if (ctrl && k === Qt.Key_H) app.hidden = !app.hidden
        else if (ctrl && k === Qt.Key_I) app.details = !app.details
        else if (ctrl && k === Qt.Key_B) app.turnSide()
        else if (ctrl && shift && k === Qt.Key_N) app.create("folder")
        else if (ctrl && k === Qt.Key_N) app.openWindow(app.path)
        else if (ctrl && k === Qt.Key_1) app.setGrid(true)
        else if (ctrl && k === Qt.Key_2) app.setGrid(false)
        else if (ctrl && (k === Qt.Key_Plus || k === Qt.Key_Equal)) app.enlarge(1)
        else if (ctrl && k === Qt.Key_Minus) app.enlarge(-1)
        else if (ctrl && k === Qt.Key_0) app.enlargeBack()
        else if (k === Qt.Key_Tab) app.choose(Math.max(0, app.cursor), 0)
        // A space in the middle of a name being typed is part of the name.
        else if (k === Qt.Key_Space && ctrl) app.choose(app.cursor, Qt.ControlModifier)
        else if (k === Qt.Key_Space && !alt && !(typed && app.shown.some(function(x) { return app.plain(x.name).indexOf(typed + " ") === 0 }))) { typed = ""; if (!e.isAutoRepeat) quick.toggle(app.single || (app.paths.length ? app.shown[app.cursor] : null)) }
        else if (!ctrl && !alt && e.text && e.text >= " ") find(e)
        else e.accepted = false
      }

      TopBar { window: win; middle: 26 }
      FileTop { id: deck; app: app; narrow: root.narrow; width: parent.width; onAsked: function(x, y, what, thing) { root.summon(x, y, what, thing) } onReleased: root.forceActiveFocus() }
      Rectangle { y: deck.height; width: parent.width; height: 1; color: Look.line }

      // the files
      Item {
        id: field
        x: root.narrow ? 0 : Math.max(0, sideAt.value); y: deck.height + 1; width: root.width - x - aside.wide; height: foot.y - y
        FileShelf {
          id: files
          anchors.fill: parent; app: app; side: app.from
          onGrab: { menu.close(); byKey = false; root.forceActiveFocus() }
          onAsked: function(x, y, at) { if (at < 0) root.summon(x, y, "ground", undefined); else root.summon(x, y, "entry", at) }
        }
        // Nothing to show, and why.
        Column {
          id: none
          readonly property bool on: app.shown.length === 0 && !reader.waiting && !seeking.running && !searching.running
          property string said: ""
          property string more: ""
          onOnChanged: if (on) tell()
          Connections { target: app; function onCodeChanged() { none.tell() } function onQueryChanged() { Qt.callLater(none.tell) } function onPathChanged() { Qt.callLater(none.tell) } }
          Connections { target: reader; function onTold() { none.tell() } }
          function tell() { if (!on) return; said = app.code ? app.t("fm.state." + app.code) : app.query ? app.t("nothing") : app.inTrash ? app.t("fm.state.trash") : app.t("empty"); more = app.code === "denied" ? app.t("fm.state.denied.note") : app.code === "missing" ? app.path : !app.code && !app.query && !app.inTrash ? app.t("fm.state.empty.note") : "" }
          anchors.centerIn: parent; width: parent.width - 60; spacing: 8
          opacity: on ? 1 : 0; visible: opacity > 0
          Behavior on opacity { id: veil; NumberAnimation { duration: veil.targetValue > 0 ? Pace.ms(220) : Pace.lit } }
          Glyph { anchors.horizontalCenter: parent.horizontalCenter; text: app.code === "denied" ? "󰌾" : app.code ? "󰀦" : app.query ? "󰍉" : app.inTrash ? "󰩺" : "󰉖"; font.pixelSize: 46; color: Look.faint }
          Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: none.said; color: Look.dim; font.pixelSize: 14 }
          Label { visible: text !== ""; width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; maximumLineCount: 2; text: none.more; color: Look.faint; font.pixelSize: 12 }
          Item { width: 1; height: 2 }
          FileSheet.Key { visible: app.code === "missing" || app.code === "denied"; anchors.horizontalCenter: parent.horizontalCenter; text: app.t("fm.state.home"); onClicked: app.go(app.home, -26) }
        }
        // Only when it takes long enough to be noticed.
        Row {
          anchors.centerIn: parent; spacing: 7; opacity: slow.up ? 1 : 0; visible: opacity > 0
          Behavior on opacity { NumberAnimation { duration: Pace.fade } }
          Timer { id: slow; property bool up: false; readonly property bool want: (reader.waiting || seeking.running) && app.shown.length === 0; onWantChanged: if (want) restart(); else { stop(); up = false } interval: 350; onTriggered: up = true }
          Repeater { model: 3; Rectangle { required property int index; width: 7; height: 7; radius: 3.5; color: Look.dim; SequentialAnimation on opacity { running: slow.up && !Commons.Style.reduceMotion; loops: Animation.Infinite; PauseAnimation { duration: index * 140 } NumberAnimation { from: 0.25; to: 1; duration: 320 } NumberAnimation { to: 0.25; duration: 320 } PauseAnimation { duration: 420 - index * 140 } } } }
        }
        Rectangle { anchors.fill: parent; anchors.margins: 4; radius: 14; color: "transparent"; border.width: 2; border.color: Look.accent; opacity: app.aimed === app.path && app.aimed !== "" && files.target === "" ? 0.7 : 0; Behavior on opacity { NumberAnimation { duration: Pace.tint } } }
        // What letting go would do.
        Rectangle {
          anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 14
          width: aimWord.implicitWidth + 30; height: 32; radius: 16; color: Look.solid; border.width: 1; border.color: Look.line
          opacity: app.aimed !== "" ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Pace.tint } }
          Label { id: aimWord; property string last: ""; anchors.centerIn: parent; text: last; Connections { target: app; function onAimedChanged() { if (app.aimed) aimWord.last = app.aimed === app.trashDir ? app.t("fm.aim.trash") : app.t(app.aimCopy ? "fm.aim.copy" : "fm.aim.move").arg(app.title(app.aimed)) } } }
        }
        FileNews { id: news; anchors.fill: parent; app: app; works: works }
      }

      // the places
      Rectangle { anchors.fill: field; visible: opacity > 0; color: Qt.rgba(0, 0, 0, 0.35); opacity: root.narrow && root.over ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Pace.fade } } MouseArea { anchors.fill: parent; onPressed: root.over = false } }
      Item {
        x: sideAt.value - width; y: deck.height + 1; width: 206; height: foot.y - y; clip: true; visible: sideAt.value > 1
        Rectangle { visible: root.narrow; anchors.fill: parent; color: Look.solid }
        FileSide { anchors.fill: parent; app: app; onAsked: function(x, y, what, thing) { root.summon(x, y, what, thing) } }
        Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Look.line }
      }
      Spring { id: sideAt; target: app.sideOpen ? 206 : 0; kind: Pace.unfold; rest: 0.2 }
      Connections { target: app; function onPathChanged() { root.over = false } }

      // details
      Item {
        id: aside
        readonly property real wide: Math.max(0, open.value)
        Spring { id: open; target: app.details && root.width > 620 ? 264 : 0; kind: Pace.unfold; rest: 0.2 }
        visible: wide > 1; clip: true
        x: root.width - wide; y: deck.height + 1; width: 264; height: foot.y - y
        Rectangle { width: 1; height: parent.height; color: Look.line }
        Column {
          visible: app.paths.length > 0 && app.chosenList.length > 0
          x: 18; y: 18; width: parent.width - 36; spacing: 12
          FileFace { width: parent.width; height: 150; entry: app.chosenList[0] || null; home: app.home; pixels: 256 }
          Label { width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 4; horizontalAlignment: Text.AlignHCenter; text: app.single ? app.single.name : app.t("selected").arg(app.count(app.paths.length)); font.pixelSize: 14; font.weight: Font.DemiBold }
          Repeater {
            model: app.single ? [[app.t("kind"), app.kindOf(app.single)], [app.t("size"), app.single.dir ? "" : app.bytes(app.single.size)], [app.t("modified"), app.when(app.single.time)], [app.t("place"), (app.single.from || app.parentOf(app.single.path)).replace(app.home, "~")]].filter(function(r) { return r[1] !== "" }) : app.paths.length ? [[app.t("size"), root.weight]] : []
            Column { id: fact; required property var modelData; width: parent.width; spacing: 2; Label { text: fact.modelData[0]; font.pixelSize: 11; color: Look.dim } Label { width: parent.width; wrapMode: Text.WrapAnywhere; maximumLineCount: 3; text: fact.modelData[1] } }
          }
          FileSheet.Key { visible: app.paths.length > 0; text: app.t("fm.props"); onClicked: app.showProps(app.paths) }
        }
        Label { visible: !app.paths.length; anchors.centerIn: parent; width: parent.width - 40; wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter; color: Look.faint; text: app.t("fm.details.none") }
      }

      // foot
      readonly property string weight: { var s = 0, l = app.chosenList; for (var i = 0; i < l.length; i++) if (!l[i].dir) s += l[i].size; return app.bytes(s) }
      Item {
        id: foot
        y: parent.height - 30; width: parent.width; height: 30
        Rectangle { width: parent.width; height: 1; color: Look.line }
        Label { id: total; x: 14; height: parent.height; font.pixelSize: 12; color: Look.dim; text: (app.shown.length === 1 ? app.t("item") : app.t("items").arg(app.count(app.shown.length))) + (app.foundMore ? ", " + app.t("fm.found.more") : "") }
        Label { x: total.x + total.implicitWidth + 18; width: Math.max(0, free_.x - x - 14); height: parent.height; font.pixelSize: 12; color: Look.text; text: !app.paths.length ? "" : (app.paths.length === 1 ? app.t("selected.one") : app.t("selected").arg(app.count(app.paths.length))) + (app.chosenList.some(function(e) { return !e.dir }) ? ", " + root.weight : "") }
        Label { id: free_; readonly property var d: app.diskOf(app.path); visible: root.width > 560 && !!d; anchors.right: app.grid ? size.left : parent.right; anchors.rightMargin: 14; height: parent.height; font.pixelSize: 12; color: Look.dim; text: d ? app.t("fm.free").arg(app.bytes(d.free)) : "" }
        Item {
          id: size
          visible: app.grid; anchors.right: parent.right; anchors.rightMargin: 10; width: 118; height: parent.height
          HoverHandler { id: onSize }
          Slide { id: zooms; anchors.fill: parent; value: (app.zoom - 40) / 160; onMoved: function(to) { app.zoom = Math.round(40 + 160 * to) } }
          Tip { visible: onSize.hovered && !zooms.dragging; text: app.t("fm.size"); y: -28 }
        }
      }

      Preview { id: quick; app: app; faceOf: files.faceOf; onPass: function(e) { root.press(e) } }
      // The preview goes along with what is chosen, and away with it.
      Connections { target: app; enabled: quick.open; function onChosenChanged() { Qt.callLater(root.along) } function onPathChanged() { quick.close() } }
      function along() { if (!quick.open) return; if (app.single) quick.follow(app.single); else if (!app.paths.length) quick.close() }

      // ---- the questions
      FileSheet {
        open: app.propsOf.length > 0; wide: 400; tall: about.tall; onDismissed: app.propsOf = []
        FileFacts { id: about; anchors.fill: parent; app: app; property var kept: []; files: kept; Connections { target: app; function onPropsOfChanged() { if (app.propsOf.length) about.kept = app.propsOf } } }
        Press { x: parent.width - 40; y: 12; width: 28; height: 28; radius: 10; tip: "close"; onClicked: app.propsOf = []; Glyph { anchors.fill: parent; text: "󰅖"; font.pixelSize: 14; color: Look.dim } }
      }
      FileNames { app: app; list: app.naming }
      FileWith { app: app; files: app.choosing }
      FileClash { app: app; works: works }
      FileQuestion { app: app; what: app.question }
      FileMenus { id: menus; app: app; property var last: null }
      FileMenu { id: menu }
    }
  }
}
