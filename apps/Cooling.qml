import QtQuick
import QtQuick.Controls.Basic as C
import "Kit"

// Temperatures and fans, as the sensors tell them. Nothing here changes how a fan turns.
Flickable {
  id: cold
  required property var app
  property bool on: true
  readonly property var d: app.now
  readonly property var c: app.cooling
  readonly property real half: (width - 38) / 2
  contentHeight: sheet.height + 28
  clip: true; boundsBehavior: Flickable.StopAtBounds
  C.ScrollBar.vertical: C.ScrollBar { policy: C.ScrollBar.AsNeeded }

  Spring { id: arrive; target: cold.on && cold.d ? 1 : 0; frequency: 9; damping: 0.95 }
  component Box: Item {
    id: box
    property int turn: 0
    default property alias inside: room.data
    readonly property real here: Math.max(0, Math.min(1, arrive.value * 1.7 - turn * 0.2))
    opacity: here
    transform: Translate { y: (1 - box.here) * 22 }
    Rectangle { anchors.fill: parent; radius: 18; color: Look.fill }
    Item { id: room; anchors.fill: parent }
  }
  component Meter: Rectangle {
    id: meter
    property real share: 0
    property color ink: Look.accent
    height: 5; radius: 2.5; color: Look.line
    Rectangle { height: 5; radius: 2.5; width: parent.width * level.value; color: meter.ink }
    Spring { id: level; target: Math.max(0, Math.min(1, meter.share)); frequency: 10; damping: 0.92 }
  }
  function tone(share) { return share > 0.95 ? Look.crit : share > 0.8 ? Look.warn : "#f2a33a" }

  // One chip: how hot it is, against the heat where it starts to slow down.
  component Chip: Box {
    id: chip
    property string name: ""
    property string about: ""
    property color ink: Look.accent
    property real heat: 0
    property string speed: ""
    height: 132
    Rectangle { x: 16; y: 18; width: 4; height: 12; radius: 2; color: chip.ink }
    Label { id: title; x: 27; y: 14; height: 20; font.weight: Font.DemiBold; text: chip.name }
    Label { x: title.x + title.implicitWidth + 12; y: 14; height: 20; width: parent.width - x - 16; horizontalAlignment: Text.AlignRight; font.pixelSize: 12; color: Look.dim; text: chip.about }
    Roll { x: 16; y: 44; size: 34; text: chip.heat > 0 ? cold.app.num(chip.heat) + "°" : "" }
    Label { x: 104; y: 44; height: 44; width: parent.width - 120; horizontalAlignment: Text.AlignRight; font.pixelSize: 15; font.weight: Font.DemiBold; font.features: ({ tnum: 1 }); text: chip.speed }
    Meter { x: 16; y: parent.height - 24; width: parent.width - 32; share: chip.heat / 95; ink: chip.heat > 76 ? cold.tone(chip.heat / 95) : chip.ink }
  }

  Column {
    id: sheet
    x: 14; y: 14; width: cold.width - 28; spacing: 10
    visible: !!cold.d

    Row {
      id: chips
      spacing: 10
      readonly property bool card: !!cold.d && !!cold.d.gpu.name
      Chip { turn: 0; width: chips.card ? cold.half : sheet.width; name: cold.app.t("cpu"); ink: "#3f97ff"; about: cold.d ? cold.d.cpu.name : ""; heat: cold.d ? cold.d.cpu.temp : 0 }
      Chip { visible: chips.card; turn: 1; width: cold.half; name: cold.app.t("gpu"); ink: "#c95bea"; about: chips.card ? cold.d.gpu.name : ""; heat: chips.card ? cold.d.gpu.temp : 0; speed: chips.card && cold.d.gpu.fan > 0 ? cold.app.num(cold.d.gpu.fan) + "%" : "" }
    }

    Grid {
      id: tiles
      columns: Math.max(1, Math.min(4, list.length)); spacing: 10
      // The most each fan has turned while this window is open.
      property var most: ({})
      readonly property var list: {
        var out = [], t = cold.c.temps
        ;[["board", 60], ["ssd", 85]].forEach(function(x) { if (t[x[0]] > 0) out.push([cold.app.t(x[0]), cold.app.num(t[x[0]]) + "°", t[x[0]] / x[1], "", true]) })
        cold.c.fans.forEach(function(f) { most[f[0]] = Math.max(most[f[0]] || 1200, f[1]); out.push([cold.app.fan(f), cold.app.num(f[1]), f[1] / most[f[0]], "rpm", false]) })
        return out
      }
      Repeater {
        model: tiles.list.length
        Box {
          id: tile
          required property int index
          readonly property var v: tiles.list[index] || ["", "", 0, "", false]
          turn: 2; width: (sheet.width - 10 * (tiles.columns - 1)) / tiles.columns; height: 92
          Label { x: 16; y: 12; width: parent.width - 32; font.pixelSize: 12; color: Look.dim; text: tile.v[0] }
          Roll { id: figure; x: 16; y: 32; size: 22; text: tile.v[1] }
          Label { x: figure.x + figure.width + 6; y: 39; font.pixelSize: 12; color: Look.dim; text: tile.v[3] }
          Meter { x: 16; y: parent.height - 20; width: parent.width - 32; share: tile.v[2]; ink: tile.v[4] ? cold.tone(tile.v[2]) : "#38c872" }
        }
      }
    }
    Label { visible: !!cold.d && tiles.list.length === 0; x: 4; width: parent.width; wrapMode: Text.Wrap; font.pixelSize: 12; color: Look.dim; text: cold.app.t("noFans") }
  }
}
