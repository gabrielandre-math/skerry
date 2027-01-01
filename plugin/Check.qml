import QtQuick
import "."

// The round box of a task: it fills from its middle and the tick comes up in it.
Rectangle {
  id: mark
  property bool on: false
  property bool near: false
  property bool tick: true
  property color ink: Look.accent
  property color ring: Look.dim
  width: 16; height: 16; radius: width / 2
  color: "transparent"; border.width: fill.value > 0.98 ? 0 : 1.6; border.color: near || on ? ink : ring
  Behavior on border.color { ColorAnimation { duration: Pace.tint } }
  Spring { id: fill; target: mark.on ? 1 : 0; kind: mark.on ? Pace.pop : Pace.quick }
  Rectangle { anchors.centerIn: parent; width: parent.width * Math.max(0, Math.min(1.12, fill.value)); height: width; radius: width / 2; color: mark.ink; visible: fill.value > 0.02 }
  Glyph { visible: mark.tick && fill.value > 0.3; anchors.centerIn: parent; text: "󰄬"; font.pixelSize: Math.round(mark.width * 0.72); color: Look.accentText; scale: Math.max(0, fill.value) }
}
