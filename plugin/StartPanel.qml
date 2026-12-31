import QtQuick
import Quickshell
import qs.Commons
import "."

Sheet {
  id: root
  panelWidth: 620
  panelHeight: Math.min(roomHeight, 640)
  focusItem: search.input

  readonly property bool searching: finder.searching
  property bool reveal: false
  readonly property alias results: finder.results
  onOpenChanged: if (open) { search.text = ""; finder.cursor = 0; grid.contentY = 0; more.close(); reveal = false }
  Finder { id: finder; query: search.text.trim(); onDone: root.dismissed() }

  Field {
    id: search
    x: 18; y: 18; width: parent.width - 36; height: 46
    size: 16; icon: "󰍉"; hint: Store.t("search.hint")
    onAccepted: if (root.searching) finder.choose(finder.cursor)
    input.Keys.onPressed: function(e) {
      if (e.key === Qt.Key_Escape) { if (more.open) more.close(); else if (root.searching) search.text = ""; else root.dismissed(); e.accepted = true }
      else if (e.key === Qt.Key_Down || (e.key === Qt.Key_Tab && root.searching)) { finder.step(1); e.accepted = true }
      else if (e.key === Qt.Key_Up || (e.key === Qt.Key_Backtab && root.searching)) { finder.step(-1); e.accepted = true }
    }
  }

  component AppTile: Press {
    id: tile
    required property var modelData
    required property int index
    property int line: 0
    // A wave that spreads from the button upwards.
    readonly property real here: line + index / 6 > 6 ? 1 : root.due(Math.max(0, 6 - line - Math.floor(index / 6)) * 0.75 + Math.abs(index % 6 - 2.5) * 0.35)
    readonly property bool buried: Store.buried.indexOf(modelData.id) >= 0
    opacity: here * (buried ? 0.45 : 1); scale: 0.86 + 0.14 * here
    transform: Translate { y: (1 - tile.here) * 14 }
    width: Math.floor((root.panelWidth - 36) / 6); height: 88; radius: 16
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    onClicked: function(mouse) { if (mouse.button === Qt.RightButton) { var p = tile.mapToItem(more.parent, mouse.x, mouse.y); more.show(modelData, p) } else { var app = modelData; root.dismissed(); Store.launch(app) } }
    Suit { id: appIcon; anchors.horizontalCenter: parent.horizontalCenter; y: Look.tiles ? 9 : 12; width: Look.tiles ? 44 : 38; height: width; entry: tile.modelData; scale: tile.hovered ? 1.08 : 1; Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } } }
    Rectangle { anchors.fill: appIcon; radius: 10; color: Look.fillHover; visible: appIcon.status !== Image.Ready && appIcon.status !== Image.Loading; Label { anchors.centerIn: parent; text: tile.modelData.name.charAt(0).toUpperCase(); font.pixelSize: 17; font.weight: Font.DemiBold; color: Look.dim } }
    Label { x: 4; y: 60; width: parent.width - 8; horizontalAlignment: Text.AlignHCenter; text: tile.modelData.name; font.pixelSize: 12 }
  }

  Flickable {
    id: grid
    visible: !root.searching
    x: 18; y: 78; width: parent.width - 36; height: parent.height - 78 - 16
    contentHeight: all.height
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    Column {
      id: all
      width: parent.width
      spacing: 6
      Label { x: 8; text: Store.t("pinned"); color: Look.dim; font.weight: Font.DemiBold }
      Flow { width: parent.width; Repeater { model: Store.pins.map(function(id) { return DesktopEntries.byId(id) }).filter(Boolean); AppTile {} } }
      Label { visible: recents.count > 0; x: 8; text: Store.t("recent"); color: Look.dim; font.weight: Font.DemiBold }
      Flow { width: parent.width; Repeater { id: recents; model: Store.recent.map(function(id) { return DesktopEntries.byId(id) }).filter(Boolean); AppTile { line: 1 } } }
      Label { x: 8; text: Store.t("allApps"); color: Look.dim; font.weight: Font.DemiBold }
      Flow { width: parent.width; Repeater { model: root.reveal ? Store.allApps : Store.apps; AppTile { line: 2 } } }
      Press {
        visible: Store.buried.length > 0
        width: revealWord.implicitWidth + 24; height: 32; radius: 10
        onClicked: root.reveal = !root.reveal
        Label { id: revealWord; anchors.centerIn: parent; text: Store.t(root.reveal ? "app.hideHidden" : "app.showHidden").replace("%1", Store.buried.length); color: Look.dim; font.pixelSize: 12 }
      }
    }
  }

  TileMenu { id: more; onLaunched: root.dismissed() }

  Hits { visible: root.searching; finder: finder; x: 18; y: 74; width: parent.width - 36 }
}
