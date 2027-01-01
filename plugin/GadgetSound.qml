import QtQuick
import "."

// What is being heard through, drawn as on the sound page, with its volume.
Item {
  id: gadget
  implicitHeight: 104
  property bool preview: false
  function pressed() { Store.settings("sound") }
  readonly property var offers: Store.sinks.filter(function(s) { return s.id !== Store.sinkId }).slice(0, 5).map(function(s) { return ["󰓃", s.name, function() { Store.useDevice(s.id) }] })
  SoundFace { x: 12; y: 12 }
  Shift { x: 104; y: 17; width: parent.width - 122; text: Store.sinkName; font.pixelSize: 13; font.weight: Font.DemiBold }
  Slide { x: 98; y: 37; width: parent.width - 152; height: 34; icon: Store.volumeIcon; value: Store.volume; onMoved: function(to) { Store.setVolume(to) } onIconClicked: if (Store.sink && Store.sink.audio) Store.sink.audio.muted = !Store.sink.audio.muted }
  Roll { anchors.right: parent.right; anchors.rightMargin: 18; y: 37 + (34 - height) / 2; text: Math.round(Store.volume * 100) + "%"; size: 12; weight: Font.Normal; color: Store.muted ? Look.dim : Look.text }
  Shift { x: 104; y: 72; width: parent.width - 122; font.pixelSize: 12; color: Store.listener ? Look.accent : Look.dim; text: Store.listener ? Store.t("g.sound.heard").replace("%1", Store.listener) : Store.t("g.sound.quiet") }
}
