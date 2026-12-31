import QtQuick
import "."

// A thin track between two icons. On glass it is a tile of its own, with its name on top.
Item {
  id: slide
  property real value: 0
  property string icon: ""
  property string more: ""
  property string title: ""
  property bool live: true
  // Where it comes from the factory, from 0 to 1: a tick with its name under it, which takes it back there.
  property real mark: -1
  property string markName: ""
  property bool glassy: false
  // Laid out as a tile, on glass that is somebody else's.
  property bool plain: false
  readonly property bool dragging: area.pressed && !area.onIcon
  property real held: value
  readonly property real from: icon === "" ? 2 : glassy ? 42 : 34
  readonly property real to: width - (more !== "" ? 42 : glassy ? 18 : 4)
  readonly property real middle: glassy && title !== "" ? height - 22 : mark >= 0 ? 12 : height / 2
  signal moved(real to)
  signal iconClicked()
  implicitHeight: glassy ? title !== "" ? 64 : 44 : 34
  onValueChanged: if (!dragging) held = value

  Loader { anchors.fill: parent; active: slide.glassy && !slide.plain; sourceComponent: Glass { radius: Math.min(26, slide.height / 2); tint: Look.block; deep: true } }
  Label { visible: slide.title !== ""; x: 17; y: 10; width: parent.width - 34; text: slide.title; font.weight: Font.DemiBold; font.pixelSize: 13 }
  Glyph { x: slide.glassy ? 14 : 4; width: 20; height: 24; y: slide.middle - 12; text: slide.icon; color: slide.glassy ? Look.text : Look.dim; font.pixelSize: 16 }
  Glyph { visible: slide.more !== ""; x: slide.width - 34; width: 20; height: 24; y: slide.middle - 12; text: slide.more; font.pixelSize: 16 }
  Rectangle {
    id: track
    x: slide.from; y: slide.middle - height / 2; width: Math.max(1, slide.to - slide.from); height: 5; radius: 2.5
    color: Qt.alpha(Look.text, 0.2)
    Rectangle { height: parent.height; radius: 2.5; width: Math.max(0, Math.min(1, fill.value)) * parent.width; color: Look.pale ? Look.accent : "#f4f4f6" }
    Rectangle { visible: slide.mark >= 0; x: slide.mark * parent.width - 1; y: -4; width: 2; height: 13; radius: 1; color: Qt.alpha(Look.text, 0.5) }
    // The handle shows itself only when there is a pointer to use it.
    Rectangle {
      width: 24; height: 16; radius: 8; color: "#ffffff"
      x: Math.max(0, Math.min(parent.width - width, fill.value * parent.width - width / 2)); anchors.verticalCenter: parent.verticalCenter
      scale: grip.value; opacity: Math.min(1, grip.value * 1.4); visible: opacity > 0.01
      border.width: Look.pale ? 1 : 0; border.color: Qt.rgba(0, 0, 0, 0.12)
    }
  }
  Label {
    id: tag
    visible: slide.mark >= 0 && slide.markName !== ""
    x: Math.max(0, Math.min(slide.width - width, slide.from + slide.mark * track.width - width / 2)); y: slide.middle + 9
    text: slide.markName; font.pixelSize: 10; color: area.onMark ? Look.text : Look.dim
    Behavior on color { ColorAnimation { duration: 120 } }
  }
  Spring { id: grip; target: slide.dragging ? 1.12 : area.containsMouse ? 1 : 0; frequency: 26; damping: 0.72 }
  Spring { id: fill; target: Math.max(0, Math.min(1, slide.held)); frequency: 40; damping: 1 - 1e-6; rest: 0.0005 }
  MouseArea {
    id: area
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    property bool onIcon: false
    readonly property bool onMark: tag.visible && containsMouse && mouseY > tag.y - 1 && mouseX > tag.x - 6 && mouseX < tag.x + tag.width + 6
    function at(x) { var v = Math.max(0, Math.min(1, (x - slide.from) / track.width)); return slide.mark >= 0 && Math.abs(v - slide.mark) < 0.025 ? slide.mark : v }
    onPressed: function(mouse) { onIcon = slide.icon !== "" && mouse.x < slide.from - 4; if (!onIcon) { slide.held = onMark ? slide.mark : at(mouse.x); if (slide.live) slide.moved(slide.held) } }
    onPositionChanged: function(mouse) { if (!pressed || onIcon && mouse.x < slide.from) return; onIcon = false; if (!onMark || Math.abs(mouse.x - tag.x - tag.width / 2) > tag.width) slide.held = at(mouse.x); if (slide.live) slide.moved(slide.held) }
    onReleased: { if (onIcon) slide.iconClicked(); else slide.moved(slide.held); onIcon = false }
    onWheel: function(wheel) { slide.held = Math.max(0, Math.min(1, slide.held + (wheel.angleDelta.y > 0 ? 0.05 : -0.05))); slide.moved(slide.held) }
  }
}
