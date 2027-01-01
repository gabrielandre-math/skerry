import QtQuick
import Quickshell
import Quickshell.Io
import "."

// The device everything is heard through, drawn as on the sound page.
Item {
  id: face
  property var ends: []
  readonly property var end: ends.find(function(e) { return e.way === "out" && e.name === Store.sinkId }) || null
  // What the person said it is wins, as on the page.
  readonly property string kind: { if (!end) return "other"; var k = (Look.prefs.soundKinds || {})[end.key]; return k && k.out || end.kind }
  width: 80; height: width
  Process { id: reading; running: true; command: [Quickshell.env("HOME") + "/.local/share/skerry/skerry-core", "devices"]; stdout: StdioCollector { onStreamFinished: { try { face.ends = JSON.parse(text).ends } catch (e) {} } } }
  Timer { id: settle; interval: 400; onTriggered: reading.running = true }
  Connections { target: Store; function onSinkIdChanged() { settle.restart() } }
  Component { id: mic; Portraits.Mic {} }
  Component { id: phones; Portraits.Phones {} }
  Component { id: headset; Portraits.Headset {} }
  Component { id: speaker; Portraits.Speaker {} }
  Component { id: laptop; Portraits.Laptop {} }
  Component { id: screen; Portraits.Screen {} }
  Component { id: receiver; Portraits.Receiver {} }
  Component { id: other; Portraits.Other {} }
  Loader {
    width: 240; height: 240; scale: face.width / 240; transformOrigin: Item.TopLeft
    sourceComponent: ({ mic: mic, headphones: phones, headset: headset, speaker: speaker, laptop: laptop, monitor: screen, receiver: receiver })[face.kind] || other
    onLoaded: {
      item.small = true
      item.says = Qt.binding(function() { var n = face.end ? face.end.channels.length : 2; return n === 8 ? "7.1" : n === 6 ? "5.1" : "2.0" })
      item.turn = Qt.binding(function() { return Store.volume }); item.level = Qt.binding(function() { return Store.playing && !Store.muted ? 0.55 : 0 })
    }
  }
}
