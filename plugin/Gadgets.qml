pragma Singleton
import QtQuick
import "."

// What can lie on the desktop, and what the person put there, in order.
QtObject {
  id: gadgets
  readonly property var kinds: own.concat(Services.links.filter(function(l, i, all) { return l.key === "local" && l.pulse > 0 }).map(function(l) { return { id: "link:" + l.id, link: l.id, name: l.name, file: "GadgetLink.qml", wide: true, most: 274 } }))
  readonly property var own: [
    { id: "clock", file: "GadgetClock.qml", wide: false },
    { id: "digital", file: "GadgetDigital.qml", wide: false },
    { id: "month", file: "GadgetMonth.qml", wide: false },
    { id: "timer", file: "GadgetTimer.qml", wide: false },
    { id: "assistant", file: "GadgetAide.qml", wide: true, most: 242 },
    { id: "weather", file: "GadgetWeather.qml", wide: true },
    { id: "music", file: "GadgetMusic.qml", wide: true },
    { id: "agenda", file: "GadgetAgenda.qml", wide: true },
    { id: "all", file: "GadgetTodos.qml", wide: true },
    { id: "note", file: "GadgetNote.qml", wide: true },
    { id: "load", file: "GadgetLoad.qml", wide: true },
    { id: "heat", file: "GadgetHeat.qml", wide: false },
    { id: "health", file: "GadgetHealth.qml", wide: false },
    { id: "net", file: "GadgetNet.qml", wide: false },
    { id: "photo", file: "GadgetPhoto.qml", wide: true }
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
  function arrange(to) { if (JSON.stringify(to) !== JSON.stringify(list)) Look.choose("gadgets", to) }
}
