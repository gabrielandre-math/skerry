import QtQuick
import "."

Item {
  id: gadget
  implicitHeight: 158
  readonly property string panel: "clock"
  component Hand: Rectangle {
    property real turn: 0
    property real long: 40
    width: 4; height: long; radius: width / 2; color: Look.text; antialiasing: true
    x: (parent.width - width) / 2; y: parent.height / 2 - long
    transform: Rotation { origin.x: width / 2; origin.y: long; angle: turn }
  }
  Item {
    id: dial
    anchors.centerIn: parent; width: 130; height: 130
    readonly property real minutes: Store.now.getHours() * 60 + Store.now.getMinutes()
    Repeater {
      model: 60
      Rectangle {
        required property int index
        readonly property bool big: index % 5 === 0
        width: big ? 2.4 : 1.4; height: big ? 8 : 5; radius: width / 2; antialiasing: true
        color: big ? Look.text : Look.faint
        x: 65 - width / 2; y: 0
        transform: Rotation { origin.x: width / 2; origin.y: 65; angle: index * 6 }
      }
    }
    Repeater {
      model: [12, 3, 6, 9]
      Label {
        required property int modelData
        readonly property real a: modelData * Math.PI / 6
        x: 65 + 43 * Math.sin(a) - width / 2; y: 65 - 43 * Math.cos(a) - height / 2
        text: modelData; font.pixelSize: 17; font.weight: Font.DemiBold
      }
    }
    Hand { long: 33; width: 5; turn: dial.minutes / 2 }
    Hand { long: 52; width: 4; turn: (dial.minutes % 60) * 6 }
    Rectangle { anchors.centerIn: parent; width: 9; height: 9; radius: 5; color: Look.accent }
  }
}
