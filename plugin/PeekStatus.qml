import QtQuick
import "."

// The weather of the next hours and days, the network and the sound.
Item {
  id: root
  implicitWidth: 350
  implicitHeight: all.height + 32
  readonly property var w: Store.weather
  readonly property var hours: {
    if (!w) return []
    var from = Store.now.getTime() - 5400000
    return w.hours.filter(function(h) { return new Date(h.d + "T" + ("0" + h.h).slice(-2) + ":00").getTime() > from }).slice(0, 6)
  }
  Column {
    id: all
    x: 16; y: 16; width: parent.width - 32; spacing: 8
    Item {
      visible: !!root.w
      width: parent.width; height: 52
      Symbol { x: 4; anchors.verticalCenter: parent.verticalCenter; name: Store.weatherName; size: 42; stroke: 1.5; color: Look.warn }
      Label { x: 60; height: parent.height; text: Store.weatherTemp; font.family: Look.display; font.pixelSize: 32; font.weight: Font.DemiBold }
      Column {
        anchors.right: parent.right; anchors.rightMargin: 4; anchors.verticalCenter: parent.verticalCenter; spacing: 3
        Label { anchors.right: parent.right; width: Math.min(implicitWidth, 190); text: root.w ? root.w.place : ""; font.weight: Font.DemiBold }
        Label { anchors.right: parent.right; font.pixelSize: 11; color: Look.dim; text: root.w ? Store.t("feels").arg(root.w.feel) : "" }
        Label { anchors.right: parent.right; font.pixelSize: 11; color: Look.dim; text: root.w ? Store.t("air").arg(root.w.hum).arg(root.w.wind) : "" }
      }
    }
    Rectangle {
      visible: root.hours.length > 0
      width: parent.width; height: 84; radius: 16; color: Look.fill
      Row {
        x: 6; width: parent.width - 12; height: parent.height
        Repeater {
          model: root.hours
          Column {
            id: hour
            required property var modelData
            width: parent.width / Math.max(1, root.hours.length); y: 10; spacing: 3
            Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 11; color: Look.dim; text: hour.modelData.h + " h" }
            Symbol { width: parent.width; height: 24; name: Store.weatherSymbol(hour.modelData.c, hour.modelData.h); size: 21; color: Number(hour.modelData.r) >= 50 ? "#6db3ff" : Look.warn }
            Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; font.weight: Font.DemiBold; font.pixelSize: 12; text: hour.modelData.t + "°" }
          }
        }
      }
    }
    Column {
      visible: !!root.w
      width: parent.width
      Repeater {
        model: root.w ? root.w.days : []
        Item {
          id: day
          required property var modelData
          required property int index
          width: parent.width; height: 26
          Label { x: 6; height: parent.height; font.pixelSize: 12; text: day.index === 0 ? Store.t("today") : Store.locale.toString(new Date(day.modelData.d + "T12:00"), "dddd") }
          Symbol { x: parent.width - 150; width: 20; height: parent.height; name: Store.weatherSymbol(day.modelData.c, 12); size: 18; color: Look.dim }
          Label { anchors.right: parent.right; anchors.rightMargin: 6; height: parent.height; font.pixelSize: 12; textFormat: Text.PlainText; text: day.modelData.lo + "°   " + day.modelData.hi + "°" }
        }
      }
    }
    Rectangle {
      width: parent.width; height: 44; radius: 12; color: Look.fill
      Symbol { x: 13; height: parent.height; name: Store.netSymbol; color: Store.netActive ? Look.accent : Look.crit }
      Label { x: 42; width: parent.width - 56; height: parent.height; text: Store.netName }
    }
    Slide { width: parent.width; icon: Store.volumeIcon; value: Store.muted ? 0 : Store.volume; onMoved: function(to) { Store.setVolume(to) } onIconClicked: Store.toggleMute() }
    Devices { width: parent.width }
  }
}
