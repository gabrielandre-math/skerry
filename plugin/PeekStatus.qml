import QtQuick
import "."

// The sky of the next hours and days, the network, the lights and the sound. Each part opens what it is about.
Item {
  id: root
  implicitWidth: 372
  implicitHeight: all.height + 28
  readonly property var w: Store.weather
  readonly property var hours: {
    if (!w) return []
    var from = Store.now.getTime() - 5400000
    return w.hours.filter(function(h) { return new Date(h.d + "T" + ("0" + h.h).slice(-2) + ":00").getTime() > from }).slice(0, 6)
  }
  readonly property var days: w ? w.days : []
  readonly property real low: Math.min.apply(null, days.map(function(d) { return Number(d.lo) }))
  readonly property real high: Math.max.apply(null, days.map(function(d) { return Number(d.hi) }))
  Component.onCompleted: Lights.refresh()
  Traffic { id: flow }

  Column {
    id: all
    x: 14; y: 14; width: parent.width - 28; spacing: 8
    Press {
      visible: !!root.w
      width: parent.width; height: sky.height + 8; radius: 18; base: Look.fill
      onClicked: Store.turnTo("weather", root)
      Column {
        id: sky
        width: parent.width
        Item {
          width: parent.width; height: 74
          Symbol { x: 14; anchors.verticalCenter: parent.verticalCenter; lively: true; name: Store.weatherName; size: 42; stroke: 1.5; color: Sense.tone(name) }
          Roll { x: 68; anchors.verticalCenter: parent.verticalCenter; text: Store.weatherTemp; family: Look.display; size: 38; weight: Font.Light }
          Column {
            anchors.right: parent.right; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter; spacing: 3
            Label { anchors.right: parent.right; width: Math.min(implicitWidth, 190); text: root.w ? root.w.place : ""; font.weight: Font.DemiBold }
            Label { anchors.right: parent.right; font.pixelSize: 12; color: Look.dim; text: root.w ? Store.t("feels").arg(root.w.feel) : "" }
            // What is about to change, and if nothing is, how the air is.
            Label { anchors.right: parent.right; width: Math.min(implicitWidth, 190); font.pixelSize: 12; color: Sense.sky ? Look.text : Look.dim; text: Sense.sky || (root.w ? Store.t("air").arg(root.w.hum).arg(root.w.wind) : "") }
          }
        }
        Rectangle { visible: root.hours.length > 0; x: 14; width: parent.width - 28; height: 1; color: Look.line }
        Row {
          visible: root.hours.length > 0
          x: 6; width: parent.width - 12; height: 88
          Repeater {
            model: root.hours
            Column {
              id: hour
              required property var modelData
              required property int index
              width: parent.width / Math.max(1, root.hours.length); y: 12; spacing: 4
              Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 11; font.weight: hour.index ? Font.Normal : Font.DemiBold; color: hour.index ? Look.dim : Look.text; text: hour.index ? hour.modelData.h + " h" : Store.t("now") }
              Symbol { width: parent.width; height: 24; name: Store.weatherSymbol(hour.modelData.c, hour.modelData.h); size: 21; color: Sense.tone(name) }
              Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; font.weight: Font.DemiBold; text: hour.modelData.t + "°" }
            }
          }
        }
        Rectangle { visible: root.days.length > 0; x: 14; width: parent.width - 28; height: 1; color: Look.line }
        Item { width: 1; height: 4 }
        Repeater {
          model: root.days
          Item {
            id: day
            required property var modelData
            required property int index
            readonly property string named: Store.locale.toString(new Date(modelData.d + "T12:00"), "dddd")
            width: sky.width; height: 30
            Label { x: 16; width: 100; height: parent.height; text: day.index === 0 ? Store.t("today") : day.named.charAt(0).toUpperCase() + day.named.slice(1) }
            Symbol { x: 118; width: 22; height: parent.height; name: Store.weatherSymbol(day.modelData.c, 12); size: 18; color: Sense.tone(name) }
            Label { x: 148; width: 30; height: parent.height; horizontalAlignment: Text.AlignRight; color: Look.dim; text: day.modelData.lo + "°"; font.features: ({ tnum: 1 }) }
            // Where the day lies between the coldest and the warmest of the three.
            Rectangle {
              id: track
              x: 190; width: parent.width - x - 52; height: 5; radius: 2.5; anchors.verticalCenter: parent.verticalCenter; color: Look.fillHover
              readonly property real span: Math.max(1, root.high - root.low)
              Rectangle {
                height: 5; radius: 2.5; x: parent.width * (day.modelData.lo - root.low) / track.span; width: Math.max(6, parent.width * (day.modelData.hi - day.modelData.lo) / track.span)
                gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: Sense.wet } GradientStop { position: 1; color: Look.warn } }
              }
            }
            Label { anchors.right: parent.right; anchors.rightMargin: 16; height: parent.height; font.weight: Font.DemiBold; text: day.modelData.hi + "°"; font.features: ({ tnum: 1 }) }
          }
        }
      }
    }
    Row {
      width: parent.width; spacing: 8
      readonly property bool both: Lights.able.length > 0
      Tile {
        width: parent.both ? (parent.width - 8) / 2 : parent.width; tight: parent.both; base: Look.fill; radius: 18
        glyph: Store.netIcon; name: Store.netName; on: Store.netActive !== null
        // The way in which more goes by.
        flips: false; detail: !Store.netActive ? Store.t("net.off") : flow.up > flow.down ? "↑ " + flow.written(flow.up) : "↓ " + flow.written(flow.down)
        function away() { Store.parting(); Store.run("omarchy-shell shell toggle omarchy.network") }
        onClicked: away(); onToggled: away()
      }
      LightsTile { visible: parent.both; width: (parent.width - 8) / 2; tight: true; base: Look.fill; radius: 18 }
    }
    Rectangle {
      width: parent.width; height: sound.implicitHeight; radius: 18; color: Look.fill
      SoundCard { id: sound; width: parent.width }
    }
  }
}
