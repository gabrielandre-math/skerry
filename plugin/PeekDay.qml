import QtQuick
import "."

// The day: the date, what is playing, what comes next and what is left to do.
Item {
  id: root
  implicitWidth: 320
  implicitHeight: all.height + 32
  readonly property var coming: Store.events.filter(function(e) { return e.day === Store.today && e.time >= Store.locale.toString(Store.now, "HH:mm") }).sort(function(a, b) { return a.time < b.time ? -1 : 1 }).slice(0, 3)
  readonly property var undone: Store.todos.filter(function(e) { return !e.done }).slice(0, 3)
  Column {
    id: all
    x: 16; y: 16; width: parent.width - 32; spacing: 10
    Item {
      width: parent.width; height: 58
      Label { x: 2; text: Store.locale.toString(Store.now, "HH:mm"); font.family: Look.display; font.pixelSize: 36; font.weight: Font.DemiBold; font.features: ({ tnum: 1 }) }
      Column {
        anchors.right: parent.right; anchors.rightMargin: 2; y: 8; spacing: 3
        Label { anchors.right: parent.right; text: { var d = Store.locale.toString(Store.now, "dddd"); return d.charAt(0).toUpperCase() + d.slice(1) } font.weight: Font.DemiBold }
        Label { anchors.right: parent.right; text: Store.locale.toString(Store.now, "d MMMM yyyy"); font.pixelSize: 12; color: Look.dim }
      }
    }
    Rectangle {
      visible: !!Store.player
      width: parent.width; height: 72; radius: 16; color: Look.fill
      Rectangle { x: 10; y: 10; width: 52; height: 52; radius: 10; color: Look.fillHover; Glyph { anchors.fill: parent; text: "󰝚"; font.pixelSize: 20; color: Look.dim } RoundImage { anchors.fill: parent; radius: 10; source: Store.player ? Store.player.trackArtUrl || "" : "" } }
      Label { x: 74; y: 18; width: parent.width - 74 - 108; text: Store.player ? Store.player.trackTitle : ""; font.weight: Font.DemiBold }
      Label { x: 74; y: 38; width: parent.width - 74 - 108; text: Store.player ? Store.player.trackArtist : ""; font.pixelSize: 11; color: Look.dim }
      Row {
        anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
        Repeater { model: [["󰒮", "previous"], [Store.playing ? "󰏤" : "󰐊", "togglePlaying"], ["󰒭", "next"]]; Press { id: act; required property var modelData; width: 32; height: 32; radius: 10; activeFocusOnTab: false; onClicked: if (Store.player) Store.player[modelData[1]](); Glyph { anchors.fill: parent; text: act.modelData[0]; font.pixelSize: 18 } } }
      }
    }
    Column {
      width: parent.width; spacing: 2
      Repeater { model: root.coming; Item { id: ev; required property var modelData; width: parent.width; height: 28; Label { x: 4; height: parent.height; text: ev.modelData.time; color: Look.accent; font.weight: Font.DemiBold; font.features: ({ tnum: 1 }) } Label { x: 58; width: parent.width - 62; height: parent.height; text: ev.modelData.title } } }
      Repeater { model: root.undone; Item { id: td; required property var modelData; width: parent.width; height: 28; Rectangle { x: 6; anchors.verticalCenter: parent.verticalCenter; width: 13; height: 13; radius: 5; color: "transparent"; border.width: 1.5; border.color: Look.dim } Label { x: 30; width: parent.width - 34; height: parent.height; text: td.modelData.text } } }
      Label { visible: !root.coming.length && !root.undone.length; x: 4; height: 24; text: Store.t("day.free"); font.pixelSize: 12; color: Look.dim }
    }
    Rectangle { width: parent.width; height: 1; color: Look.line }
    Label { x: 4; font.pixelSize: 11; color: Look.dim; text: Store.uptime }
  }
}
