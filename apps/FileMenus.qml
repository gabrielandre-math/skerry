import QtQuick
import Quickshell

// What each menu of the right button holds. The long ones keep what is used most at hand and the rest in menus inside.
QtObject {
  id: menus
  required property var app
  function t(k) { return app.t(k) }
  function row(g, t, run, k, more) { return Object.assign({ g: g, t: t, run: run, k: k || "" }, more || {}) }
  function of(what, thing) {
    return what === "ground" ? (thing === null ? sidePart() : ground()) : what === "entry" ? entry(thing) : what === "trash" ? trash() : what === "place" ? place(thing) : what === "disk" ? disk(thing)
      : what === "tab" ? tab(thing) : what === "crumb" ? folder(thing) : what === "inside" ? inside(thing) : what === "new" ? fresh() : what === "sort" ? sorting().concat([null, row("󰕰", t("fm.groupBy"), null, "", { sub: grouping() })]) : what === "more" ? more() : what === "back" || what === "ahead" ? past(what) : what === "head" ? columns() : []
  }
  // ---- pieces
  function fresh() {
    var l = [row("󰮝", t("new.folder"), function() { app.create("folder") }, "Ctrl+Shift+N"), null, row("󰈙", t("new.file"), function() { app.create("file", t("new.file") + ".txt") }), row("󰈙", t("fm.new.md"), function() { app.create("file", t("fm.new.note") + ".md") }), row("󰈔", t("fm.new.blank"), function() { app.create("file", t("fm.new.blank")) })]
    if (app.models.length) l = l.concat([null], app.models.map(function(m) { return row("󰻭", m.name.replace(/\.[^.]+$/, ""), function() { app.create("file", m.name, m.path) }) }))
    return l
  }
  function sorting() {
    return (app.inTrash ? [["name", "sort.name"], ["gone", "fm.col.gone"], ["from", "fm.col.from"], ["size", "sort.size"], ["type", "sort.type"]] : [["name", "sort.name"], ["date", "sort.date"], ["type", "sort.type"], ["size", "sort.size"]])
      .map(function(s) { return row("", t(s[1]), function() { app.sortBy(s[0], true) }, "", { on: app.sort === s[0] }) })
      .concat([null, row("", t("fm.up"), function() { app.setReversed(app.falls) }, "", { on: !app.reversed !== app.falls }), row("", t("fm.down"), function() { app.setReversed(!app.falls) }, "", { on: !app.reversed === app.falls })])
  }
  function grouping() {
    return [["", "fm.group.none"], ["kind", "sort.type"], ["date", "sort.date"], ["size", "sort.size"], ["name", "fm.group.letter"]].map(function(g) { return row("", t(g[1]), function() { app.setGroup(g[0]) }, "", { on: app.group === g[0] }) })
  }
  function seeing() {
    return [row("", t("fm.grid"), function() { app.setGrid(true) }, "Ctrl+1", { on: app.grid }), row("", t("fm.list"), function() { app.setGrid(false) }, "Ctrl+2", { on: !app.grid }), null,
      row("", t("fm.bigger"), function() { app.enlarge(1) }, "Ctrl++", { off: !app.grid }), row("", t("fm.smaller"), function() { app.enlarge(-1) }, "Ctrl+-", { off: !app.grid }), null,
      row("", t("hidden"), function() { app.hidden = !app.hidden }, "Ctrl+H", { on: app.hidden }), row("", t("details"), function() { app.details = !app.details }, "Ctrl+I", { on: app.details }), null,
      row("", t("fm.everywhere"), function() { app.viewEverywhere() })]
  }
  function packing() { return [["zip", "ZIP"], ["7z", "7z"], ["tar.zst", "TAR.ZST"], ["tar.gz", "TAR.GZ"]].map(function(p) { return row("󰗄", p[1], function() { app.pack(p[0]) }) }) }
  function packed(n) { return /\.(zip|7z|rar|tar|tgz|tbz2?|txz|tzst|gz|bz2|xz|zst|iso|cab|jar)$/i.test(n) }
  function programs(e) {
    var l = [], seen = {}
    ;[app.openers.usual].concat(app.openers.apps).forEach(function(id) { var p = id ? app.program(id) : null; if (!p || seen[p.id] || l.length > 7) return; seen[p.id] = true; l.push(row("󰏗", p.name + (id === app.openers.usual ? " (" + t("fm.with.usual") + ")" : ""), function() { app.openWith(id, app.paths) }, "", { icon: app.iconOf(p.icon) })) })
    return l.concat([null, row("󰏌", t("fm.with.other"), function() { app.choosing = app.paths.slice() })])
  }
  function places(p) {
    return [row("󰝒", t("openTab"), function() { app.openTab(p) }, "Ctrl+Enter"), row("󰖯", t("fm.window"), function() { app.openWindow(p) }), row("󰞷", t("fm.terminal"), function() { app.terminal(p) })]
  }
  function steps() {
    var l = []
    if (app.canUndo) l.push(row("󰕌", app.undoWord, function() { app.takeBack() }, "Ctrl+Z"))
    if (app.canRedo) l.push(row("󰑎", app.redoWord, function() { app.doAgain() }, "Ctrl+Y"))
    return l
  }
  // ---- one or many files
  function entry(i) {
    var e = app.shown[i], n = app.paths.length, one = n === 1
    if (!e) return []
    if (app.inTrash) return [
      row("󰦛", t("restore"), function() { app.restore(app.paths) }, "Enter"), row("󰈈", t("p.look"), function() { app.look(e) }, t("fm.space"), { off: !one }), null,
      row("󰆐", t("cut"), function() { app.carry(true) }, "Ctrl+X"), row("󰆏", t("copy"), function() { app.carry(false) }, "Ctrl+C"), null,
      row("󰗨", t("fm.erase"), function() { app.erase(app.paths) }, "Del", { crit: true }), row("󰩹", t("fm.empty"), function() { app.empty() }, "", { crit: true }), null,
      row("󰋽", t("fm.props"), function() { app.showProps(app.paths) }, "Alt+Enter")]
    var l = [row("󰏌", t("open"), function() { app.openChosen() }, "Enter")]
    if (one && e.dir) l.push(row("󰉖", t("fm.in"), null, "", { sub: places(e.path) }))
    else if (!app.chosenDirs) l.push(row("󰏗", t("fm.with"), null, "", { sub: function() { return programs(e) } }))
    if (one) l.push(row("󰈈", t("p.look"), function() { app.look(e) }, t("fm.space")))
    if (one && app.query !== "") l.push(row("󰉖", t("fm.reveal"), function() { app.reveal(e.path) }))
    l.push(null, row("󰆐", t("cut"), function() { app.carry(true) }, "Ctrl+X"), row("󰆏", t("copy"), function() { app.carry(false) }, "Ctrl+C"))
    if (one && e.dir) l.push(row("󰆒", t("fm.paste.in"), function() { app.paste(e.path) }, "", { off: !app.pasteable }))
    l.push(row("󰆏", t("fm.twin"), function() { app.duplicate() }, "Ctrl+D"), row("󰘎", one ? t("rename") : t("fm.names.menu"), function() { app.startRename() }, "F2"), null)
    if (one && !e.dir && packed(e.name)) l.push(row("󰗄", t("fm.unpack"), function() { app.unpack() }))
    l.push(row("󰗄", t("fm.pack"), null, "", { sub: packing() }))
    var m = [row("󰌹", t("copyPath"), function() { app.copyPaths() }, "Ctrl+Shift+C"), row("󰌹", t("fm.link"), function() { app.makeLinks() }), row("󰮝", t("fm.gather"), function() { app.gather() })]
    if (one && e.dir) m.push(app.pins.indexOf(e.path) >= 0 ? row("󰤱", t("fm.unpin"), function() { app.unpin(e.path) }) : row("󰐃", t("fm.pin"), function() { app.pin(e.path) }))
    if (one && !e.dir && /\.(png|jpe?g|webp|avif|bmp|gif|mp4|webm|mkv|mov)$/i.test(e.name)) m.push(row("󰸉", t("fm.wall"), function() { app.wall(e.path) }))
    l.push(row("󰇘", t("fm.also"), null, "", { sub: m }))
    if (app.aide) l.push(row("󰭹", t("ask"), function() { app.askAide() }))
    l.push(null, row("󰩺", t("delete"), function() { app.remove() }, "Del"), null, row("󰋽", t("fm.props"), function() { app.showProps(app.paths) }, "Alt+Enter"))
    return l
  }
  // ---- the empty part
  function ground() {
    if (app.inTrash) return [
      row("󰦛", t("fm.restore.all"), function() { app.restoreAll() }, "", { off: !app.entries.length }), row("󰒆", t("selectAll"), function() { app.chooseAll() }, "Ctrl+A", { off: !app.entries.length }), null,
      row("󰈈", t("fm.view"), null, "", { sub: seeing() }), row("󰒺", t("fm.sortBy"), null, "", { sub: sorting() }), null].concat(steps(), [null,
      row("󰩹", t("fm.empty"), function() { app.empty() }, "", { off: !app.entries.length, crit: app.entries.length > 0 })])
    var l = [row("󰮝", t("new.folder"), function() { app.create("folder") }, "Ctrl+Shift+N"), row("󰻭", t("fm.new.sub"), null, "", { sub: fresh().slice(2) }), null,
      row("󰆒", t("paste"), function() { app.paste() }, "Ctrl+V", { off: !app.pasteable }), row("󰌹", t("fm.paste.link"), function() { app.paste("", true) }, "Ctrl+Shift+V", { off: !app.pasteFiles }), null,
      row("󰈈", t("fm.view"), null, "", { sub: seeing() }), row("󰒺", t("fm.sortBy"), null, "", { sub: sorting() }), row("󰕰", t("fm.groupBy"), null, "", { sub: grouping() }), null,
      row("󰒆", t("selectAll"), function() { app.chooseAll() }, "Ctrl+A", { off: !app.shown.length })]
    return l.concat(steps(), [null, row("󰞷", t("terminal"), function() { app.terminal(app.path) }), row("󰋽", t("fm.props"), function() { app.showProps([app.path]) }, "Alt+Enter")])
  }
  function more() {
    var n = app.paths.length, l = []
    if (!app.inTrash) l.push(row("󰆐", t("cut"), function() { app.carry(true) }, "Ctrl+X", { off: !n }), row("󰘎", t("rename"), function() { app.startRename() }, "F2", { off: !n }), row("󰌹", t("copyPath"), function() { app.copyPaths() }, "Ctrl+Shift+C"), null)
    l.push(row("󰒆", t("selectAll"), function() { app.chooseAll() }, "Ctrl+A"), row("󰒆", t("fm.invert"), function() { app.invert() }, "Ctrl+Shift+A"), null)
    l = l.concat(steps(), [null, row("󰈈", t("hidden"), function() { app.hidden = !app.hidden }, "Ctrl+H", { on: app.hidden })])
    if (!app.inTrash) l.push(row("󰞷", t("terminal"), function() { app.terminal(app.path) }), row("󰖯", t("fm.window"), function() { app.openWindow(app.path) }, "Ctrl+N"), null, row("󰋽", t("fm.props"), function() { app.showProps(n ? app.paths : [app.path]) }, "Alt+Enter"))
    return l
  }
  // ---- at the side
  function trash() {
    return [row("󰏌", t("open"), function() { app.go(app.trashDir) }), row("󰝒", t("openTab"), function() { app.openTab(app.trashDir) }), null,
      row("󰦛", t("fm.restore.all"), function() { app.restoreAll() }, "", { off: app.trashCount === 0 }), row("󰩹", t("fm.empty"), function() { app.empty() }, "", { off: app.trashCount === 0, crit: app.trashCount !== 0 })]
  }
  function folder(p) {
    if (p === app.trashDir) return trash()
    return [row("󰏌", t("open"), function() { app.go(p) }, "", { off: p === app.path })].concat(places(p).map(function(r) { r.k = ""; return r }), [null, row("󰆒", t("fm.paste.in"), function() { app.paste(p) }, "", { off: !app.pasteable }), row("󰌹", t("copyPath"), function() { Quickshell.clipboardText = p }),
      app.pins.indexOf(p) >= 0 ? row("󰤱", t("fm.unpin"), function() { app.unpin(p) }) : app.places.some(function(x) { return x.path === p }) || p === "/" ? null : row("󰐃", t("fm.pin"), function() { app.pin(p) }), null, row("󰋽", t("fm.props"), function() { app.showProps([p]) })])
  }
  function place(it) {
    var l = folder(it.path)
    if (it.pin) { var at = app.pins.indexOf(it.path); l.splice(l.length - 2, 0, row("󰅃", t("fm.pin.up"), function() { app.movePin(at, -1) }, "", { off: at === 0 }), row("󰅀", t("fm.pin.down"), function() { app.movePin(at, 1) }, "", { off: at === app.pins.length - 1 })) }
    return l
  }
  function disk(d) {
    if (!d.path) return [row("󰏌", t("fm.mount"), function() { app.mount(d, true) })]
    var l = folder(d.path)
    if (!d.root) { l.push(null, row("󰅖", t("fm.unmount"), function() { app.unmount(d) })); if (d.plug) l.push(row("󰇪", t("fm.eject"), function() { app.eject(d) })) }
    return l
  }
  function sidePart() { return [row("󰐃", t("fm.pin.here"), function() { app.pin(app.path) }, "", { off: app.inTrash || app.pins.indexOf(app.path) >= 0 || app.places.some(function(x) { return x.path === app.path }) }), row("", t("hidden"), function() { app.hidden = !app.hidden }, "Ctrl+H", { on: app.hidden }), null, row("", t("fm.side"), function() { app.turnSide() }, "Ctrl+B", { on: app.sideOpen })] }
  // ---- at the top
  function tab(i) {
    var it = app.tabs[i], many = app.tabs.length > 1
    return [row("󰐕", t("fm.tab.new"), function() { app.openTab(app.path) }, "Ctrl+T"), row("󰆏", t("fm.tab.twin"), function() { app.openTab(it.path) }), row("󰖯", t("fm.tab.out"), function() { app.openWindow(it.path); app.closeTab(i) }, "", { off: !many }), null,
      row("󰕌", t("fm.tab.again"), function() { app.reopenTab() }, "Ctrl+Shift+T", { off: !app.closed.length }), null, row("󰅖", t("fm.tab.close"), function() { app.closeTab(i) }, "Ctrl+W"), row("", t("fm.tab.others"), function() { app.closeOthers(i) }, "", { off: !many })]
  }
  property var within: []
  function inside(p) { return !within.length ? [row("", t("fm.nofolders"), null, "", { off: true })] : within.slice(0, 400).map(function(n) { var to = (p === "/" ? "" : p) + "/" + n; return row("󰉋", n, function() { app.go(to) }, "", { on: app.trail.indexOf(to) >= 0 }) }) }
  function past(way) { var c = app.tabs[app.current], l = way === "back" ? c.back.slice().reverse() : c.ahead; return l.slice(0, 14).map(function(p, i) { return row("󰉋", app.title(p), function() { app.goMany(way, i + 1) }) }) }
  function columns() { return sorting().concat([null, row("", t("fm.col.reset"), function() { app.resetColumns() })]) }
}
