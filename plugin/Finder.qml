import QtQuick
import Quickshell
import Quickshell.Io
import "."
import "Parse.js" as Parse

// What an entry in the search leads to: apps, sums, commands, files, the web.
Item {
  id: finder
  visible: false
  property string query: ""
  property int cursor: 0
  property var files: []
  readonly property bool searching: query.length > 0
  signal done()
  onQueryChanged: { cursor = 0; files = []; if (query.length >= 3) wait.restart(); else wait.stop() }
  function step(d) { cursor = Math.max(0, Math.min(results.length - 1, cursor + d)) }

  function plain(s) { return String(s || "").normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase() }
  function score(entry, q) { var here = Store.called(entry); return Math.max(rate(entry, plain(here), q), here === entry.name ? 0 : rate(entry, plain(entry.name), q)) }
  function rate(entry, name, q) {
    if (name === q) return 100
    if (name.indexOf(q) === 0) return 90 - Math.min(20, name.length / 4)
    if (name.split(/[\s\-_.]+/).some(function(w) { return w.indexOf(q) === 0 })) return 70
    if (name.indexOf(q) >= 0) return 50
    if (plain(entry.genericName).indexOf(q) >= 0) return 35
    if ((entry.keywords || []).some(function(k) { return plain(k).indexOf(q) === 0 })) return 30
    return 0
  }

  readonly property var results: {
    if (!searching) return []
    var q = plain(query), out = [], m
    var value = Parse.sum(query)
    if (value !== null) out.push({ group: "calc", glyph: "󰃬", name: String(value), detail: Store.t("calc.copy"), run: function() { Quickshell.clipboardText = String(value) } })
    if ((m = /^(?:timer|foco|focus)\s+(\d{1,3})$/i.exec(query)) && Number(m[1]) > 0) {
      var focus = !/^timer/i.test(query), mins = Number(m[1])
      out.push({ group: "command", glyph: focus ? "󰓾" : "󰔟", name: Store.t(focus ? "focus" : "timer") + " " + Store.t("minutes").arg(mins), detail: "", run: function() { Store.startTimer(mins, focus) } })
    }
    var sites = { yt: ["YouTube", "https://www.youtube.com/results?search_query="], gh: ["GitHub", "https://github.com/search?q="], maps: ["Google Maps", "https://www.google.com/maps/search/"] }
    if ((m = /^(yt|gh|maps)\s+(.+)$/i.exec(query))) {
      var site = sites[m[1].toLowerCase()], what = m[2]
      out.push({ group: "command", glyph: "󰖟", name: what, detail: site[0], run: function() { finder.web(site[1] + encodeURIComponent(what)) } })
    }
    var found = Store.apps.map(function(e) { return { e: e, s: finder.score(e, q) + (Store.recent.indexOf(e.id) >= 0 ? 6 : 0) } }).filter(function(x) { return x.s > 6 })
    found.sort(function(a, b) { return b.s - a.s })
    found.slice(0, 5).forEach(function(x) { out.push({ group: "apps", entry: x.e, name: Store.called(x.e), detail: x.e.genericName || "", run: function() { Store.launch(x.e) } }) })
    files.forEach(function(f) { out.push({ group: "files", glyph: /\/$/.test(f) ? "󰉋" : "󰈔", name: f.replace(/\/$/, "").split("/").pop(), detail: f.replace(Store.home, "~"), run: function() { Quickshell.execDetached(["xdg-open", f]) } }) })
    // What reads as a question or an order goes to the assistant first; a name still finds a program.
    if (Services.on) {
      var words = query.split(/\s+/).length, mine = { group: "assistant", sigil: true, name: query, detail: Store.t("as.ask"), run: function() { Services.send(finder.query); Store.talk() } }
      if (value === null && (/\?$/.test(query) || words > 3 || (words > 2 && !out.length))) out.unshift(mine); else if (query.length > 2) out.push(mine)
    }
    out.push({ group: "web", glyph: "󰖟", name: query, detail: Store.t("web.search"), run: function() { finder.web((/^https:\/\//.test(Look.prefs.search || "") ? Look.prefs.search : Look.defaults.search) + encodeURIComponent(finder.query)) } })
    return out
  }
  function web(url) { Quickshell.execDetached(["xdg-open", url]) }
  function choose(i) { var r = results[i]; if (!r) return; r.run(); done() }

  Timer { id: wait; interval: 160; onTriggered: { fd.running = false; fd.asked = finder.query; fd.running = true } }
  Process {
    id: fd
    property string asked: ""
    command: ["timeout", "2", "fd", "--ignore-case", "--fixed-strings", "--max-depth", "6", "--max-results", "5", "--exclude", "node_modules", "--", asked, Store.home]
    stdout: StdioCollector { onStreamFinished: if (fd.asked === finder.query) finder.files = text.split("\n").filter(Boolean) }
  }
}
