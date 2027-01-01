import QtQuick
import "."

// The sound in the panels of the bar: what it is heard through, how loud, and where it goes and comes in.
Item {
  id: card
  implicitHeight: 112 + devices.implicitHeight + profile.implicitHeight + 10
  Press {
    x: 5; y: 5; width: parent.width - 10; height: 66; radius: 14
    onClicked: Store.settings("sound")
    SoundFace { x: 8; anchors.verticalCenter: parent.verticalCenter; width: 54 }
    Shift { x: 74; y: 14; width: parent.width - 104; text: Store.sinkName || Store.t("sound.none"); font.weight: Font.DemiBold }
    Shift { x: 74; y: 33; width: parent.width - 104; font.pixelSize: 12; color: Store.listener ? Look.accent : Look.dim; text: Store.listener ? Store.t("g.sound.heard").replace("%1", Store.listener) : Store.t("g.sound.quiet") }
    Glyph { anchors.right: parent.right; anchors.rightMargin: 10; width: 14; height: parent.height; text: "󰅂"; font.pixelSize: 15; color: Look.faint }
  }
  Slide { x: 10; y: 72; width: parent.width - 66; icon: Store.volumeIcon; value: Store.muted ? 0 : Store.volume; onMoved: function(to) { Store.setVolume(to) } onIconClicked: Store.toggleMute() }
  Roll { anchors.right: parent.right; anchors.rightMargin: 16; y: 72 + (34 - height) / 2; text: Math.round(Store.volume * 100) + "%"; size: 12; weight: Font.Normal; color: Store.muted ? Look.dim : Look.text }
  Devices { id: devices; x: 10; y: 112; width: parent.width - 20 }
  SoundProfile { id: profile; x: 10; y: 112 + devices.implicitHeight; width: parent.width - 20; card: card.visible }
}
