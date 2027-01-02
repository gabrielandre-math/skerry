pragma Singleton
import QtQuick
import "."
import "Parse.js" as Parse

// What a gadget says beside its numbers: one sentence about its own subject, and only when there is something to know.
QtObject {
  id: sense
  readonly property color hot: Look.pale ? Qt.tint(Look.warn, Qt.alpha(Look.text, 0.45)) : Look.warn
  readonly property string hour: Qt.formatTime(Store.now, "HH:mm")
  function minutes(time) { var p = time.split(":"); return Number(p[0]) * 60 + Number(p[1]) }

  // ---- the sky: what changes in the next hours, the rain first
  readonly property color wet: Look.pale ? "#2f7fd6" : "#6db3ff"
  function tone(name) { return name === "rain" || name === "storm" || name === "snow" ? wet : Look.warn }
  function falls(code, chance) { var s = Store.weatherSymbol(code, 12); return (s === "rain" || s === "storm" || s === "snow") && chance >= 50 ? s : "" }
  readonly property string sky: {
    var w = Store.weather
    if (!w || !w.hours || !w.days || !w.days[0]) return ""
    var h = Store.now.getHours(), t = Number(w.t)
    var next = w.hours.filter(function(e) { return e.d > Store.today || e.d === Store.today && e.h > h })
    var rest = next.filter(function(e) { return e.d === Store.today })
    function say(key, a, b) { return Store.t("g.sky." + key).replace("%1", a).replace("%2", b) }
    // 176 is rain somewhere near, not here.
    if (Number(w.c) !== 176 && falls(w.c, 100)) {
      var dry = next.find(function(e) { return !sense.falls(e.c, Number(e.r)) })
      return dry && dry.d === Store.today ? say("stops", dry.h) : say("lasts")
    }
    var wet = next.slice(0, 5).find(function(e) { return sense.falls(e.c, Number(e.r)) })
    if (wet) return say(falls(wet.c, 100) + (wet.d === Store.today ? "" : ".tomorrow"), wet.h)
    var low = rest.reduce(function(a, e) { return !a || Number(e.t) < Number(a.t) ? e : a }, null), high = rest.reduce(function(a, e) { return !a || Number(e.t) > Number(a.t) ? e : a }, null)
    if (h >= 8 && h < 15 && Number(w.days[0].uv) >= 8 && /^(sun|partly)$/.test(Store.weatherSymbol(w.c, h))) return say("sun", w.days[0].uv)
    if (high && Number(high.t) - t >= 6) return say("warms", high.t, high.h)
    if (low && t - Number(low.t) >= 6) return say("cools", low.t, low.h)
    var then = w.days[1]
    if (h >= 17 && then && w.days[0].d === Store.today && Math.abs(then.hi - w.days[0].hi) >= 4) return say(Number(then.hi) > Number(w.days[0].hi) ? "warmer" : "cooler", then.hi)
    return ""
  }

  // ---- the agenda: what was written here and what the assistant brought, in one line of time
  readonly property var dates: {
    var mine = Store.events.map(function(e) { return { day: e.day, time: e.time || "", title: e.title, own: true, id: e.id, said: "", url: "" } })
    var brought = Services.matters.filter(function(i) { return i.service === "google-calendar" }).map(function(i) { var s = i.start || ""; return { day: s.slice(0, 10), time: s.slice(11, 16), title: i.title, own: false, said: i.when || "", url: i.url || "" } })
    return mine.concat(brought).sort(function(a, b) { return (a.day || "9") + (a.time || "") < (b.day || "9") + (b.time || "") ? -1 : 1 })
  }
  // One that began a moment ago is still the one that matters.
  readonly property var coming: {
    var n = minutes(hour)
    return dates.filter(function(e) { return !e.day || e.day > Store.today || e.day === Store.today && (!e.time || sense.minutes(e.time) > n - 15) })
  }
  function until(e) {
    if (!e || e.day !== Store.today || !e.time) return ""
    var left = minutes(e.time) - minutes(hour)
    return left <= 0 ? Store.t("g.agenda.now") : left < 60 ? Store.t("g.agenda.in").replace("%1", left) : ""
  }
  // Two at the same time, today or tomorrow: better known now than then.
  readonly property var clash: {
    var all = coming.filter(function(e) { return e.time && e.day <= Parse.dayKey(Parse.addDays(Store.now, 1)) })
    for (var i = 1; i < all.length; i++) if (all[i].day === all[i - 1].day && all[i].title !== all[i - 1].title && minutes(all[i].time) - minutes(all[i - 1].time) < 15) return all[i]
    return null
  }
  function marked(day) { return dates.some(function(e) { return e.day === day }) }

  // ---- to-dos: a day written in one counts from when it was written
  function due(one) {
    var e = one.day ? { day: one.day, time: one.time || "" } : Parse.event(one.text, new Date(one.id), "-", Store.days)
    if (e.day === "-") { if (!e.time) return null; e.day = Parse.dayKey(new Date(one.id)) }
    return { day: e.day, time: e.time, late: e.day < Store.today || e.day === Store.today && e.time !== "" && e.time < hour, today: e.day === Store.today }
  }
  function dueText(d) {
    if (!d) return ""
    if (d.today) return d.time || Store.t("g.agenda.today")
    if (d.late) return Store.t("g.todos.late")
    if (d.day === Parse.dayKey(Parse.addDays(Store.now, 1))) return Store.t("g.todos.tomorrow")
    var p = d.day.split("-"), when = new Date(Number(p[0]), Number(p[1]) - 1, Number(p[2]))
    return Store.locale.toString(when, (when - Store.now) / 86400000 < 6 ? "ddd" : Store.dateForm)
  }
  readonly property var todos: {
    var open = [], loose = [], done = []
    Store.todos.forEach(function(t) { var d = t.done ? null : sense.due(t); (t.done ? done : d ? open : loose).push({ id: t.id, text: t.text, done: t.done, due: d }) })
    open.sort(function(a, b) { var x = a.due.day + (a.due.time || "99"), y = b.due.day + (b.due.time || "99"); return x < y ? -1 : x > y ? 1 : 0 })
    // What is for later does not go before what has no day.
    return open.filter(function(t) { return t.due.late || t.due.today }).concat(loose, open.filter(function(t) { return !t.due.late && !t.due.today }), done)
  }

  // ---- the computer: who is behind a number that is high
  readonly property real memory: Store.memUsed / Store.memTotal * 100
  readonly property real disk: (1 - Store.diskFree / Store.diskTotal) * 100
  readonly property string strain: disk >= 95 ? "disk" : memory >= 82 ? "memory" : Store.cpuTemp >= 80 || Store.cpu >= 85 ? "work" : disk >= 88 ? "disk" : ""
  onStrainChanged: if (strain && strain !== "disk") settle.restart()
  // A moment of work is not news.
  property string held: ""
  readonly property Timer settle: Timer { interval: 20000; onTriggered: { sense.held = sense.strain; if (sense.held) Services.recall(true) } }
  readonly property string busiest: { var top = (Services.past.apps || []).reduce(function(a, p) { return !a || p[1] > a[1] ? p : a }, null); return strain === "work" && held === strain && top && top[1] > 0.3 ? top[0] : "" }
  readonly property string load: {
    if (strain === "disk") return Store.t("g.load.left").replace("%1", Math.round(Store.diskFree / 1e9))
    if (!strain || strain !== held) return ""
    var all = Services.past.apps || [], k = strain === "memory" ? 2 : 1, top = all.reduce(function(a, p) { return !a || p[k] > a[k] ? p : a }, null)
    if (!top || !(top[k] > (k === 2 ? 800 : 0.3))) return ""
    return Store.t(k === 2 ? "g.load.holds" : "g.load.works").replace("%1", top[0]).replace("%2", Store.locale.toString(top[2] / 1000, "f", 1))
  }
}
