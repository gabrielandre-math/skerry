import QtQuick
import QtMultimedia
import "Kit"

// The player of the preview: a film with its controls over it, or a song with the controls alone.
Item {
  id: film
  property bool film: true
  property url source
  // The length told by the file, until the player knows it.
  property real long: 0
  readonly property bool playing: player.playbackState === MediaPlayer.PlayingState
  readonly property real span: player.duration > 0 ? player.duration : long * 1000
  onSourceChanged: player.stop()
  function play() { if (player.source !== source) player.source = source; player.play() }
  function clock(ms) { var s = Math.floor(ms / 1000), m = Math.floor(s / 60); s %= 60; return m + ":" + (s < 10 ? "0" : "") + s }

  MediaPlayer { id: player; videoOutput: film.film ? view : null; audioOutput: AudioOutput { id: sound } }
  VideoOutput { id: view; anchors.fill: parent; visible: film.film; fillMode: VideoOutput.PreserveAspectFit; endOfStreamPolicy: VideoOutput.KeepLastFrame }
  MouseArea { anchors.fill: parent; enabled: film.film; hoverEnabled: true; onClicked: film.playing ? player.pause() : film.play(); onPositionChanged: rest.restart() }
  Timer { id: rest; interval: 1800 }

  Rectangle {
    id: bar
    x: film.film ? 14 : 0; y: film.film ? parent.height - 52 : 0; width: parent.width - 2 * x; height: 40; radius: 20
    color: film.film ? Qt.rgba(0.08, 0.08, 0.09, 0.72) : Look.fill
    readonly property color ink: film.film ? "#ffffff" : Look.text
    opacity: !film.film || !film.playing || rest.running || over.hovered || seek.dragging || seek.activeFocus || play.activeFocus || mute.activeFocus ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Pace.fade } }
    HoverHandler { id: over }
    Press { tip: film.playing ? "pause" : "play"; id: play; x: 4; y: 4; width: 32; height: 32; radius: 16; onClicked: film.playing ? player.pause() : film.play(); Pop { anchors.fill: parent; text: film.playing ? "󰏤" : "󰐊"; font.pixelSize: 18; color: bar.ink } }
    Label { id: now; x: 44; height: parent.height; width: 44; text: film.clock(player.position); font.pixelSize: 12; color: bar.ink; font.features: ({ tnum: 1 }) }
    Slide { id: seek; x: 90; y: 3; width: parent.width - 186; live: false; value: film.span > 0 ? player.position / film.span : 0; onMoved: function(to) { if (player.source !== film.source) player.source = film.source; player.position = to * film.span } }
    Label { x: parent.width - 88; height: parent.height; width: 46; text: film.clock(film.span); font.pixelSize: 12; color: bar.ink; opacity: 0.75; horizontalAlignment: Text.AlignRight; font.features: ({ tnum: 1 }) }
    Press { tip: sound.muted ? "unmute" : "mute"; id: mute; x: parent.width - 36; y: 4; width: 32; height: 32; radius: 16; onClicked: sound.muted = !sound.muted; Pop { anchors.fill: parent; text: sound.muted ? "󰝟" : "󰕾"; font.pixelSize: 16; color: bar.ink } }
  }
}
