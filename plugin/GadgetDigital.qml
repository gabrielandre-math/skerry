import QtQuick
import "."

Item {
  implicitHeight: 158
  readonly property string panel: "clock"
  Column {
    x: 18; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 36; spacing: 4
    Label { width: parent.width; height: 14; text: Store.locale.dayName(Store.now.getDay(), Locale.LongFormat).toUpperCase(); font.pixelSize: 11; font.weight: Font.Bold; color: Look.crit }
    Label { x: -2; width: parent.width + 4; text: Qt.formatTime(Store.now, "HH:mm"); font.family: Look.display; elide: Text.ElideNone; font.pixelSize: 44; font.weight: Font.Light; font.features: ({ tnum: 1 }) }
    Label { width: parent.width; text: Store.locale.toString(Store.now, Store.t("g.digital.date")); font.pixelSize: 13; font.weight: Font.Medium; color: Look.dim }
  }
}
