import QtQuick
import "."
import "Parse.js" as Parse

// The day: the hour, what is playing, what comes next and what is left to do, which can be ticked right here.
Item {
  id: root
  implicitWidth: 348
  implicitHeight: all.height + 28
  readonly property var coming: Sense.coming.slice(0, 3).map(function(e) {
    var near = Sense.until(e), p = e.day.split("-")
    return { near: near !== "", when: near || (!e.day ? e.said : e.day === Store.today ? e.time || Store.t("g.agenda.today") : Store.locale.toString(new Date(Number(p[0]), Number(p[1]) - 1, Number(p[2])), Store.numberForm) + (e.time ? "  " + e.time : "")), title: e.title, own: e.own, clash: !!Sense.clash && e.day === Sense.clash.day && e.time === Sense.clash.time }
  })
  readonly property var undone: Sense.todos.filter(function(e) { return !e.done }).slice(0, 3)
  component Head: Label { x: 14; height: 30; font.pixelSize: 12; font.weight: Font.DemiBold; color: Look.dim }

  Column {
    id: all
    x: 14; y: 14; width: parent.width - 28; spacing: 8
    Press {
      width: parent.width; height: 66; radius: 18
      onClicked: Store.turnTo("home", root)
      Roll { x: 10; anchors.verticalCenter: parent.verticalCenter; text: Store.locale.toString(Store.now, "HH:mm"); family: Look.display; size: 44; weight: Font.Light }
      Column {
        anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; spacing: 3
        Label { anchors.right: parent.right; text: { var d = Store.locale.toString(Store.now, "dddd"); return d.charAt(0).toUpperCase() + d.slice(1) } font.weight: Font.DemiBold }
        Label { anchors.right: parent.right; text: Store.locale.toString(Store.now, Store.t("cal.full")); font.pixelSize: 12; color: Look.dim }
      }
    }
    Press {
      id: song
      visible: !!Store.player
      width: parent.width; height: length > 0 ? 88 : 76; radius: 18; base: Look.fill
      readonly property real length: Store.player && Store.player.lengthSupported ? Math.max(0, Store.player.length) : 0
      property real at: 0
      // As in the panel of the day: only a leap glides, or the whole glass is drawn without rest.
      property bool leap: false
      function read() { var to = Store.player && Store.player.positionSupported ? Store.player.position : 0; leap = Math.abs(to - at) > 2; at = to }
      onClicked: Store.turnTo("music", root)
      Timer { interval: 1000; repeat: true; triggeredOnStart: true; running: song.length > 0; onTriggered: song.read() }
      Rectangle { x: 10; y: 10; width: 56; height: 56; radius: 12; color: Look.fillHover; Glyph { anchors.fill: parent; text: "󰝚"; font.pixelSize: 22; color: Look.dim } RoundImage { anchors.fill: parent; radius: 12; melts: true; source: Store.player ? Store.player.trackArtUrl || "" : "" } }
      Marquee { x: 78; y: 18; width: parent.width - 78 - 116; text: Store.player ? Store.player.trackTitle || "" : ""; weight: Font.DemiBold; walking: true }
      Shift { x: 78; y: 39; width: parent.width - 78 - 116; text: Store.player ? Store.player.trackArtist || Store.player.identity : ""; font.pixelSize: 12; color: Look.dim }
      Row {
        anchors.right: parent.right; anchors.rightMargin: 8; y: 21
        Repeater { model: [["󰒮", "previous"], ["", "togglePlaying"], ["󰒭", "next"]]; Press { tip: act.modelData[1] === "togglePlaying" ? Store.playing ? "pause" : "play" : act.modelData[1]; id: act; required property var modelData; width: 34; height: 34; radius: 17; activeFocusOnTab: false; onClicked: if (Store.player) Store.player[modelData[1]](); Pop { anchors.fill: parent; text: act.modelData[0] || (Store.playing ? "󰏤" : "󰐊"); font.pixelSize: 19 } } }
      }
      Rectangle {
        visible: song.length > 0
        x: 12; y: 75; width: parent.width - 24; height: 3; radius: 1.5; color: Look.fillHover
        Rectangle { height: 3; radius: 1.5; color: Look.accent; width: parent.width * Math.max(0, Math.min(1, song.at / Math.max(1, song.length))); Behavior on width { enabled: song.leap; NumberAnimation { duration: Pace.slow } } }
      }
    }
    Press {
      visible: root.coming.length > 0
      width: parent.width; height: 38 + root.coming.length * 30; radius: 18; base: Look.fill
      onClicked: Store.turnTo("calendar", root)
      Head { y: 3; text: Store.t("g.agenda") }
      Head { x: 0; y: 3; width: parent.width - 14; horizontalAlignment: Text.AlignRight; visible: !!Sense.clash; color: Sense.hot; text: Sense.clash ? Store.t("g.agenda.clash").replace("%1", Sense.clash.time) : "" }
      Column {
        x: 14; y: 32; width: parent.width - 28
        Repeater {
          model: root.coming
          Item {
            id: ev
            required property var modelData
            width: parent.width; height: 30
            Rectangle { y: 7; width: 3; height: 16; radius: 1.5; color: ev.modelData.own ? Look.accent : Look.dim }
            Label { x: 13; height: parent.height; width: 94; text: ev.modelData.when; font.pixelSize: 12; font.weight: ev.modelData.near ? Font.DemiBold : Font.Normal; color: ev.modelData.clash ? Sense.hot : ev.modelData.near ? Look.accent : Look.dim; font.features: ({ tnum: 1 }) }
            Label { x: 112; height: parent.height; width: parent.width - x; text: ev.modelData.title }
          }
        }
      }
    }
    Rectangle {
      visible: root.undone.length > 0
      width: parent.width; height: 38 + root.undone.length * 30; radius: 18; color: Look.fill
      Head { y: 3; text: Store.t("g.todos") }
      Column {
        x: 6; y: 32; width: parent.width - 12
        Repeater {
          model: Steady { objectProp: "id"; list: root.undone }
          Press {
            id: td
            required property var modelData
            property bool gone: false
            width: parent.width; height: 30; radius: 10; activeFocusOnTab: false
            onClicked: { gone = true; leaving.restart() }
            // The tick is seen before the next one takes its place.
            Timer { id: leaving; interval: 420; onTriggered: Keep.turnTodo(td.modelData.id, true) }
            Check { x: 8; anchors.verticalCenter: parent.verticalCenter; near: td.hovered; on: td.gone }
            Label { id: due; anchors.right: parent.right; anchors.rightMargin: 8; height: parent.height; text: Sense.dueText(td.modelData.due); font.pixelSize: 11; color: td.modelData.due && td.modelData.due.late ? Sense.hot : Look.dim; font.features: ({ tnum: 1 }) }
            Label { x: 34; width: parent.width - 42 - (due.text ? due.implicitWidth + 8 : 0); height: parent.height; text: td.modelData.text; color: td.gone ? Look.faint : Look.text; font.strikeout: td.gone }
          }
        }
      }
    }
    Label { visible: !root.coming.length && !root.undone.length; x: 14; height: 26; text: Store.t("day.free"); font.pixelSize: 12; color: Look.dim }
    Label { x: 14; height: 18; font.pixelSize: 11; color: Look.dim; text: Store.uptime }
  }
}
