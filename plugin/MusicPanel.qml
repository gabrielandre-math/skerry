import QtQuick
import Quickshell.Services.Mpris
import Quickshell.Widgets
import qs.Commons as Commons
import "."
import "Parse.js" as Parse

// What is playing, and only that: the cover, where it is, the controls, and what else is open to be played.
Sheet {
  id: root
  panelWidth: 340
  panelHeight: all.height + 34
  focusItem: keys
  readonly property var player: Store.player
  readonly property real length: player && player.lengthSupported ? Math.max(0, player.length) : 0
  property real at: 0
  function read() { if (!seek.pressed) at = player && player.positionSupported ? player.position : 0 }
  onPlayerChanged: read()
  readonly property var others: (Mpris.players ? Mpris.players.values : []).filter(function(p) { return p && p !== root.player && p.trackTitle && !/playerctld/i.test(p.dbusName || "") }).slice(0, 3)

  Item { id: keys; focus: true; Keys.onEscapePressed: root.dismissed(); Keys.onSpacePressed: if (root.player) root.player.togglePlaying(); Keys.onLeftPressed: if (root.player) root.player.previous(); Keys.onRightPressed: if (root.player) root.player.next() }
  Timer { interval: 500; repeat: true; triggeredOnStart: true; running: root.open; onTriggered: root.read() }

  component Knob: Press {
    property string glyph: ""
    property int size: 22
    property color tone: Look.text
    give: 4
    width: 44; height: 44; radius: 22
    Pop { anchors.fill: parent; text: parent.parent.glyph; font.pixelSize: parent.parent.size; color: parent.parent.tone }
  }

  Column {
    id: all
    x: 16; y: 16; width: parent.width - 32; spacing: 12

    // The cover keeps the shape it has: a square for a record, wide for a video.
    ClippingRectangle {
      readonly property real shape: art.status === Image.Ready && art.implicitHeight > 0 ? Math.max(1, Math.min(1.78, art.implicitWidth / art.implicitHeight)) : 1.78
      width: parent.width; height: Math.round(width / shape); radius: 18; color: Look.fill
      Glyph { visible: art.status !== Image.Ready; anchors.fill: parent; text: "󰝚"; font.pixelSize: 44; color: Look.faint }
      Behavior on height { enabled: root.open; NumberAnimation { duration: Pace.turn; easing.type: Easing.OutCubic } }
      // The cover that was there stays until the next one is ready, and melts into it.
      Image { id: gone; anchors.fill: parent; visible: source != "" && melt.running; sourceSize.width: 640; fillMode: Image.PreserveAspectCrop; smooth: true; mipmap: true }
      Image { id: art; anchors.fill: parent; source: root.player ? root.player.trackArtUrl || "" : ""; sourceSize.width: 640; fillMode: Image.PreserveAspectCrop; asynchronous: true; smooth: true; mipmap: true; retainWhileLoading: true
        property string had: ""
        opacity: melt.value
        onStatusChanged: if (status === Image.Ready) { if (had !== "" && had !== String(source) && !Commons.Style.reduceMotion) { gone.source = had; melt.jump(0); melt.running = true } had = String(source) }
        Spring { id: melt; value: 1; target: 1; kind: Pace.unfold; onRunningChanged: if (!running) gone.source = "" }
      }
    }

    Item {
      width: parent.width; height: 44
      Marquee { width: parent.width; height: 22; text: root.player ? root.player.trackTitle || "" : Store.t("g.music.none"); size: 16; weight: Font.DemiBold; walking: root.open }
      Shift { y: 24; width: parent.width; height: 18; text: root.player ? [root.player.trackArtist, root.player.identity].filter(Boolean).join(", ") : ""; color: Look.dim }
    }

    Item {
      visible: root.length > 0
      width: parent.width; height: 34
      Rectangle { y: 7; width: parent.width; height: 5; radius: 2.5; color: Look.line }
      Rectangle { y: 7; width: parent.width * Math.min(1, root.at / Math.max(1, root.length)); height: 5; radius: 2.5; color: Look.accent }
      Rectangle { visible: hold.value > 0.02; x: parent.width * Math.min(1, root.at / Math.max(1, root.length)) - 7; y: 2.5; width: 14; height: 14; radius: 7; color: "white"; scale: hold.value; Spring { id: hold; target: seek.pressed ? 1.2 : seek.containsMouse ? 1 : 0; kind: Pace.quick } }
      Label { y: 18; height: 16; text: Parse.clock(root.at); font.pixelSize: 12; color: Look.dim; font.features: ({ tnum: 1 }) }
      Label { y: 18; height: 16; anchors.right: parent.right; text: Parse.clock(root.length); font.pixelSize: 12; color: Look.dim; font.features: ({ tnum: 1 }) }
      MouseArea {
        id: seek
        width: parent.width; height: 20; hoverEnabled: true; enabled: !!root.player && root.player.canSeek; cursorShape: Qt.PointingHandCursor
        function to(x) { root.at = root.length * Math.max(0, Math.min(1, x / width)) }
        onPressed: function(m) { to(m.x) }
        onPositionChanged: function(m) { if (pressed) to(m.x) }
        onReleased: if (root.player) root.player.position = root.at
      }
    }

    Row {
      anchors.horizontalCenter: parent.horizontalCenter; spacing: 14
      Knob { tip: "previous"; anchors.verticalCenter: parent.verticalCenter; glyph: "󰒮"; onClicked: if (root.player) root.player.previous() }
      Knob { tip: Store.playing ? "pause" : "play"; width: 54; height: 54; radius: 27; base: Look.text; hover: Look.text; glyph: Store.playing ? "󰏤" : "󰐊"; size: 28; tone: Commons.Color.background; onClicked: if (root.player) root.player.togglePlaying() }
      Knob { tip: "next"; anchors.verticalCenter: parent.verticalCenter; glyph: "󰒭"; onClicked: if (root.player) root.player.next() }
    }

    Rectangle {
      width: parent.width; height: 46; radius: 18; color: Look.fill
      Slide { x: 10; y: 6; width: parent.width - 62; icon: Store.volumeIcon; value: Store.muted ? 0 : Store.volume; onMoved: function(to) { Store.setVolume(to) } onIconClicked: Store.toggleMute() }
      Roll { anchors.right: parent.right; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter; text: Math.round(Store.volume * 100) + "%"; size: 12; weight: Font.Normal; color: Store.muted ? Look.dim : Look.text }
    }
    Column {
      visible: root.others.length > 0
      width: parent.width; spacing: 4
      Label { height: 20; text: Store.t("music.others"); font.pixelSize: 12; font.weight: Font.Medium; color: Look.dim }
      Repeater {
        model: root.others
        Press {
          id: other
          required property var modelData
          width: parent.width; height: 48; radius: 14; base: Look.fill
          // One at a time: what was playing stops for this one.
          onClicked: { if (root.player && root.player.isPlaying && !modelData.isPlaying) root.player.pause(); modelData.togglePlaying() }
          Label { x: 14; y: 6; width: parent.width - 60; height: 18; text: other.modelData.trackTitle; font.pixelSize: 13; font.weight: Font.Medium }
          Label { x: 14; y: 24; width: parent.width - 60; height: 16; text: [other.modelData.trackArtist, other.modelData.identity].filter(Boolean).join(", "); font.pixelSize: 11; color: Look.dim }
          Pop { anchors.right: parent.right; anchors.rightMargin: 14; width: 20; height: parent.height; text: other.modelData.isPlaying ? "󰏤" : "󰐊"; font.pixelSize: 18; color: Look.dim }
        }
      }
    }
  }
}
