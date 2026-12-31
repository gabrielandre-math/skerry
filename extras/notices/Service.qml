import QtQuick
import "file:///usr/share/omarchy/shell/plugins/notifications" as Omarchy
import "../io.github.gabrielandre-math.skerry/plugin"

// Omarchy's notification service as it is, from its own folder. Only where the
// cards hang and how they come in is decided here; if a later version lays
// them out differently, they stay where Omarchy puts them.
Omarchy.Service {
  id: root
  property var canvases: null
  // The key of a screenshot still on its way to the group.
  property string awaited: ""

  Component.onCompleted: {
    for (var i = 0; i < data.length; i++) if (data[i] && "instances" in data[i]) canvases = data[i]
    known = keys()
    watching = true
  }

  Instantiator {
    model: root.canvases ? root.canvases.instances.slice() : []
    delegate: Perch { service: root }
  }

  property bool watching: false
  property var known: ({})
  function keys() { var k = {}; layout.decks.forEach(function(d) { d.rows.forEach(function(r) { k[r.key] = r }) }); return k }
  onLayoutChanged: {
    if (!watching) return
    var now = keys()
    for (var key in now) {
      if (known[key] || now[key].app !== "omasnap") continue
      var file = ""
      try { file = JSON.parse(now[key].execArgv)[1] || "" } catch (e) {}
      if (/^\/.*\.(png|jpe?g|webp)$/i.test(file)) { if (!Object.keys(known).length) awaited = key; flight.start(file, targetDisplayName) }
    }
    known = now
  }
  Flight { id: flight; onLanded: { root.awaited = ""; Store.caught() } }
}
