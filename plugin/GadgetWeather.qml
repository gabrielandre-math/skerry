import QtQuick
import "."

Item {
  id: sky
  implicitHeight: 158 + more
  readonly property string said: Sense.sky
  readonly property int more: said ? 24 : 0
  readonly property string panel: "weather"
  readonly property bool shown: !!Store.weather
  readonly property var w: Store.weather
  readonly property var hours: {
    if (!w || !w.hours) return []
    var h = Store.now.getHours()
    return w.hours.filter(function(e) { return e.d > Store.today || (e.d === Store.today && e.h > h) }).slice(0, 5)
  }
  Label { x: 18; y: 15; width: 180; text: sky.w ? sky.w.place : ""; font.pixelSize: 14; font.weight: Font.DemiBold }
  Roll { x: 17; y: 32; text: Store.weatherTemp; family: Look.display; size: 38; weight: Font.Light }
  Symbol { anchors.right: parent.right; anchors.rightMargin: 18; y: 15; lively: true; name: Store.weatherName; size: 26; color: Sense.tone(name) }
  Column {
    anchors.right: parent.right; anchors.rightMargin: 18; y: 47; spacing: 2
    Label { anchors.right: parent.right; font.pixelSize: 12; font.weight: Font.Medium; text: sky.w ? Store.t("feels").arg(sky.w.feel) : "" }
    Label { anchors.right: parent.right; font.pixelSize: 12; font.weight: Font.Medium; color: Look.dim; textFormat: Text.PlainText; text: sky.w && sky.w.days[0] ? "↑ " + sky.w.days[0].hi + "°  ↓ " + sky.w.days[0].lo + "°" : "" }
  }
  Label { visible: sky.said !== ""; x: 18; y: 84; width: parent.width - 36; height: 18; font.pixelSize: 12; font.weight: Font.Medium; text: sky.said }
  Rectangle { x: 18; y: 87 + sky.more; width: parent.width - 36; height: 1; color: Look.line }
  Row {
    x: 10; y: 95 + sky.more; width: parent.width - 20
    Repeater {
      model: sky.hours
      Column {
        id: hour
        required property var modelData
        width: parent.width / Math.max(1, sky.hours.length); spacing: 1
        Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 10; font.weight: Font.Medium; color: Look.dim; text: hour.modelData.h + " h" }
        Symbol { width: parent.width; height: 20; name: Store.weatherSymbol(hour.modelData.c, hour.modelData.h); size: 18; color: Sense.tone(name) }
        Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; font.weight: Font.DemiBold; font.pixelSize: 12; text: hour.modelData.t + "°" }
      }
    }
  }
}
