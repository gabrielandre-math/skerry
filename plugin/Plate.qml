import QtQuick
import "."

// The rounded square an icon sits on.
Rectangle {
  radius: width * 0.27
  gradient: Gradient {
    GradientStop { position: 0; color: Look.pale ? "#ffffff" : "#4a4b52" }
    GradientStop { position: 1; color: Look.pale ? "#e6e7ec" : "#232428" }
  }
  border.width: 1; border.color: Look.pale ? Qt.rgba(0, 0, 0, 0.1) : Qt.rgba(1, 1, 1, 0.16)
}
