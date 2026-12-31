import QtQuick
import "."

// Processor, memory and disk as three rings. Click for the task manager.
SideIsland {
  id: root
  readonly property real memory: Store.memUsed / Store.memTotal
  readonly property real disk: 1 - Store.diskFree / Store.diskTotal
  spacing: bare ? 15 : flat ? 14 : 9
  peek: Component { PeekLoad {} }
  onClicked: Store.run("uwsm-app -- $HOME/.local/bin/skerry-tasks overview")

  component Meter: Line {
    id: meter
    property string glyph: ""
    property string value: ""
    property real share: 0
    property color tone: Look.accent
    flat: root.flat
    spacing: root.bare ? 4 : flat ? 6 : 3
    // On a menu bar the icon alone, and a colour only when something is wrong.
    readonly property bool calm: tone === Look.accent
    Symbol { visible: root.bare; name: meter.glyph; size: 16; stroke: 1.7; color: meter.calm ? root.ink : meter.tone }
    Ring {
      visible: !root.bare
      width: root.flat ? 27 : 30; height: width; value: meter.share; color: meter.tone
      Symbol { anchors.centerIn: parent; name: meter.glyph; size: root.flat ? 14.5 : 16; stroke: 1.7; color: Look.text; opacity: 0.8 }
    }
    Roll { text: meter.value; size: root.flat ? 13 : 11; weight: root.bare ? Font.Medium : Font.DemiBold; color: root.bare && !meter.calm ? meter.tone : root.ink }
  }

  Meter {
    glyph: "cpu"; share: Store.cpu / 100; value: Math.round(Store.cpu) + "%"
    tone: Store.cpu >= 90 || Store.cpuTemp >= 92 ? Look.crit : Store.cpu >= 75 || Store.cpuTemp >= 80 ? Look.warn : Look.accent
  }
  Meter { glyph: "memory"; share: Math.round(root.memory * 100) / 100; value: Math.round(root.memory * 100) + "%"; tone: root.memory >= 0.92 ? Look.crit : root.memory >= 0.8 ? Look.warn : Look.accent }
  Meter { glyph: "disk"; share: Math.round(root.disk * 100) / 100; value: Math.round(Store.diskFree / 1e9) + " G"; tone: root.disk >= 0.93 ? Look.crit : root.disk >= 0.85 ? Look.warn : Look.accent }
}
