import QtQuick
import "."

// The rounded square an icon sits on.
Rectangle {
  property bool dark: !Look.pale
  radius: width * 0.27
  gradient: Gradient {
    GradientStop { position: 0; color: dark ? "#4a4b52" : "#ffffff" }
    GradientStop { position: 1; color: dark ? "#232428" : "#e6e7ec" }
  }
  border.width: 1; border.color: dark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.1)
}
