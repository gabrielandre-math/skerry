import QtQuick
import QtMultimedia

// A video seen large, read by the processor (the launcher says so) and only while it is in front.
Item {
  id: cinema
  property string file: ""
  readonly property bool moving: player.position > 0
  MediaPlayer { id: player; source: cinema.file ? "file://" + cinema.file.split("/").map(encodeURIComponent).join("/") : ""; videoOutput: out; loops: MediaPlayer.Infinite; onSourceChanged: if (source != "") play() }
  VideoOutput { id: out; anchors.fill: parent; fillMode: VideoOutput.PreserveAspectFit; opacity: cinema.moving ? 1 : 0 }
}
