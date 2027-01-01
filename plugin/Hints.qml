pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.UPower
import "."

// What deserves a look now, from what is already known here: no model, no network, and nothing that runs by itself.
Singleton {
  id: hints
  function t(k, a, b) { return Store.t("g.now." + k).replace("%1", a === undefined ? "" : a).replace("%2", b === undefined ? "" : b) }
  function panel(name) { return function(item) { Store.visit(name, item, Store.homeScreen, 0) } }
  function app(what) { return function() { Store.run("uwsm-app -- $HOME/.local/bin/" + what) } }
  function span(m) { return m < 60 ? m + " min" : Math.floor(m / 60) + " h" + (m % 60 ? " " + m % 60 : "") }

  // What has an hour, from today on. One that began a moment ago is still the one that matters.
  readonly property var events: Sense.coming.filter(function(e) { return e.time && e.day })
  function until(e) { return Math.round((Keep.stamp(e.day, e.time) - Store.now.getTime()) / 60000) }

  // ---- what runs on a battery: the lowest first
  readonly property var cells: (UPower.devices ? UPower.devices.values : []).filter(function(d) { return d && d.ready && d.isPresent && d.type !== UPowerDeviceType.LinePower && d.percentage > 0 && !(UPower.displayDevice && d === UPower.displayDevice) })
    .map(function(d) { return { name: d.isLaptopBattery ? Store.t("g.battery.own") : d.model || Store.t("g.battery.any"), level: Math.round(d.percentage * 100), charging: d.state === UPowerDeviceState.Charging || d.state === UPowerDeviceState.FullyCharged, left: d.timeToEmpty } }).sort(function(a, b) { return a.level - b.level })

  // ---- all of it, the most pressing first
  readonly property var all: {
    var out = [], hour = Store.now.getHours()
    function add(rank, title, line, go, hot) { out.push({ rank: rank, title: title, line: line, go: go || null, hot: !!hot }) }
    events.slice(0, 3).forEach(function(e) {
      var m = until(e), open = e.url ? function() { Quickshell.execDetached(["xdg-open", e.url]) } : panel("calendar")
      if (m <= 90) add(m <= 10 ? 100 : 82 - m / 10, e.title, m <= 0 ? t("started", e.time) : t("in", span(m), e.time), open, m <= 10)
    })
    if (Services.on && Services.waiting > 0) add(95, Services.name, Services.speech.kind === "asks" ? Services.speech.text : Store.t("as.waits").replace("%1", Services.waiting), function(item) { Store.talk(item) })
    cells.forEach(function(c) { if (!c.charging && c.level <= 15) add(90, c.name, t("battery", c.level), null, c.level <= 7) })
    if (Sense.clash) add(64, Store.t("g.agenda.clash").replace("%1", Sense.clash.time), Sense.clash.title, panel("calendar"), true)
    // The same pressure the gadget of the computer tells, and only what is serious.
    if (Sense.strain === "disk" && Sense.disk >= 95) add(88, t("disk"), Sense.load, app("skerry-tasks"), Sense.disk >= 98)
    if (Sense.memory >= 92) add(89, t("memory"), Sense.load || t("use", Math.round(Sense.memory)), app("skerry-tasks"), true)
    if (Store.cpuTemp >= 92) add(87, t("heat"), t("heat.line", Math.round(Store.cpuTemp)), app("skerry-tasks cooling"), true)
    Sense.todos.filter(function(x) { return x.due && (x.due.late || x.due.today) }).slice(0, 2).forEach(function(x) { add(x.due.late ? 76 : 70, x.text, x.due.late ? Sense.dueText(Object.assign({}, x.due, { today: false })) : t("today", x.due.time).trim(), panel("calendar"), x.due.late) })
    Keep.ahead.forEach(function(c) { var n = Keep.daysTo(c.day); if (n === 0) add(78, c.title, t("day")); else if (n <= 7) add(36 - n, c.title, n === 1 ? t("tomorrow") : t("days", n)) })
    if (Sense.sky) add(40, Sense.sky, Store.weather.place, panel("weather"))
    if (Services.past.found) add(50, Services.past.found.title, t("health"), app("skerry-tasks health"))
    var open = Keep.habits.filter(function(h) { return h.days.indexOf(Store.today) < 0 })
    if (hour >= 18 && open.length) add(32, t("habits"), open.map(function(h) { return h.title }).join(", "))
    return out.sort(function(a, b) { return b.rank - a.rank })
  }
  // With nothing pressing, what comes next.
  readonly property var calm: {
    var e = events[0]
    return { title: t("calm"), line: e ? t("next", e.title, [e.day === Store.today ? "" : Sense.dueText({ day: e.day, time: e.time, today: false, late: false }).toLowerCase(), e.time].filter(Boolean).join(" ")) : Store.weather ? t("sky", Store.weatherTemp, Store.weather.place) : Store.locale.toString(Store.now, Store.t("g.digital.date")), go: panel(e ? "calendar" : Store.weather ? "weather" : "calendar"), hot: false }
  }
}
