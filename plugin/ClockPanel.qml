import QtQuick
import Quickshell.Io
import "."

// The hour with its seconds, where the year is, and what time it is in other places.
Sheet {
  id: root
  panelWidth: 340
  panelHeight: all.height + 38
  focusItem: keys
  property date now: new Date()
  Timer { interval: 200; repeat: true; triggeredOnStart: true; running: root.open; onTriggered: { var n = new Date(); if (n.getSeconds() !== root.now.getSeconds()) root.now = n } }
  readonly property int day: Math.round((new Date(now.getFullYear(), now.getMonth(), now.getDate()) - new Date(now.getFullYear(), 0, 1)) / 86400000) + 1
  readonly property int days: new Date(now.getFullYear(), 1, 29).getMonth() === 1 ? 366 : 365
  // Weeks as the calendars number them: the one with the year's first Thursday is the first.
  readonly property int week: { var d = new Date(Date.UTC(now.getFullYear(), now.getMonth(), now.getDate())); d.setUTCDate(d.getUTCDate() + 4 - (d.getUTCDay() || 7)); return Math.ceil(((d - Date.UTC(d.getUTCFullYear(), 0, 1)) / 86400000 + 1) / 7) }
  property var far: []
  Process {
    running: root.open
    command: ["bash", "-c", "for z in America/New_York Europe/London Europe/Berlin Asia/Tokyo; do echo \"$z $(TZ=$z date +%z)\"; done"]
    stdout: StdioCollector { onStreamFinished: root.far = text.trim().split("\n").map(function(l) { var p = l.split(" "), m = (p[1] || "").match(/^([+-])(\d\d)(\d\d)$/); return m ? { id: p[0], by: (m[1] === "-" ? -1 : 1) * (m[2] * 60 + Number(m[3])) } : null }).filter(Boolean) }
  }

  Item { id: keys; focus: true; Keys.onEscapePressed: root.dismissed() }

  Column {
    id: all
    x: 20; y: 18; width: parent.width - 40; spacing: 12
    Item {
      width: parent.width; height: 92
      Label { id: hour; x: -3; height: 66; text: Qt.formatTime(root.now, "HH:mm"); font.family: Look.display; font.pixelSize: 64; font.weight: Font.Light; font.features: ({ tnum: 1 }) }
      Label { x: hour.implicitWidth + 4; y: 30; height: 28; text: Qt.formatTime(root.now, "ss"); font.family: Look.display; font.pixelSize: 24; font.weight: Font.Light; color: Look.dim; font.features: ({ tnum: 1 }) }
      Label { y: 70; height: 20; width: parent.width; text: { var s = Store.locale.toString(root.now, Store.t("clock.date")); return s.charAt(0).toUpperCase() + s.slice(1) } color: Look.dim }
    }
    Column {
      width: parent.width; spacing: 8
      Rectangle { width: parent.width; height: 5; radius: 2.5; color: Look.line; Rectangle { height: 5; radius: 2.5; color: Look.accent; width: parent.width * root.day / root.days } }
      Item {
        width: parent.width; height: 18
        Label { height: parent.height; font.pixelSize: 12; color: Look.dim; font.features: ({ tnum: 1 }); text: Store.t("clock.day").replace("%1", root.day).replace("%2", root.days) }
        Label { anchors.right: parent.right; height: parent.height; font.pixelSize: 12; color: Look.dim; font.features: ({ tnum: 1 }); text: Store.t("clock.week").replace("%1", root.week) }
      }
    }
    Rectangle { width: parent.width; height: 1; color: Look.line }
    Column {
      width: parent.width
      Repeater {
        model: root.far.length || 4
        Item {
          id: place
          required property int index
          readonly property var one: root.far[index] || null
          // The minutes between there and here.
          readonly property int gap: one ? one.by + root.now.getTimezoneOffset() : 0
          readonly property date then: new Date(root.now.getTime() + gap * 60000)
          width: parent.width; height: 44
          Label { y: 4; height: 19; width: 170; text: place.one ? Store.t("clock." + place.one.id.split("/")[1]) : ""; font.weight: Font.Medium }
          Label { y: 22; height: 16; width: 200; font.pixelSize: 11; color: Look.dim; text: { if (!place.one) return ""; var h = place.gap / 60, d = place.then.getDate() !== root.now.getDate(); return Store.t(d ? (place.gap > 0 ? "clock.tomorrow" : "clock.yesterday") : "clock.same") + (h ? ", " + (h > 0 ? "+" : "−") + Math.abs(h) + " h" : "") } }
          Label { anchors.right: parent.right; height: parent.height; text: place.one ? Qt.formatTime(place.then, "HH:mm") : ""; font.family: Look.display; font.pixelSize: 26; font.weight: Font.Light; font.features: ({ tnum: 1 }) }
        }
      }
    }
  }
}
