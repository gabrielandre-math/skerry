import QtQuick
import "."

Item {
  id: gadget
  implicitHeight: 86
  // On the desktop it is there only while something plays or is paused.
  property bool preview: false
  readonly property string panel: "music"
  readonly property bool shown: !!Store.player
  Rectangle { x: 14; y: 14; width: 58; height: 58; radius: 14; color: Look.fillHover; Glyph { anchors.fill: parent; text: "󰝚"; font.pixelSize: 24; color: Look.dim } RoundImage { anchors.fill: parent; radius: 14; melts: true; source: Store.player ? Store.player.trackArtUrl || "" : "" } }
  Marquee { x: 86; y: 21; width: parent.width - 86 - 128; text: Store.player ? Store.player.trackTitle || "" : ""; size: 13; weight: Font.DemiBold; walking: false }
  Shift { x: 86; y: 43; width: parent.width - 86 - 128; text: Store.player ? Store.player.trackArtist || Store.player.identity : ""; font.pixelSize: 12; color: Look.dim }
  Row {
    anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter
    Repeater { model: [["󰒮", "previous"], ["", "togglePlaying"], ["󰒭", "next"]]; Press { tip: act.modelData[1] === "togglePlaying" ? Store.playing ? "pause" : "play" : act.modelData[1]; id: act; required property var modelData; width: 36; height: 36; radius: 18; activeFocusOnTab: !gadget.preview; onClicked: if (Store.player) Store.player[modelData[1]](); Pop { anchors.fill: parent; text: act.modelData[0] || (Store.playing ? "󰏤" : "󰐊"); font.pixelSize: act.modelData[1] === "togglePlaying" ? 24 : 19 } } }
  }
  Label { visible: !Store.player; x: 86; height: parent.height; width: parent.width - 100; text: Store.t("g.music.none"); color: Look.dim }
}
