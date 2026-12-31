import QtQuick
import "."

// Four small screens; the filled strip is where the information group goes.
Item {
  id: pick
  height: 40
  signal picked()
  Label { x: 4; height: parent.height; color: Look.dim; text: Store.t("edge") }
  Row {
    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
    spacing: 6
    Repeater {
      model: ["left", "top", "right", "bottom"]
      Press {
        id: choice
        required property string modelData
        readonly property bool upright: modelData === "left" || modelData === "right"
        objectName: "edge-" + modelData
        width: 44; height: 34; radius: 10; base: Look.fill
        selected: Store.edge === modelData
        onClicked: { pick.picked(); Store.setEdge(modelData) }
        Rectangle {
          anchors.centerIn: parent; width: 24; height: 17; radius: 5
          color: "transparent"; border.width: 1.5; border.color: choice.selected ? Look.accentText : Look.dim
          Rectangle {
            width: choice.upright ? 3 : 12; height: choice.upright ? 9 : 3; radius: 1.5
            color: choice.selected ? Look.accentText : Look.text
            x: choice.modelData === "left" ? 3 : choice.modelData === "right" ? parent.width - width - 3 : (parent.width - width) / 2
            y: choice.modelData === "top" ? 3 : choice.modelData === "bottom" ? parent.height - height - 3 : (parent.height - height) / 2
          }
        }
      }
    }
  }
}
