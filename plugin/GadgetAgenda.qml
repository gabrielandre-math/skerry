import QtQuick
import "."

// What is marked for today and the next days: what was written in the calendar here, and what the assistant brought from the one of the person.
Item {
  id: gadget
  readonly property string panel: "calendar"
  readonly property var list: {
    var at = Qt.formatTime(Store.now, "HH:mm")
    var mine = Store.events.filter(function(e) { return e.day > Store.today || e.day === Store.today && (!e.time || e.time >= at) }).sort(function(a, b) { return a.day + (a.time || "") < b.day + (b.time || "") ? -1 : 1 }).map(function(e) { return { when: e.day === Store.today ? e.time || Store.t("g.agenda.today") : Store.locale.toString(new Date(e.day + "T12:00"), "ddd d") + (e.time ? ", " + e.time : ""), title: e.title, own: true } })
    var brought = Services.matters.filter(function(i) { return i.service === "google-calendar" }).map(function(i) { return { when: i.when || "", title: i.title, url: i.url } })
    return mine.concat(brought).slice(0, 4)
  }
  implicitHeight: 48 + (list.length ? list.length * 32 : 40) + 12
  Label { x: 18; y: 15; text: Store.t("g.agenda"); font.pixelSize: 14; font.weight: Font.DemiBold }
  Label { anchors.right: parent.right; anchors.rightMargin: 18; y: 17; font.pixelSize: 12; color: Look.dim; text: Store.locale.toString(Store.now, "ddd d MMM") }
  Label { visible: !gadget.list.length; x: 18; y: 44; height: 40; width: parent.width - 36; text: Store.t("g.agenda.none"); color: Look.dim }
  Column {
    x: 18; y: 46; width: parent.width - 36
    Repeater {
      model: gadget.list.length
      Item {
        id: row
        required property int index
        readonly property var one: gadget.list[index] || ({ when: "", title: "" })
        width: parent.width; height: 32
        Rectangle { y: 7; width: 3; height: 18; radius: 1.5; color: row.one.own ? Look.accent : Look.dim }
        Label { x: 14; height: parent.height; width: 92; text: row.one.when; font.pixelSize: 12; color: Look.dim; font.features: ({ tnum: 1 }) }
        Label { x: 110; height: parent.height; width: parent.width - x; text: row.one.title }
      }
    }
  }
}
