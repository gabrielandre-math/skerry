pragma Singleton
import QtQuick
import "."

// What can lie on the desktop, and what the person put there, in order.
QtObject {
  id: gadgets
  readonly property var kinds: own.concat(Services.links.filter(function(l, i, all) { return l.key === "local" && l.pulse > 0 }).map(function(l) { return { id: "link:" + l.id, link: l.id, name: l.name, file: "GadgetLink.qml", wide: true, most: 274 } })).concat(Keep.boards.map(function(b) { return { id: "board:" + b.id, board: b.id, name: b.title, file: "GadgetBoard.qml", wide: true } }))
  readonly property var own: [
    { id: "now", file: "GadgetNow.qml", wide: true },
    { id: "clock", file: "GadgetClock.qml", wide: false },
    { id: "digital", file: "GadgetDigital.qml", wide: false },
    { id: "month", file: "GadgetMonth.qml", wide: false },
    { id: "timer", file: "GadgetTimer.qml", wide: false },
    { id: "assistant", file: "GadgetAide.qml", wide: true },
    { id: "weather", file: "GadgetWeather.qml", wide: true },
    { id: "music", file: "GadgetMusic.qml", wide: true },
    { id: "agenda", file: "GadgetAgenda.qml", wide: true },
    { id: "all", file: "GadgetTodos.qml", wide: true },
    { id: "note", file: "GadgetNote.qml", wide: true },
    { id: "load", file: "GadgetLoad.qml", wide: true },
    { id: "heat", file: "GadgetHeat.qml", wide: false },
    { id: "health", file: "GadgetHealth.qml", wide: false },
    { id: "net", file: "GadgetNet.qml", wide: false },
    { id: "photo", file: "GadgetPhoto.qml", wide: true },
    { id: "count", file: "GadgetCount.qml", wide: false },
    { id: "battery", file: "GadgetBattery.qml", wide: false },
    { id: "habits", file: "GadgetHabits.qml", wide: true },
    { id: "world", file: "GadgetWorld.qml", wide: true },
    { id: "sound", file: "GadgetSound.qml", wide: true }
  ]
  function of(id) { return kinds.find(function(k) { return k.id === id }) || null }
  readonly property var list: { var met = {}; return (Look.prefs.gadgets || []).filter(function(id) { if (met[id] || !gadgets.of(id)) return false; met[id] = true; return true }) }
  // The assistant has its own switch in the settings, and it is the same one.
  function has(id) { return list.indexOf(id) >= 0 && (id !== "assistant" || Look.prefs.deskAide !== false) }
  function put(id) {
    if (Look.prefs.desk === false) Look.choose("desk", true)
    if (id === "assistant" && Look.prefs.deskAide === false) Look.choose("deskAide", true)
    if (list.indexOf(id) < 0) Look.choose("gadgets", (Look.prefs.gadgets || []).concat([id]))
  }
  function drop(id) { Look.choose("gadgets", (Look.prefs.gadgets || []).filter(function(o) { return o !== id })) }
  // The order, and the group of the screen each one is in.
  function settle(order, places) {
    var p = {}; order.forEach(function(id) { if (places[id] && places[id] !== "tl") p[id] = places[id] })
    if (JSON.stringify(p) !== JSON.stringify(Look.prefs.places || {})) Look.choose("places", p)
    if (JSON.stringify(order) !== JSON.stringify(list)) Look.choose("gadgets", order)
  }
}
