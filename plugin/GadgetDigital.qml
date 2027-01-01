import QtQuick
import "."

Item {
  implicitHeight: 158
  readonly property string panel: "clock"
  Column {
    x: 18; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 36; spacing: 4
    Label { width: parent.width; height: 14; text: Store.locale.dayName(Store.now.getDay(), Locale.LongFormat).toUpperCase(); font.pixelSize: 11; font.weight: Font.Bold; color: Look.crit }
    Roll { x: -2; text: Qt.formatTime(Store.now, "HH:mm"); family: Look.display; size: 44; weight: Font.Light }
    Label { width: parent.width; text: Store.locale.toString(Store.now, Store.t("g.digital.date")); font.pixelSize: 13; font.weight: Font.Medium; color: Look.dim }
  }
}
