import QtQuick
import "."

// Where the sound goes and where it comes in: two buttons, and under them the devices of the open one.
Item {
  id: root
  property string open: ""
  readonly property var list: open === "out" ? Store.sinks : open === "in" ? Store.sources : []
  readonly property string current: open === "out" ? Store.sinkId : Store.sourceId
  implicitHeight: 46 + shelf.value
  onOpenChanged: if (open !== "") last = list
  // The rows stay while the list folds back.
  property var last: []
  onListChanged: if (open !== "") last = list

  component Pick: Press {
    id: pick
    property string side: ""
    property string glyph: ""
    property string title: ""
    property string device: ""
    readonly property bool out: root.open === side
    width: (root.width - 8) / 2; height: 46; radius: 14; base: out ? Look.fillHover : Look.fill
    onClicked: root.open = out ? "" : side
    Glyph { x: 11; width: 20; height: parent.height; text: pick.glyph; font.pixelSize: 16; color: Look.dim }
    Label { x: 39; y: 6; width: parent.width - 64; text: pick.title; font.pixelSize: 11; color: Look.dim }
    Label { x: 39; y: 22; width: parent.width - 64; text: pick.device || Store.t("sound.none"); font.pixelSize: 12; font.weight: Font.DemiBold }
    Glyph { anchors.right: parent.right; anchors.rightMargin: 8; width: 16; height: parent.height; text: "󰅀"; font.pixelSize: 15; color: Look.dim; rotation: turn.value; Spring { id: turn; target: pick.out ? 180 : 0; frequency: 24; rest: 0.1 } }
  }
  Row {
    spacing: 8
    Pick { objectName: "sound-out"; side: "out"; glyph: "󰓃"; title: Store.t("sound.out"); device: Store.sinkName }
    Pick { objectName: "sound-in"; side: "in"; glyph: "󰍬"; title: Store.t("sound.in"); device: Store.sourceName }
  }
  Spring { id: shelf; target: root.open !== "" ? rows.height + 6 : 0; frequency: 24; damping: 0.88; rest: 0.05 }
  Item {
    y: 46; width: parent.width; height: Math.max(0, shelf.value)
    clip: true; visible: height > 0.5
    opacity: rows.height > 0 ? Math.min(1, height / (rows.height + 6)) : 0
    Column {
      id: rows
      y: 6; width: parent.width
      Repeater {
        model: Steady { objectProp: "id"; list: root.last }
        Press {
          id: row
          required property var modelData
          readonly property bool on: modelData.id === root.current
          objectName: "device-" + modelData.id
          width: rows.width; height: 34; radius: 10
          onClicked: Store.useDevice(modelData.id)
          Glyph { x: 11; width: 20; height: parent.height; text: "󰄬"; font.pixelSize: 16; color: Look.accent; scale: tick.value; opacity: Math.min(1, tick.value); Spring { id: tick; target: row.on ? 1 : 0; frequency: 30; damping: 0.6 } }
          Label { x: 39; width: parent.width - 50; height: parent.height; text: row.modelData.label; font.weight: row.on ? Font.DemiBold : Font.Normal }
        }
      }
    }
  }
}
