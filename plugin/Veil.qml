import QtQuick
import Quickshell
import Quickshell.Wayland
import "."

// Changing wallpaper: the frame that was playing stays on top, still, while the next
// video starts underneath, and then dissolves over it. Both are moving pictures, so there
// is never a frozen moment nor a cut.
PanelWindow {
  id: veil
  property string screenName: ""
  readonly property string picture: Store.veil
  visible: picture !== "" || cover.opacity > 0
  color: "transparent"
  exclusionMode: ExclusionMode.Ignore
  anchors { top: true; bottom: true; left: true; right: true }
  mask: Region {}
  WlrLayershell.namespace: "skerry-veil"
  WlrLayershell.layer: WlrLayer.Background

  property string shown: ""
  onPictureChanged: if (picture !== "") { leave.stop(); shown = picture; cover.opacity = 1; drawn.seen = 0 }
  Connections { target: Store; function onUnveil() { if (cover.opacity > 0) leave.restart() } }
  Image {
    id: cover
    anchors.fill: parent; opacity: 0
    source: veil.shown; fillMode: Image.PreserveAspectCrop; asynchronous: true
  }
  // Two drawn frames are enough to know that it is really on the screen.
  FrameAnimation {
    id: drawn
    property int seen: 0
    running: veil.picture !== "" && seen < 3
    onTriggered: if (cover.status === Image.Ready && ++seen === 3) Store.veiled(veil.screenName)
  }
  NumberAnimation { id: leave; target: cover; property: "opacity"; to: 0; duration: 1100; easing.type: Easing.InOutSine; onFinished: { veil.shown = ""; Store.veil = "" } }
}
