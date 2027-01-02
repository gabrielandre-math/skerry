pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "Parse.js" as Parse
import "."

// What is kept on the desktop besides the to-dos and the calendar, and the one door by which the assistant sees and
// changes the gadgets. Everything that goes through it is the person's own, and can be undone by hand.
Singleton {
  id: keep
  property var counts: []
  property var habits: []
  property var zones: []
  property var boards: []
  // Minutes of focus by day.
  property var focus: ({})
  property bool ready: false
  FileView {
    id: file
    path: Quickshell.env("HOME") + "/.local/state/skerry/gadgets.json"; printErrors: false; blockLoading: true; atomicWrites: true
  }
  Component.onCompleted: {
    try { var d = JSON.parse(file.text() || "{}"); ["counts", "habits", "zones", "boards"].forEach(function(k) { if (Array.isArray(d[k])) keep[k] = d[k] }); if (d.focus) focus = d.focus } catch (e) {}
    ready = true
    if (zones.length) clocks.running = true
  }
  function save() { if (ready) file.setText(JSON.stringify({ counts: counts, habits: habits, zones: zones, boards: boards, focus: focus }, null, 1) + "\n") }

  function flat(s) { return Parse.plain(s || "").toLowerCase().trim() }
  // By the whole name first, and then by a piece of it.
  function find(list, what, key) {
    var w = flat(what); if (!w) return null
    return list.find(function(o) { return flat(o[key]) === w }) || list.find(function(o) { return flat(o[key]).indexOf(w) >= 0 }) || null
  }
  function dayOk(d) { return /^\d{4}-\d{2}-\d{2}$/.test(d || "") ? d : "" }
  function timeOk(t) { return /^([01]\d|2[0-3]):[0-5]\d$/.test(t || "") ? t : "" }
  function daysTo(day) { var a = new Date(Store.today + "T12:00"), b = new Date(day + "T12:00"); return Math.round((b - a) / 86400000) }
  function stamp(day, time) { return new Date(day + "T" + (time || "00:00")).getTime() }

  // ---- to-dos. The day written in one is read by Sense; a day of its own, from the assistant, comes before it.
  function addTodo(text, day, time) {
    var said = String(text || "").trim(); if (!said) return null
    var one = { id: Math.max(Date.now(), Store.todos.reduce(function(a, t) { return Math.max(a, t.id) }, 0) + 1), text: said.slice(0, 200), done: false }, t = timeOk(time), d = dayOk(day) || (t ? Store.today : "")
    if (d) { one.day = d; if (t) one.time = t }
    Store.todos = [one].concat(Store.todos); Store.save()
    return one
  }
  function turnTodo(id, done) { Store.todos = Store.todos.map(function(t) { return t.id === id ? Object.assign({}, t, { done: done === undefined ? !t.done : done }) : t }); Store.save(); if (Store.todos.some(function(t) { return t.id === id && t.done })) Knock.play("success") }
  function dropTodo(id) { Store.todos = Store.todos.filter(function(t) { return t.id !== id }); Store.save() }
  function clearTodos() { Store.todos = Store.todos.filter(function(t) { return !t.done }); Store.save() }
  // One notice for each to-do with an hour, even if the minute itself was missed.
  Connections {
    target: Store
    function onNowChanged() {
      var at = Date.now(), due = Sense.todos.filter(function(t) { return t.due && t.due.time && at >= keep.stamp(t.due.day, t.due.time) && at - keep.stamp(t.due.day, t.due.time) < 3600000 && !Store.todos.some(function(o) { return o.id === t.id && o.told }) })
      if (!due.length) return
      var ids = due.map(function(t) { return t.id })
      Store.todos = Store.todos.map(function(t) { return ids.indexOf(t.id) >= 0 ? Object.assign({}, t, { told: true }) : t }); Store.save()
      due.forEach(function(t) { Quickshell.execDetached(["omarchy-notification-send", "-g", "󰄲", t.text, t.due.time]) })
    }
    function onTimerChanged() {
      var was = keep.ran; keep.ran = Store.timer
      if (!was || !was.focus || Store.timer && Store.timer.end === was.end) return
      var done = Math.round((was.total - Math.max(0, (was.end - Date.now()) / 1000)) / 60); if (done < 5) return
      var f = {}; Object.keys(keep.focus).sort().slice(-60).forEach(function(k) { f[k] = keep.focus[k] }); f[Store.today] = (f[Store.today] || 0) + done; keep.focus = f; keep.save()
    }
  }
  property var ran: Store.timer
  readonly property int focused: focus[Store.today] || 0

  // ---- days until something
  readonly property var ahead: counts.filter(function(c) { return daysTo(c.day) >= 0 }).sort(function(a, b) { return a.day < b.day ? -1 : 1 })
  function addCount(text, day) {
    var e = Parse.event(text, new Date(), "", Store.days), d = dayOk(day) || (e.title !== String(text).trim() ? e.day : ""); if (!e.title || !d || daysTo(d) < 0) return false
    counts = counts.filter(function(c) { return flat(c.title) !== flat(e.title) && daysTo(c.day) >= -1 }).concat([{ id: Date.now(), title: e.title.slice(0, 60), day: d }]).slice(-20); save(); return true
  }
  function dropCount(id) { counts = counts.filter(function(c) { return c.id !== id }); save() }

  // ---- habits
  function addHabit(text) { var t = String(text || "").trim().slice(0, 40); if (!t || habits.length >= 6 || habits.some(function(h) { return flat(h.title) === flat(t) })) return false; habits = habits.concat([{ id: Date.now(), title: t, days: [] }]); save(); return true }
  function markHabit(id, day, yes) {
    habits = habits.map(function(h) { if (h.id !== id) return h; var has = h.days.indexOf(day) >= 0, want = yes === undefined ? !has : yes; return Object.assign({}, h, { days: (want ? h.days.filter(function(d) { return d !== day }).concat([day]) : h.days.filter(function(d) { return d !== day })).sort().slice(-400) }) }); save()
  }
  function dropHabit(id) { habits = habits.filter(function(h) { return h.id !== id }); save() }
  // Today still open does not break it.
  function streak(h) { var d = new Date(Store.today + "T12:00"), n = 0; if (h.days.indexOf(Store.today) < 0) d = Parse.addDays(d, -1); while (h.days.indexOf(Parse.dayKey(d)) >= 0) { n++; d = Parse.addDays(d, -1) } return n }

  // ---- the hour somewhere else. The system knows the zones, summer time included.
  readonly property var aliases: ({ "nova york": "America/New_York", "new york": "America/New_York", "londres": "Europe/London", "toquio": "Asia/Tokyo", "paris": "Europe/Paris", "berlim": "Europe/Berlin", "roma": "Europe/Rome", "lisboa": "Europe/Lisbon", "pequim": "Asia/Shanghai", "beijing": "Asia/Shanghai", "china": "Asia/Shanghai", "japao": "Asia/Tokyo", "japan": "Asia/Tokyo", "india": "Asia/Kolkata", "sao francisco": "America/Los_Angeles", "san francisco": "America/Los_Angeles", "california": "America/Los_Angeles", "rio de janeiro": "America/Sao_Paulo", "brasilia": "America/Sao_Paulo", "cidade do mexico": "America/Mexico_City", "seul": "Asia/Seoul", "moscou": "Europe/Moscow", "cingapura": "Asia/Singapore", "miami": "America/New_York", "boston": "America/New_York", "washington": "America/New_York", "seattle": "America/Los_Angeles" })
  property var shifts: ({})
  FileView { id: atlas; path: "/usr/share/zoneinfo/zone.tab"; preload: false; blockLoading: true; printErrors: false }
  function known(name, zone) {
    var all = atlas.text().split("\n").filter(function(l) { return l && l[0] !== "#" }).map(function(l) { return l.split("\t")[2] || "" }), city = flat(name).replace(/\s+/g, "_")
    return all.find(function(z) { return z === zone }) || aliases[flat(name)] || all.find(function(z) { return z.toLowerCase().split("/").pop() === city }) || ""
  }
  function addZone(text, zone) {
    var name = String(text || "").trim().slice(0, 30); if (!name || zones.length >= 4) return false
    var z = known(name, zone); lost = z ? "" : name; if (!z) return false
    zones = zones.filter(function(o) { return flat(o.name) !== flat(name) }).concat([{ name: name, zone: z }]); save(); clocks.running = true
    return true
  }
  function dropZone(name) { zones = zones.filter(function(z) { return z.name !== name }); save() }
  // The place that was asked for and is not known.
  property string lost: ""
  Process { id: clocks; command: ["bash", "-c", "for z; do echo \"$z $(TZ=$z date +%z)\"; done", "bash"].concat(keep.zones.map(function(z) { return z.zone })); stdout: StdioCollector { onStreamFinished: { var s = {}; text.split("\n").forEach(function(l) { var m = /^(\S+) ([+-])(\d\d)(\d\d)$/.exec(l); if (m) s[m[1]] = (m[2] === "-" ? -1 : 1) * (Number(m[3]) * 60 + Number(m[4])) }); keep.shifts = s } } }
  Timer { interval: 3600000; repeat: true; running: keep.zones.length > 0; onTriggered: clocks.running = true }

  // ---- what the assistant puts together: words and figures, under a name
  function putBoard(title, text, shows, at) {
    var t = String(title || "").trim().slice(0, 40); if (!t || !text && !(shows || []).length) return false
    var old = boards.find(function(b) { return flat(b.title) === flat(t) }), one = { id: old ? old.id : String(Date.now()), title: old ? old.title : t, text: String(text || "").slice(0, 600), shows: (shows || []).filter(function(f) { return f && (f.kind === "table" ? f.columns && f.rows : f.line || f.points && f.points.length > 1 && f.points.every(function(p) { return p.values && p.values.length })) }).slice(0, 2), at: at || Math.floor(Date.now() / 1000) }
    if (!old && boards.length >= 6) return false
    boards = old ? boards.map(function(b) { return b.id === old.id ? one : b }) : boards.concat([one]); save()
    if (!old) Gadgets.put("board:" + one.id)
    return true
  }
  function dropBoard(id) { Gadgets.drop("board:" + id); boards = boards.filter(function(b) { return b.id !== id }); save() }

  // ---- the note
  FileView { id: note; path: Quickshell.env("HOME") + "/.local/state/skerry/note.txt"; printErrors: false; blockLoading: true; atomicWrites: true }
  function write(text, more) { note.reload(); var was = note.text().trim(); note.setText(more && was ? was + "\n" + text : text); return true }

  // ---- the door
  function put(id) { if (!Gadgets.of(id)) return false; Gadgets.put(id); return true }
  function on(one, what) { if (!one) return false; what(one); return true }
  readonly property var deeds: ({
    todo_add: function(a) { return !!addTodo(a.what, a.day, a.time) },
    todo_done: function(a) { return on(find(Store.todos.filter(function(t) { return !t.done }), a.what, "text"), function(t) { turnTodo(t.id, true) }) },
    todo_drop: function(a) { return on(find(Store.todos, a.what, "text"), function(t) { dropTodo(t.id) }) },
    event_add: function(a) { var e = Store.addEvent(a.what, dayOk(a.day) || Store.today); if (!e) return false; var d = dayOk(a.day), t = timeOk(a.time); if (d || t) { Store.events = Store.events.map(function(x) { return x.id === e.id ? Object.assign({}, x, d ? { day: d } : {}, t ? { time: t } : {}) : x }); Store.save() } return true },
    event_drop: function(a) { var d = dayOk(a.day); return on(find(Store.events.filter(function(e) { return e.day >= Store.today && (!d || e.day === d) }), a.what, "title"), function(e) { Store.removeEvent(e.id) }) },
    note_add: function(a) { return !!a.what && write(a.what, true) },
    note_write: function(a) { return write(a.what || "", false) },
    focus_start: function(a) { Store.startTimer(Math.max(1, Math.min(240, a.minutes || 25)), true); return true },
    timer_start: function(a) { Store.startTimer(Math.max(1, Math.min(720, a.minutes || 5)), false); return true },
    timer_stop: function() { if (!Store.timer) return false; Store.stopTimer(); return true },
    count_add: function(a) { return addCount(a.what, a.day) && put("count") },
    count_drop: function(a) { return on(find(counts, a.what, "title"), function(c) { dropCount(c.id) }) },
    habit_add: function(a) { return addHabit(a.what) && put("habits") },
    habit_mark: function(a) { return on(find(habits, a.what, "title"), function(h) { markHabit(h.id, dayOk(a.day) || Store.today, true) }) },
    habit_drop: function(a) { return on(find(habits, a.what, "title"), function(h) { dropHabit(h.id) }) },
    zone_add: function(a) { return addZone(a.what, a.zone) && put("world") },
    zone_drop: function(a) { return on(find(zones, a.what, "name"), function(z) { dropZone(z.name) }) },
    gadget_put: function(a) { return put(a.what) },
    gadget_drop: function(a) { if (!Gadgets.has(a.what)) return false; var d = Store.desks[Store.homeScreen]; if (d && d.visible) d.drop(a.what); else Gadgets.drop(a.what); return true },
    board_put: function(a) { return putBoard(a.what, a.text, a.shows, a.at) },
    board_drop: function(a) { return on(find(boards, a.what, "title"), function(b) { dropBoard(b.id) }) }
  })
  function act(line) { var a; try { a = JSON.parse(line) } catch (e) { return "bad" } var f = deeds[a.do]; if (!f) return "unknown"; try { return f(a) ? "ok" : "none" } catch (e) { console.warn("gadgets:", e); return "bad" } }
  function facts() {
    return JSON.stringify({
      on: Gadgets.list.filter(Gadgets.has), can: Gadgets.kinds.map(function(k) { return k.id }).filter(function(id) { return !Gadgets.has(id) }),
      todos: Sense.todos.slice(0, 30).map(function(t) { return { text: t.text, done: t.done, day: t.due ? t.due.day : "", time: t.due ? t.due.time : "", late: !!t.due && t.due.late } }),
      events: Store.events.filter(function(e) { return e.day >= Store.today }).sort(function(a, b) { return a.day + (a.time || "") < b.day + (b.time || "") ? -1 : 1 }).slice(0, 20).map(function(e) { return { title: e.title, day: e.day, time: e.time || "" } }),
      timer: Store.timer ? { left: Math.ceil(Store.left / 60), focus: Store.timer.focus } : null, focused: focused,
      counts: ahead.map(function(c) { return { title: c.title, day: c.day, left: daysTo(c.day) } }),
      habits: habits.map(function(h) { return { title: h.title, today: h.days.indexOf(Store.today) >= 0, streak: streak(h) } }),
      zones: zones, boards: boards.map(function(b) { return { title: b.title, at: b.at } }), now: Hints.all.slice(0, 4).map(function(h) { return h.title + ": " + h.line })
    })
  }
  IpcHandler {
    target: "gadgets"
    function facts(): string { return keep.facts() }
    function act(line: string): string { return keep.act(line) }
  }
}
