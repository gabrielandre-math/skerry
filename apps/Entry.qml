import QtQuick
import "Kit"

// One line of a board: what it is, a word about it, and its control at the end, or under it when there is no room.
Item {
  id: line
  property string title: ""
  property string note: ""
  property bool first: false
  property bool warns: false
  default property alias control: slot.data
  readonly property bool tight: slot.width > width * 0.62
  width: parent ? parent.width : 0
  height: tight ? said.height + slot.height + 26 : Math.max(48, said.height + 20, slot.height + 14)
  Rectangle { visible: !line.first; width: parent.width; height: 1; color: Look.line }
  Column {
    id: said
    y: line.tight ? 9 : (line.height - height) / 2; width: line.tight ? line.width : line.width - slot.width - (slot.width ? 16 : 0); spacing: 2
    Label { width: parent.width; text: line.title }
    Pieces.Plain { visible: line.note !== ""; width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 3; color: line.warns ? Look.warn : Look.dim; text: line.note }
  }
  Item { id: slot; x: line.tight ? 0 : parent.width - width; y: line.tight ? said.y + said.height + 9 : (line.height - height) / 2; width: childrenRect.width; height: childrenRect.height }
}
