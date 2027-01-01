import QtQuick
import "."

// The date over the hour, as the locked screen has it.
Column {
  id: hour
  property real grown: 1
  property color ink: "#ffffff"
  spacing: Math.round(-6 * grown)
  Label { anchors.horizontalCenter: parent.horizontalCenter; text: Store.locale.toString(Store.now, Store.t("cal.day")); font.pixelSize: Math.round(23 * hour.grown); font.weight: Font.DemiBold; color: Qt.alpha(hour.ink, 0.86) }
  Roll { anchors.horizontalCenter: parent.horizontalCenter; text: Store.locale.toString(Store.now, "HH:mm"); family: Look.display; size: Math.round(148 * hour.grown); color: hour.ink }
}
