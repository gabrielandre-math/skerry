import QtQuick
import "."

Item {
  implicitHeight: 158
  readonly property string panel: "calendar"
  Column {
    id: month
    x: 14; y: 13; width: parent.width - 28
    readonly property int weekStart: Store.locale.firstDayOfWeek % 7
    readonly property date first: { var k = Store.today.split("-"); return new Date(Number(k[0]), Number(k[1]) - 1, 1) }
    readonly property int blank: (first.getDay() - weekStart + 7) % 7
    readonly property int days: new Date(first.getFullYear(), first.getMonth() + 1, 0).getDate()
    readonly property int day: Number(Store.today.split("-")[2])
    Label { x: 3; height: 19; text: Store.monthName(month.first).toLocaleUpperCase(Store.locale); font.pixelSize: 11; font.weight: Font.Bold; color: Look.crit }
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
          Rectangle { visible: parent.n > 0 && parent.n !== month.day && Sense.marked(Store.today.slice(0, 8) + (parent.n < 10 ? "0" : "") + parent.n); anchors.horizontalCenter: parent.horizontalCenter; y: 14; width: 3; height: 3; radius: 1.5; color: Look.accent; opacity: parent.n < month.day ? 0.45 : 1 }
          Label { visible: parent.n > 0; anchors.centerIn: parent; text: parent.n; font.pixelSize: 10; font.weight: Font.DemiBold; font.features: ({ tnum: 1 }); color: parent.n === month.day ? "#ffffff" : (parent.index + month.weekStart) % 7 % 6 === 0 ? Look.dim : Look.text }
        }
      }
    }
  }
}
