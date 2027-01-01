import QtQuick
import QtQuick.Controls.Basic as C
import Quickshell
import "Kit"

// The places at the side: the folders one goes to, the ones the person keeps there, the trash and the disks. Files can be
// dropped on any of them, and a disk that is not in use yet comes up on a click.
Item {
  id: side
  required property var app
  readonly property var places: app.places.concat(app.pins.map(function(p) { return { path: p, glyph: "󰉋", pin: true } })).concat([{ name: "trash", path: app.trashDir, glyph: "󰩺", bin: true }])
  readonly property int at: places.findIndex(function(p) { return p.path === app.path })
  signal asked(real x, real y, string what, var thing)

  component Fold: Press {
    id: fold
    property alias text: foldName.text
    property bool shut: false
    width: list.width; height: 28; radius: 8; activeFocusOnTab: false
    Label { id: foldName; x: 10; height: parent.height; font.pixelSize: 11; font.weight: Font.Medium; color: Look.dim }
    Glyph { anchors.right: parent.right; anchors.rightMargin: 7; width: 16; height: parent.height; text: "󰅀"; font.pixelSize: 13; color: Look.dim; opacity: fold.hovered || fold.shut ? 1 : 0; rotation: fold.shut ? -90 : 0; Behavior on rotation { NumberAnimation { duration: Pace.still(160); easing.type: Easing.OutCubic } } Behavior on opacity { NumberAnimation { duration: Pace.tint } } }
  }
  // Opens and closes what is under a title without a jump.
  component Folded: Item {
    id: folded
    property bool shut: false
    default property alias body: inner.data
    width: list.width; height: inner.height * tuck.value; clip: tuck.value < 1; visible: tuck.value > 0
    Spring { id: tuck; target: folded.shut ? 0 : 1; value: folded.shut ? 0 : 1; kind: Pace.unfold }
    Column { id: inner; width: parent.width; spacing: 1; opacity: tuck.value }
  }

  Flickable {
    id: roll
    anchors.fill: parent; contentHeight: list.height + 18; clip: true; boundsBehavior: Flickable.StopAtBounds; interactive: false
    Reel { flick: roll }
    C.ScrollBar.vertical: Rail {}
    MouseArea { width: roll.width; height: Math.max(roll.height, roll.contentHeight); acceptedButtons: Qt.RightButton; onPressed: function(m) { var p = mapToItem(null, m.x, m.y); side.app.finger = this; side.asked(p.x, p.y, "ground", null) } }
    Column {
      id: list
      x: 8; y: 8; width: parent.width - 16
      Fold { text: side.app.t("quick"); shut: side.app.noPlaces; onClicked: side.app.noPlaces = !side.app.noPlaces }
      Folded {
        shut: side.app.noPlaces
        Item {
          width: list.width; height: rows.height
          Rectangle {
            x: 0; y: placeAt.value; width: parent.width; height: 32; radius: 9; color: Look.fillHover
            opacity: side.at >= 0 ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Pace.fade } }
            readonly property int now: side.at
            onNowChanged: if (now >= 0) { if (opacity === 0) placeAt.jump(now * 33); placeAt.target = now * 33 }
            Component.onCompleted: if (now >= 0) { placeAt.target = now * 33; placeAt.jump(now * 33) }
            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 3; height: 16; radius: 1.5; color: Look.accent }
            Spring { id: placeAt; kind: Pace.move; rest: 0.05 }
          }
          Column {
            id: rows
            width: parent.width; spacing: 1
            add: Arrive {}
            move: Transition { NumberAnimation { properties: "y"; duration: Pace.turn; easing.type: Easing.OutCubic } }
            Repeater {
              model: ScriptModel { values: side.places.map(function(p) { return p.path }) }
              Press {
                id: place
                required property string modelData
                required property int index
                property var it: ({})
                readonly property var now: side.places.find(function(p) { return p.path === modelData })
                onNowChanged: if (now) it = now
                width: rows.width; height: 32; radius: 9; activeFocusOnTab: false
                base: land.containsDrag ? Qt.alpha(Look.accent, 0.26) : "transparent"
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                onClicked: function(m) {
                  if (m.button === Qt.MiddleButton) side.app.openTab(modelData, true)
                  else if (m.button === Qt.RightButton) { var p = mapToItem(null, m.x, m.y); side.app.finger = finger; side.asked(p.x, p.y, it.bin ? "trash" : "place", it) }
                  else side.app.go(modelData)
                }
                Glyph { x: 10; height: parent.height; width: 18; text: place.it.glyph || ""; font.pixelSize: 15; color: side.app.path === place.modelData ? Look.accent : Look.dim; scale: land.containsDrag ? 1.2 : 1; Behavior on scale { NumberAnimation { duration: Pace.still(140); easing.type: Easing.OutBack } } }
                Label { x: 38; width: parent.width - 46 - (held.visible ? held.implicitWidth + 8 : 0); height: parent.height; text: place.it.name ? side.app.t(place.it.name) : side.app.title(place.modelData); elide: Text.ElideMiddle }
                Label { id: held; visible: place.it.bin === true && side.app.trashCount > 0; anchors.right: parent.right; anchors.rightMargin: 11; height: parent.height; text: side.app.count(side.app.trashCount); font.pixelSize: 11; color: Look.faint }
                DropArea {
                  id: land
                  anchors.fill: parent; keys: ["text/uri-list"]
                  onEntered: function(d) { if (!place.it.bin) spring.restart(); side.app.aim(place.modelData, d) }
                  onExited: { spring.stop(); side.app.aim("", null) }
                  onDropped: function(d) { spring.stop(); side.app.aim("", null); side.app.land(d, place.modelData) }
                }
                Timer { id: spring; interval: 1000; onTriggered: side.app.go(place.modelData) }
              }
            }
          }
        }
      }
      Item { width: 1; height: 10 }
      Fold { text: side.app.t("drives"); shut: side.app.noDrives; onClicked: side.app.noDrives = !side.app.noDrives }
      Folded {
        shut: side.app.noDrives
        Repeater {
          model: ScriptModel { values: side.app.disks.map(function(d) { return d.dev }) }
          Item {
            id: drive
            required property string modelData
            property var it: ({ name: "", size: 0, free: 0, path: "", plug: false, root: false })
            readonly property var now: side.app.disks.find(function(d) { return d.dev === modelData })
            onNowChanged: if (now) it = now
            readonly property bool up: !!it.path
            readonly property bool waits: modelData !== "" && side.app.mounting === modelData
            readonly property real used: up && it.size ? 1 - it.free / it.size : 0
            width: list.width; height: up ? 52 : 40
            Behavior on height { NumberAnimation { duration: Pace.turn; easing.type: Easing.OutCubic } }
            Press {
            anchors.fill: parent; radius: 10; activeFocusOnTab: false
            base: dropped.containsDrag ? Qt.alpha(Look.accent, 0.26) : drive.up && side.app.path === drive.it.path ? Look.fillHover : "transparent"
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
            onClicked: function(m) {
              if (m.button === Qt.RightButton) { var p = mapToItem(null, m.x, m.y); side.app.finger = finger; side.asked(p.x, p.y, "disk", drive.it) }
              else if (!drive.up) side.app.mount(drive.it, true)
              else if (m.button === Qt.MiddleButton) side.app.openTab(drive.it.path, true)
              else side.app.go(drive.it.path)
            }
            Crisp { x: 8; y: (parent.height - height) / 2 - (drive.up ? 4 : 0); width: 21; height: 21; source: Qt.resolvedUrl("Kit/icons/places/" + (drive.it.plug ? "disk-usb" : "small/disk") + ".svg"); pixels: 64; opacity: drive.up ? 1 : 0.5 }
            Label { x: 38; y: 6; width: parent.width - 46 - (out.visible ? 26 : 0); text: side.app.diskName(drive.it); elide: Text.ElideMiddle }
            Label { x: 38; y: 22; width: parent.width - 46 - (out.visible ? 26 : 0); font.pixelSize: 11; color: Look.dim; text: drive.waits ? side.app.t("fm.mounting") : !drive.up ? side.app.bytes(drive.it.size) : side.app.t("free").arg(side.app.bytes(drive.it.free)).arg(side.app.bytes(drive.it.size)) }
            Rectangle { visible: drive.up; x: 38; y: 41; width: parent.width - 48; height: 4; radius: 2; color: Look.line; Rectangle { height: 4; radius: 2; width: Math.max(4, parent.width * drive.used); color: drive.used > 0.92 ? Look.crit : Look.accent; Behavior on width { NumberAnimation { duration: Pace.slow; easing.type: Easing.OutCubic } } } }
            }
            Press { id: out; visible: drive.up && drive.it.plug; x: parent.width - 30; y: 7; width: 24; height: 24; radius: 8; activeFocusOnTab: false; onClicked: side.app.eject(drive.it); Glyph { anchors.fill: parent; text: "󰇪"; font.pixelSize: 14; color: Look.dim } Tip { visible: out.hovered; text: side.app.t("fm.eject") } }
            DropArea {
              id: dropped
              anchors.fill: parent; keys: ["text/uri-list"]; enabled: drive.up
              onEntered: function(d) { side.app.aim(drive.it.path, d) }
              onExited: side.app.aim("", null)
              onDropped: function(d) { side.app.aim("", null); side.app.land(d, drive.it.path) }
            }
          }
        }
      }
    }
  }
}
