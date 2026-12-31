import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import "Parse.js" as Parse
import "."

// Clock, month, weather and music lying on the wallpaper, under every window.
PanelWindow {
  id: desk
  property string screenName: ""
  // One monitor is enough: the one of the first workspace, or the first there is.
  readonly property bool here: {
    var any = false
    for (var m in Store.homes) { if (Store.homes[m].indexOf(1) >= 0) { any = true; if (m === screenName) return true } }
    if (any && Quickshell.screens.some(function(s) { return Store.homes[s.name] && Store.homes[s.name].indexOf(1) >= 0 })) return false
    return Quickshell.screens.length > 0 && Quickshell.screens[0].name === screenName
  }
  readonly property real unit: 158
  readonly property real gap: 14
  visible: here && Look.prefs.desk !== false
  color: "transparent"
  anchors { top: true; left: true }
  margins { top: 0; left: 0 }
  implicitWidth: unit * 2 + gap + 64
  implicitHeight: all.height + 72
  exclusiveZone: 0
  readonly property point pushed: Look.prefs.hide ? Qt.point(0, 0) : Qt.point(Store.edge === "left" ? Look.sideWidth + Look.sideMargin : 0, Store.edge === "top" ? Store.band : 0)
  WlrLayershell.namespace: "skerry-desk"
  WlrLayershell.layer: WlrLayer.Bottom
  mask: Region { item: all }
  function ask(panel) { Store.run("hyprctl dispatch 'hl.dsp.event(\"skerry:panel:" + panel + "\")'") }

  component Card: Item {
    id: card
    property int order: 0
    default property alias body: inside.data
    signal clicked()
    height: desk.unit
    opacity: Math.min(1, come.value * 1.4); scale: (0.86 + 0.14 * come.value) * (press.pressed ? 0.98 : 1)
    Spring { id: come; target: 0; frequency: 13; damping: 0.7; Component.onCompleted: later.start() }
    Timer { id: later; interval: 220 + card.order * 80; onTriggered: come.target = 1 }
    Glass { anchors.fill: parent; radius: 28; tint: Look.block; deep: true; lens: true }
    MouseArea { id: press; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: card.clicked() }
    Item { id: inside; anchors.fill: parent }
  }
  component Hand: Rectangle {
    property real turn: 0
    property real long: 40
    property real tail: 0
    width: 4; height: long + tail; radius: width / 2; color: Look.text; antialiasing: true
    x: (parent.width - width) / 2; y: parent.height / 2 - long
    transform: Rotation { origin.x: width / 2; origin.y: long; angle: turn }
  }

  Column {
    id: all
    x: 20; y: 20; spacing: desk.gap
    Row {
      spacing: desk.gap
      Card {
        order: 0; width: desk.unit
        onClicked: desk.ask("home")
        Item {
          id: dial
          anchors.centerIn: parent; width: 130; height: 130
          readonly property real minutes: Store.now.getHours() * 60 + Store.now.getMinutes()
          Repeater {
            model: 60
            Rectangle {
              required property int index
              readonly property bool big: index % 5 === 0
              width: big ? 2.4 : 1.4; height: big ? 8 : 5; radius: width / 2; antialiasing: true
              color: big ? Look.text : Look.faint
              x: 65 - width / 2; y: 0
              transform: Rotation { origin.x: width / 2; origin.y: 65; angle: index * 6 }
            }
          }
          Repeater {
            model: [12, 3, 6, 9]
            Label {
              required property int modelData
              readonly property real a: modelData * Math.PI / 6
              x: 65 + 43 * Math.sin(a) - width / 2; y: 65 - 43 * Math.cos(a) - height / 2
              text: modelData; font.pixelSize: 17; font.weight: Font.DemiBold
            }
          }
          Hand { long: 33; tail: 0; width: 5; turn: dial.minutes / 2 }
          Hand { long: 52; tail: 0; width: 4; turn: (dial.minutes % 60) * 6 }
          Rectangle { anchors.centerIn: parent; width: 9; height: 9; radius: 5; color: Look.accent }
        }
      }
      Card {
        order: 1; width: desk.unit
        onClicked: desk.ask("home")
        Column {
          id: month
          x: 14; y: 13; width: parent.width - 28
          readonly property int weekStart: Store.locale.firstDayOfWeek % 7
          readonly property date first: { var k = Store.today.split("-"); return new Date(Number(k[0]), Number(k[1]) - 1, 1) }
          readonly property int blank: (first.getDay() - weekStart + 7) % 7
          readonly property int days: new Date(first.getFullYear(), first.getMonth() + 1, 0).getDate()
          readonly property int day: Number(Store.today.split("-")[2])
          Label { x: 3; height: 19; text: Store.locale.toString(month.first, "MMMM").toUpperCase(); font.pixelSize: 11; font.weight: Font.Bold; color: Look.crit }
          Grid {
            columns: 7
            Repeater {
              model: 7
              Label { required property int index; width: month.width / 7; height: 15; horizontalAlignment: Text.AlignHCenter; text: Store.locale.dayName((index + month.weekStart) % 7, Locale.NarrowFormat).toUpperCase(); font.pixelSize: 9; font.weight: Font.DemiBold; color: Look.dim }
            }
            Repeater {
              model: month.blank + month.days
              Item {
                required property int index
                readonly property int n: index - month.blank + 1
                width: month.width / 7; height: 16.5
                Rectangle { visible: parent.n === month.day; anchors.centerIn: parent; width: 17; height: 17; radius: 8.5; color: Look.crit }
                Label { visible: parent.n > 0; anchors.centerIn: parent; text: parent.n; font.pixelSize: 10; font.weight: Font.DemiBold; font.features: ({ tnum: 1 }); color: parent.n === month.day ? "#ffffff" : (parent.index + month.weekStart) % 7 % 6 === 0 ? Look.dim : Look.text }
              }
            }
          }
        }
      }
    }
    Card {
      id: sky
      order: 2; width: desk.unit * 2 + desk.gap
      visible: !!Store.weather
      onClicked: desk.ask("quick")
      readonly property var w: Store.weather
      readonly property var hours: {
        if (!w || !w.hours) return []
        var h = Store.now.getHours()
        return w.hours.filter(function(e) { return e.d > Store.today || (e.d === Store.today && e.h > h) }).slice(0, 5)
      }
      Label { x: 18; y: 15; width: 180; text: sky.w ? sky.w.place : ""; font.pixelSize: 14; font.weight: Font.DemiBold }
      Label { x: 17; y: 32; text: Store.weatherTemp; font.family: Look.display; font.pixelSize: 38; font.weight: Font.Light }
      Symbol { anchors.right: parent.right; anchors.rightMargin: 18; y: 15; name: Store.weatherName; size: 26; color: Look.warn }
      Column {
        anchors.right: parent.right; anchors.rightMargin: 18; y: 47; spacing: 2
        Label { anchors.right: parent.right; font.pixelSize: 12; font.weight: Font.Medium; text: sky.w ? Store.t("feels").arg(sky.w.feel) : "" }
        Label { anchors.right: parent.right; font.pixelSize: 12; font.weight: Font.Medium; color: Look.dim; textFormat: Text.PlainText; text: sky.w && sky.w.days[0] ? "↑ " + sky.w.days[0].hi + "°  ↓ " + sky.w.days[0].lo + "°" : "" }
      }
      Rectangle { x: 18; y: 87; width: parent.width - 36; height: 1; color: Look.line }
      Row {
        x: 10; y: 95; width: parent.width - 20
        Repeater {
          model: sky.hours
          Column {
            id: hour
            required property var modelData
            width: parent.width / Math.max(1, sky.hours.length); spacing: 1
            Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 10; font.weight: Font.Medium; color: Look.dim; text: hour.modelData.h + " h" }
            Symbol { width: parent.width; height: 20; name: Store.weatherSymbol(hour.modelData.c, hour.modelData.h); size: 18; color: Number(hour.modelData.r) >= 50 ? "#6db3ff" : Look.warn }
            Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; font.weight: Font.DemiBold; font.pixelSize: 12; text: hour.modelData.t + "°" }
          }
        }
      }
    }
    Card {
      order: 3; width: desk.unit * 2 + desk.gap; height: 86
      visible: !!Store.player
      onClicked: desk.ask("home")
      Rectangle { x: 14; y: 14; width: 58; height: 58; radius: 14; color: Look.fillHover; Glyph { anchors.fill: parent; text: "󰝚"; font.pixelSize: 24; color: Look.dim } RoundImage { anchors.fill: parent; radius: 14; source: Store.player ? Store.player.trackArtUrl || "" : "" } }
      Marquee { x: 86; y: 21; width: parent.width - 86 - 128; text: Store.player ? Store.player.trackTitle || "" : ""; size: 13; weight: Font.DemiBold; walking: false }
      Label { x: 86; y: 43; width: parent.width - 86 - 128; text: Store.player ? Store.player.trackArtist || Store.player.identity : ""; font.pixelSize: 12; color: Look.dim }
      Row {
        anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter
        Repeater { model: [["󰒮", "previous"], [Store.playing ? "󰏤" : "󰐊", "togglePlaying"], ["󰒭", "next"]]; Press { id: act; required property var modelData; width: 36; height: 36; radius: 18; activeFocusOnTab: false; onClicked: if (Store.player) Store.player[modelData[1]](); Glyph { anchors.fill: parent; text: act.modelData[0]; font.pixelSize: act.modelData[1] === "togglePlaying" ? 24 : 19 } } }
      }
    }
  }
}
