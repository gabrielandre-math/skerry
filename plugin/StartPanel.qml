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

  // It is the mark that opens this one.
  air: 0.7; airStays: true

  Field {
    id: search
    x: 18; y: 18; width: parent.width - 36; height: 46
    size: 16; icon: "󰍉"; hint: Store.t("search.hint")
    onAccepted: if (root.searching) finder.choose(finder.cursor)
    input.Keys.onPressed: function(e) {
      if (e.key === Qt.Key_Escape) { if (more.open) more.close(); else if (root.searching) search.text = ""; else root.dismissed(); e.accepted = true }
      else if (e.key === Qt.Key_Down && !root.searching) { root.walk(0, 1); e.accepted = true }
      else if (e.key === Qt.Key_Down || (e.key === Qt.Key_Tab && root.searching)) { finder.step(1); e.accepted = true }
      else if (e.key === Qt.Key_Up || (e.key === Qt.Key_Backtab && root.searching)) { finder.step(-1); e.accepted = true }
    }
  }

  // The arrows go from app to app, the nearest in that direction; above the first line is the search again.
  property var tiles: []
  property Item stood: null
  function walk(dx, dy) {
    var from = stood && stood.activeFocus ? stood.mapToItem(all, stood.width / 2, stood.height / 2) : Qt.point(0, 0), best = null, far = 1e9
    tiles.forEach(function(t) {
      var p = t.mapToItem(all, t.width / 2, t.height / 2), x = p.x - from.x, y = p.y - from.y
      if (dx ? Math.abs(y) > 4 || x * dx < 4 : y * dy < 4) return
      var d = dx ? Math.abs(x) : Math.abs(y) * 8 + Math.abs(x)
      if (d < far) { far = d; best = t }
    })
    if (best) best.forceActiveFocus(); else if (dy < 0) search.input.forceActiveFocus()
  }
  function reveals(tile) {
    var y = tile.mapToItem(all, 0, 0).y, to = Math.max(0, Math.min(all.height - grid.height, y < grid.contentY + 30 ? y - 30 : y + tile.height > grid.contentY + grid.height ? y + tile.height - grid.height : grid.contentY))
    if (to !== grid.contentY) wheel.to(to)
  }

  component AppTile: Press {
    id: tile
    Component.onCompleted: root.tiles.push(tile)
    Component.onDestruction: root.tiles = root.tiles.filter(function(t) { return t !== tile })
    onActiveFocusChanged: if (activeFocus) { root.stood = tile; root.reveals(tile) }
    required property var modelData
    required property int index
    property int line: 0
    // A wave that spreads from the button upwards.
    readonly property real here: line + index / 6 > 6 ? 1 : root.due(Math.max(0, 6 - line - Math.floor(index / 6)) * 0.75 + Math.abs(index % 6 - 2.5) * 0.35)
    readonly property bool buried: Store.buried.indexOf(modelData.id) >= 0
    opacity: here * (buried ? 0.45 : 1); scale: 0.86 + 0.14 * here
    transform: Translate { y: (1 - tile.here) * 14 }
    width: Math.floor((root.panelWidth - 36) / 6); height: 88; radius: 16; give: 3
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    onClicked: function(mouse) { if (mouse.button === Qt.RightButton) { var p = tile.mapToItem(more.parent, mouse.x, mouse.y); more.show(modelData, p, tile.finger) } else { var app = modelData; root.dismissed(); Store.launch(app) } }
    Suit { id: appIcon; anchors.horizontalCenter: parent.horizontalCenter; y: Look.tiles ? 9 : 12; width: Look.tiles ? 44 : 38; height: width; entry: tile.modelData; scale: lift.value; Spring { id: lift; target: tile.hovered ? 1.05 : 1; kind: Pace.quick } }
    Rectangle { anchors.fill: appIcon; radius: 10; color: Look.fillHover; visible: appIcon.status !== Image.Ready && appIcon.status !== Image.Loading; Label { anchors.centerIn: parent; text: tile.modelData.name.charAt(0).toUpperCase(); font.pixelSize: 17; font.weight: Font.DemiBold; color: Look.dim } }
    Label { x: 2; y: 59; width: parent.width - 4; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; maximumLineCount: 2; lineHeight: 0.9; text: Store.called(tile.modelData); font.pixelSize: 12 }
  }

  Flickable {
    id: grid
    Reel { id: wheel; flick: grid }
    visible: turn.value < 0.99; enabled: !root.searching; opacity: 1 - turn.value
    x: 18; y: 78; width: parent.width - 36; height: parent.height - 78 - 16
    contentHeight: all.height
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    Keys.onPressed: function(e) {
      e.accepted = true
      if (e.key === Qt.Key_Left) root.walk(-1, 0)
      else if (e.key === Qt.Key_Right) root.walk(1, 0)
      else if (e.key === Qt.Key_Up) root.walk(0, -1)
      else if (e.key === Qt.Key_Down) root.walk(0, 1)
      else if (e.key === Qt.Key_Menu && root.stood) more.show(root.stood.modelData, root.stood.mapToItem(more.parent, root.stood.width / 2, root.stood.height / 2))
      else if (e.key === Qt.Key_Backspace) search.input.forceActiveFocus()
      // A letter typed on an app is the start of a search.
      else if (/^[^\x00-\x20\x7f]$/.test(e.text) && !(e.modifiers & (Qt.ControlModifier | Qt.AltModifier))) { search.input.forceActiveFocus(); search.input.insert(search.input.length, e.text) }
      else e.accepted = false
    }
    Column {
      id: all
      width: parent.width
      spacing: 6
      Label { x: 8; text: Store.t("pinned"); color: Look.dim; font.weight: Font.DemiBold }
      Flow { width: parent.width; Repeater { model: Store.entriesOf(Store.pins); AppTile {} } }
      Label { visible: recents.count > 0; x: 8; text: Store.t("recent"); color: Look.dim; font.weight: Font.DemiBold }
      Flow { width: parent.width; Repeater { id: recents; model: Store.entriesOf(Store.recent); AppTile { line: 1 } } }
      Label { x: 8; text: Store.t("allApps"); color: Look.dim; font.weight: Font.DemiBold }
      Flow { width: parent.width; Repeater { model: root.reveal ? Store.allApps : Store.apps; AppTile { line: 2 } } }
      Act { visible: Store.buried.length > 0; height: 32; pad: 24; base: "transparent"; ink: Look.dim; text: Store.t(root.reveal ? "app.hideHidden" : "app.showHidden").replace("%1", Store.buried.length); onClicked: root.reveal = !root.reveal }
    }
  }

  TileMenu { id: more; onLaunched: root.dismissed() }

  Spring { id: turn; target: root.searching ? 1 : 0; kind: Pace.swap }
  Hits { visible: root.searching; opacity: turn.value; finder: finder; x: 18; y: 74 + (1 - turn.value) * 12; width: parent.width - 36 }
}
