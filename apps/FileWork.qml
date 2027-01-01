import QtQuick
import Quickshell
import Quickshell.Io
import "Kit"

// Everything that touches files: many jobs at once, each with its progress, its way to stop and its questions, and the two
// piles of what can be undone and done again.
Scope {
  id: works
  required property string tool
  property var undo: []
  property var redo: []
  // The jobs that are running, the newest last: { id, kind, n, at, of, done, all, name, began, rate, slow }
  property var jobs: []
  property var hands: ({})
  property int serial: 0
  readonly property bool busy: jobs.length > 0
  // The question that waits for the person, and those behind it.
  property var asks: []
  // kind, the answer, and whether it was an undo or a redo.
  signal finished(string kind, var result, string way, int n)

  // what: { kind, n: how many, after: function(result), way: "" | "undo" | "redo" }
  function run(args, what) {
    var id = ++serial, w = what || {}
    jobs = jobs.concat([{ id: id, kind: w.kind || args[0], n: w.n || 0, at: 0, of: 0, done: 0, all: 0, name: "", began: Date.now(), rate: 0, slow: false, stopping: false }])
    hands[id] = hand.createObject(works, { job: id, args: args, what: w, kind: w.kind || args[0] })
    return id
  }
  function patch(id, with_) { jobs = jobs.map(function(j) { return j.id === id ? Object.assign({}, j, with_) : j }) }
  function stop(id) { var h = hands[id]; if (!h) return; patch(id, { stopping: true }); asks = asks.filter(function(a) { return a.job !== id }); h.say("stop") }
  function stopAll() { jobs.forEach(function(j) { stop(j.id) }) }
  function answer(word, all) { var a = asks[0]; if (!a) return; asks = asks.slice(1); var h = hands[a.job]; if (word === "stop") { stop(a.job); return } if (h) h.say(word + (all ? " all" : "")) }
  function take(way) {
    var pile = way === "undo" ? undo : redo
    if (!pile.length) return
    var u = pile[pile.length - 1]
    if (way === "undo") undo = undo.slice(0, -1); else redo = redo.slice(0, -1)
    run(u.args, { kind: u.kind, n: u.n, way: way })
  }
  function keep(pile, u) { return pile.concat([u]).slice(-40) }
  function done(h, r) {
    var j = jobs.filter(function(x) { return x.id === h.job })[0]
    jobs = jobs.filter(function(x) { return x.id !== h.job }); asks = asks.filter(function(a) { return a.job !== h.job })
    delete hands[h.job]
    var way = h.what.way || ""
    // What was done half way can be undone too.
    if (r.undo && r.undo.length) {
      var u = { args: r.undo, kind: h.kind, n: h.what.n || (r.made || []).length }
      if (way === "undo") redo = keep(redo, u)
      else { undo = keep(undo, u); if (way === "") redo = [] }
    }
    // Only what took long enough to look away is told by ear; the helper decides whether it is heard.
    if (r.ok ? j && j.slow : r.code !== "stopped") sound(r.ok ? "copy" : "error")
    if (h.what.after && (r.ok || (r.made || []).length)) h.what.after(r)
    finished(h.kind, r, way, h.what.n || (r.made || []).length)
    h.destroy()
  }
  // Straight to the helper: the Store would bring all that the desktop keeps an eye on into this window.
  function sound(name) { if (Look.prefs.sounds === true) Quickshell.execDetached([tool, "sound", name, Qt.resolvedUrl("Kit/sons").toString().replace("file://", "")]) }
  Component {
    id: hand
    Scope {
      id: h
      required property int job
      required property var args
      required property var what
      required property string kind
      property var last: null
      property real markAt: 0
      property real markTime: Date.now()
      property real rate: 0
      function say(w) { if (p.running) p.write(w + "\n") }
      Process {
        id: p
        command: [works.tool, "files", "live"]
        running: true; stdinEnabled: true
        onStarted: write(JSON.stringify(h.args) + "\n")
        stdout: SplitParser {
          onRead: function(line) {
            var d
            try { d = JSON.parse(line) } catch (e) { return }
            if (d.ok !== undefined) { h.last = d; return }
            if (d.ask) { works.asks = works.asks.concat([Object.assign({ job: h.job }, d.ask)]); return }
            var now = Date.now(), dt = (now - h.markTime) / 1000
            if (dt > 0.4) { var r = (d.at - h.markAt) / dt; h.rate = h.rate ? h.rate * 0.7 + r * 0.3 : r; h.markAt = d.at; h.markTime = now }
            works.patch(h.job, { at: d.at, of: d.of, done: d.done, all: d.all, name: d.name || "", rate: h.rate })
          }
        }
        onExited: Qt.callLater(function() { works.done(h, h.last || { ok: false, made: [], undo: [], code: "other", error: "", about: "" }) })
      }
      // Quick ones never show a card.
      Timer { interval: 450; running: true; onTriggered: works.patch(h.job, { slow: true }) }
    }
  }
}
