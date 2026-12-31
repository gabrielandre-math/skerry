import QtQuick

Item {
  required property var host
  implicitWidth: Number(host.setting("size", 8))
  implicitHeight: implicitWidth
}
