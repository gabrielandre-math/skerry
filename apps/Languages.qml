import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import "Kit"

// The language of what we draw: the one of the system, or any that has its texts here. Omarchy knows how each one calls itself.
Rectangle {
  id: card
  property var page: null
  property bool open: false
  readonly property bool ready: shelf.value > 1
  property var known: ({})
  readonly property var all: {
    var some = []
    for (var i = 0; i < files.count; i++) { var code = files.get(i, "fileBaseName"); some.push([code, card.known[code] ? card.known[code].name : code]) }
    return some.sort(function(a, b) { return a[1].localeCompare(b[1]) })
  }
  readonly property var chosen: all.find(function(l) { return l[0] === Look.prefs.lang }) || null
  function pick(code) { Look.choose("lang", code); open = false }
  width: parent ? parent.width : 0; height: 60 + shelf.value; radius: 12; color: Look.fill; clip: true
  FolderListModel { id: files; folder: Qt.resolvedUrl("i18n"); nameFilters: ["*.json"]; showDirs: false }
  FileView { path: (Quickshell.env("OMARCHY_PATH") || "/usr/share/omarchy") + "/default/i18n/locales.json"; printErrors: false; onLoaded: { try { card.known = JSON.parse(text()) } catch (e) { } } }
  Label { x: 16; y: 11; height: implicitHeight; width: parent.width - where.width - 44; text: card.page.t("lang") }
  Shift { moves: false; x: 16; y: 32; width: parent.width - where.width - 44; text: card.page.t("lang.note"); font.pixelSize: 11; color: Look.dim }
  Press {
    id: where
    anchors.right: parent.right; anchors.rightMargin: 10; y: 14; width: spot.implicitWidth + 42; height: 32; radius: 10; base: Look.fillHover
    onClicked: card.open = !card.open
    Label { id: spot; x: 13; height: parent.height; font.pixelSize: 12; text: card.chosen ? card.chosen[1] : card.page.t("lang.system") }
    Glyph { anchors.right: parent.right; anchors.rightMargin: 8; width: 14; height: parent.height; text: "󰅀"; font.pixelSize: 13; color: Look.dim; rotation: card.open ? 180 : 0; Behavior on rotation { NumberAnimation { duration: Pace.still(180); easing.type: Easing.OutCubic } } }
  }
  Spring { id: shelf; target: card.open ? tongues.height + 16 : 0; kind: Pace.move; rest: 0.1 }
  Flow {
    id: tongues
    x: 16; y: 62; width: parent.width - 32; spacing: 8; visible: card.ready; opacity: Math.min(1, shelf.value / Math.max(1, height))
    Pieces.Pick { height: 32; text: card.page.t("lang.system"); on: !card.chosen; onClicked: card.pick("") }
    Repeater { model: card.all; Pieces.Pick { required property var modelData; height: 32; text: modelData[1]; on: card.chosen !== null && card.chosen[0] === modelData[0]; onClicked: card.pick(modelData[0]) } }
  }
}
