import QtQuick
import "."

// The mark of the assistant in the bar. A click talks to it, and the pointer on it shows what it has. While it works with
// the conversation out of sight, it says here what it is at, and when it is done.
SideIsland {
  id: root
  property string place: ""
  lit: Services.talking
  readonly property bool away: Services.busy > 0 && !Services.talking
  property bool done: false
  onAwayChanged: { done = !away && !Services.talking; if (done) rest.restart() }
  Timer { id: rest; interval: 2600; onTriggered: root.done = false }
  onHoveredChanged: if (hovered) Store.nearing("assistant")
  onPlaceChanged: Store.marks[place] = root.glass
  Component.onDestruction: if (Store.marks[place] === root.glass) delete Store.marks[place]
  Connections { target: Store; function onReceived(screen) { if (screen === root.place) root.gulp() } }
  spacing: 7
  peek: Component { PeekAide {} }
  // With its card out, the conversation is that card growing.
  onClicked: Store.talk(root.shownCard || root.glass)
  Item {
    implicitWidth: 22; implicitHeight: 24; width: 22; height: 24
    Sigil {
      id: logo
      anchors.centerIn: parent; size: root.bare ? 18 : 21; busy: Services.busy > 0; calling: Services.fresh > 0 || Services.waiting > 0
      // Something came and was not seen, or waits for a yes.
      wears: Component { Item {
        Rectangle {
          visible: scale > 0.02; x: logo.size / 2 + 5; y: logo.size / 2 - 13; width: 8; height: 8; radius: 4; color: Services.waiting ? Look.warn : Look.accent
          scale: come.value
          Spring { id: come; target: Services.fresh > 0 || Services.waiting > 0 ? 1 : 0; kind: Pace.pop }
        }
      } }
    }
  }
  Shift { visible: root.flat && root.away && root.host.screen.width > 1500; width: Math.min(150, implicitWidth); font.pixelSize: 12; color: root.ink; text: Services.task }
  Beat { visible: root.away; on: root.away; spacing: root.flat ? 4 : 3 }
  Pop { visible: root.done; greets: true; text: "󰄬"; font.pixelSize: 14; color: Look.accent }
}
