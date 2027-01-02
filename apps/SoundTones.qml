import QtQuick
import Quickshell
import Quickshell.Io
import "Kit"

// The sounds of the desktop: how loud, which tone, and what is worth one. A click plays it, even with the sounds off.
Column {
  id: chimes
  property var page: null
  function t(k) { return page.t("t." + k) }
  width: parent ? parent.width : 0; spacing: 6

  readonly property string folder: Qt.resolvedUrl("Kit/sounds").toString().replace("file://", "")
  // How long each one lasts, and its shape.
  property var shapes: ({})
  FileView { path: chimes.folder + "/shapes.json"; printErrors: false; onLoaded: { try { chimes.shapes = JSON.parse(text()) } catch (e) {} } }
  readonly property var tones: ["pebble", "dew", "pier", "lighthouse", "reed", "cedar", "porcelain", "amber", "moss", "swallow", "step", "drizzle"]
  readonly property var rings: ["veranda", "ridge", "tide", "tram", "lantern", "backyard"]
  readonly property var moments: [["notices", ["attention", "error", "success"]], ["people", ["message", "mention", "email", "message-sent"]], ["agenda", ["event", "reminder", "timer", "alarm"]],
    ["assistant", ["assistant-listens", "assistant-answers", "assistant-done", "assistant-needs"]], ["files", ["trash-in", "trash", "copy"]], ["capture", ["shot", "record-start", "record-stop"]],
    ["devices", ["device", "device-out", "charger", "battery"]], ["session", ["welcome", "lock", "unlock"]], ["focus", ["focus-on", "focus-off", "theme"]], ["touch", ["snap", "limit"]], ["volume", ["volume"]]]
  readonly property var off: Look.prefs.soundOff || []
  function turn(what) { Look.choose("soundOff", off.indexOf(what) >= 0 ? off.filter(function(o) { return o !== what }) : off.concat([what])) }

  // ---- hearing one: the helper ends the one before. The second click is for silence.
  property string playing: ""
  property real gone: 0
  NumberAnimation { id: run; target: chimes; property: "gone"; from: 0; to: 1; onFinished: chimes.playing = "" }
  function hear(name) {
    var again = playing === name
    run.stop(); gone = 0; playing = again ? "" : name
    Quickshell.execDetached(again ? [page.tool, "sound", "stop"] : [page.tool, "sound", "sample", folder, name])
    if (!again) { run.duration = Math.max(200, (shapes[name] ? shapes[name][0] : 1) * 1000 + 80); run.start() }
  }
  Component.onDestruction: if (playing !== "") Quickshell.execDetached([page.tool, "sound", "stop"])

  // A tone among others: its name and what it looks like.
  component Tone: Press {
    id: tone
    required property string file
    property string name: ""
    property bool on: false
    readonly property bool live: chimes.playing === file
    readonly property string shape: chimes.shapes[file] ? chimes.shapes[file][1] : ""
    height: 62; radius: 11; base: on ? Look.fillHover : "transparent"; hover: on ? Look.fillHover : Look.fill
    Rectangle { anchors.fill: parent; radius: 11; color: "transparent"; border.width: tone.on ? 1.5 : 1; border.color: tone.on ? Look.accent : Look.line; Behavior on border.color { ColorAnimation { duration: 140 } } }
    Label { x: 12; y: 9; width: parent.width - 24; text: tone.name; font.pixelSize: 12; color: tone.on || tone.live ? Look.text : Look.dim }
    Row {
      id: bars
      x: 12; y: 30; height: 22; spacing: 2
      readonly property real slot: (tone.width - 24 + spacing) / 30
      Repeater {
        model: tone.shape.length
        Rectangle {
          required property int index
          anchors.verticalCenter: parent.verticalCenter
          width: Math.max(1, bars.slot - bars.spacing); radius: width / 2; height: Math.max(width, parseInt(tone.shape.charAt(index), 16) / 15 * 22)
          color: tone.live && index / 30 < chimes.gone ? Look.accent : Qt.alpha(Look.text, tone.on ? 0.42 : 0.24)
          Behavior on color { ColorAnimation { duration: 160 } }
        }
      }
    }
  }
  component Shelf: Rectangle {
    id: shelf
    property string title: ""
    property string folder: ""
    property var list: []
    property string key: ""
    width: parent.width; radius: 12; color: Look.fill; height: grid.height + 54
    Label { x: 16; y: 12; width: parent.width - 32; text: shelf.title }
    Grid {
      id: grid
      x: 14; y: 40; width: parent.width - 28; columns: width > 620 ? 6 : width > 430 ? 4 : 3; spacing: 8
      Repeater {
        model: shelf.list
        Tone {
          required property string modelData
          width: (grid.width - grid.spacing * (grid.columns - 1)) / grid.columns
          file: shelf.folder + "/" + modelData; name: chimes.t(modelData); on: Look.prefs[shelf.key] === modelData
          onClicked: { if (!on) Look.choose(shelf.key, modelData); chimes.hear(file) }
        }
      }
    }
  }

  Rectangle {
    width: parent.width; radius: 12; color: Look.fill; height: 112
    Label { x: 16; y: 11; width: parent.width - 90; text: chimes.t("on") }
    Pieces.Plain { x: 16; y: 32; width: parent.width - 90; text: chimes.t("on.note") }
    Pieces.Toggle { anchors.right: parent.right; anchors.rightMargin: 10; y: 16; on: Look.prefs.sounds === true; onClicked: { var now = !on; Look.choose("sounds", now); if (now) chimes.hear("notices/" + Look.prefs.soundTone) } }
    Rectangle { x: 16; y: 60; width: parent.width - 32; height: 1; color: Look.line }
    Label { x: 16; y: 61; height: 50; text: chimes.t("level") }
    Slide {
      id: loud
      x: parent.width * 0.4; y: 69; width: parent.width * 0.6 - 62; wheels: false; value: Look.prefs.soundLevel
      onMoved: function(to) { rest.to = Math.round(to * 50) / 50; rest.restart() }
    }
    Label { anchors.right: parent.right; anchors.rightMargin: 16; y: 61; height: 50; font.features: ({ tnum: 1 }); text: Math.round(loud.held * 100) + "%" }
    // Kept once the hand stops, and heard at the new level.
    Timer { id: rest; property real to: 0; interval: 260; onTriggered: { Look.choose("soundLevel", to); chimes.playing = ""; chimes.hear("notices/" + Look.prefs.soundTone) } }
  }
  Shelf { title: chimes.t("tone"); folder: "notices"; list: chimes.tones; key: "soundTone" }
  Shelf { title: chimes.t("ring"); folder: "rings"; list: chimes.rings; key: "soundRing" }

  Rectangle {
    width: parent.width; radius: 12; color: Look.fill; height: when.height + 12
    Column {
      id: when
      y: 6; width: parent.width
      Repeater {
        model: chimes.moments
        Item {
          id: row
          required property var modelData
          required property int index
          readonly property string what: modelData[0]
          property bool open: false
          width: when.width; height: 52 + drop.value; clip: true
          Rectangle { visible: row.index > 0; x: 16; width: parent.width - 32; height: 1; color: Look.line }
          Press {
            x: 6; y: 3; width: parent.width - 74; height: 46; radius: 9; hover: Look.fillHover
            onClicked: row.open = !row.open
            Label { id: word; x: 10; y: 6; height: 18; text: chimes.t("m." + row.what) }
            Glyph { x: word.x + word.implicitWidth + 5; y: 6; width: 14; height: 18; text: "󰅀"; font.pixelSize: 13; color: Look.dim; rotation: row.open ? 180 : 0; Behavior on rotation { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } } }
            Pieces.Plain { x: 10; y: 24; width: parent.width - 20; text: chimes.t("m." + row.what + ".note") }
          }
          Pieces.Toggle { anchors.right: parent.right; anchors.rightMargin: 10; y: 12; on: chimes.off.indexOf(row.what) < 0; onClicked: chimes.turn(row.what) }
          Flow {
            id: chips
            x: 16; y: 53; width: parent.width - 32; spacing: 8; visible: drop.value > 1; opacity: Math.min(1, drop.value / Math.max(1, height))
            Repeater {
              model: row.modelData[1]
              Press {
                id: chip
                required property string modelData
                readonly property bool live: chimes.playing === modelData
                width: said.implicitWidth + 38; height: 30; radius: 15; base: Look.fillHover; hover: Qt.lighter(Look.fillHover, 1.2)
                onClicked: chimes.hear(modelData)
                Glyph { x: 10; width: 14; height: parent.height; text: chip.live ? "󰏤" : "󰐊"; font.pixelSize: 12; color: chip.live ? Look.accent : Look.dim }
                Label { id: said; x: 27; height: parent.height; font.pixelSize: 12; text: chimes.t("e." + chip.modelData) }
              }
            }
          }
          Spring { id: drop; target: row.open ? chips.height + 14 : 0; frequency: 24; damping: 0.9; rest: 0.1 }
        }
      }
    }
  }
  Pieces.Plain { x: 4; width: parent.width - 8; topPadding: 4; wrapMode: Text.Wrap; maximumLineCount: 3; text: chimes.t("rules") }
}
