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
  // Whether the wheel changes it. On a page that scrolls the wheel belongs to the page.
  property bool wheels: true
  // Where it comes from the factory, from 0 to 1: a tick with its name under it, which takes it back there.
  property real mark: -1
  property string markName: ""
  // What the number is called while it is being moved; without it nothing floats over the handle.
  property var say: null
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
  // One step of the wheel or of the keyboard. At the end it gives a little, so that one feels it is the end.
  function nudge(by) {
    var v = Math.max(0, Math.min(1, held + by))
    if (v === held) { if (by) { give.velocity = by > 0 ? 130 : -130; give.running = true; Knock.end() } return }
    held = v; moved(v); told.restart()
  }
  Timer { id: told; interval: 900 }
  // Resting the pointer on it says the number too.
  Timer { id: rested; property bool on: false; interval: 700; running: slide.say !== null && area.containsMouse && !area.pressed && !on; onTriggered: on = true }
  readonly property bool tells: dragging && area.moving || told.running || rested.on
  activeFocusOnTab: enabled
  Keys.onLeftPressed: nudge(-0.05)
  Keys.onRightPressed: nudge(0.05)
  Keys.onPressed: function(e) { if (e.key === Qt.Key_Home) nudge(-1); else if (e.key === Qt.Key_End) nudge(1); else if (e.key === Qt.Key_PageDown) nudge(-0.2); else if (e.key === Qt.Key_PageUp) nudge(0.2); else if (e.key === Qt.Key_Down) nudge(-0.05); else if (e.key === Qt.Key_Up) nudge(0.05); else return; e.accepted = true }

  Loader { anchors.fill: parent; active: slide.glassy && !slide.plain; sourceComponent: Glass { radius: Math.min(26, slide.height / 2); tint: Look.block; deep: true } }
  Label { visible: slide.title !== ""; x: 17; y: 10; width: parent.width - 34; text: slide.title; font.weight: Font.DemiBold; font.pixelSize: 13 }
  Pop { x: slide.glassy ? 14 : 4; width: 20; height: 24; y: slide.middle - 12; text: slide.icon; color: slide.glassy || area.overIcon ? Look.text : Look.dim; font.pixelSize: 16; pressed: area.pressed && area.onIcon }
  Glyph { visible: slide.more !== ""; x: slide.width - 34; width: 20; height: 24; y: slide.middle - 12; text: slide.more; font.pixelSize: 16 }
  Rectangle {
    id: track
    // Pulled past its end the whole rail stretches that way, and comes back.
    readonly property real past: give.value
    x: slide.from + Math.min(0, past); y: slide.middle - height / 2; width: Math.max(1, slide.to - slide.from) + Math.abs(past); height: 5 + 2 * thick.value - Math.min(1.5, Math.abs(past) * 0.12); radius: height / 2
    color: Qt.alpha(Look.text, 0.2)
    Rectangle { height: parent.height; radius: height / 2; width: Math.max(0, Math.min(1, fill.value)) * parent.width; color: Look.pale ? Look.accent : "#f4f4f6" }
    Rectangle { visible: slide.mark >= 0; x: slide.mark * parent.width - 1; anchors.verticalCenter: parent.verticalCenter; width: 2; height: 13; radius: 1; color: Qt.alpha(Look.text, 0.5) }
    Halo { on: slide.activeFocus; radius: 4; gap: 5 }
    // The handle shows itself only when there is a pointer to use it.
    Rectangle {
      id: knob
      width: 24; height: 16; radius: 8; color: "#ffffff"
      x: Math.max(0, Math.min(parent.width - width, fill.value * parent.width - width / 2)); anchors.verticalCenter: parent.verticalCenter
      scale: grip.value; opacity: Math.min(1, grip.value * 1.4); visible: opacity > 0.01
      border.width: Look.pale ? 1 : 0; border.color: Qt.rgba(0, 0, 0, 0.12)
    }
    Loader {
      active: slide.say !== null && (slide.tells || slide.dragging || cloud.value > 0.01)
      x: knob.x + knob.width / 2 - width / 2; y: -height - 9 + (1 - cloud.value) * 6
      opacity: Math.max(0, Math.min(1, cloud.value)); scale: 0.8 + 0.2 * cloud.value; transformOrigin: Item.Bottom
      sourceComponent: Rectangle {
        width: Math.max(40, said.implicitWidth + 16); height: 24; radius: 8; color: Qt.tint(Look.solid, Look.fillHover); border.width: 1; border.color: Look.line
        Label { id: said; anchors.centerIn: parent; text: slide.say(slide.held); font.pixelSize: 12; font.weight: Font.DemiBold; font.features: ({ tnum: 1 }) }
      }
    }
  }
  Label {
    id: tag
    visible: slide.mark >= 0 && slide.markName !== ""
    x: Math.max(0, Math.min(slide.width - width, slide.from + slide.mark * track.width - width / 2)); y: slide.middle + 9
    text: slide.markName; font.pixelSize: 10; color: area.onMark ? Look.text : Look.dim
    Behavior on color { ColorAnimation { duration: Pace.tint } }
  }
  Spring { id: grip; target: slide.dragging ? 1.16 : area.containsMouse || slide.activeFocus ? 1 : 0; kind: Pace.quick }
  Spring { id: thick; target: slide.dragging ? 1 : 0; kind: Pace.quick }
  Spring { id: cloud; target: slide.tells ? 1 : 0; kind: slide.tells ? Pace.quick : Pace.close }
  // Under the finger it goes where the finger is; sent from elsewhere it runs there.
  Spring { id: fill; target: Math.max(0, Math.min(1, slide.held)); frequency: area.moving ? 90 : 36; damping: 0.98; rest: 0.0005 }
  Spring { id: give; target: slide.dragging ? area.over : 0; kind: slide.dragging ? Pace.track : Pace.press; rest: 0.05 }
  MouseArea {
    id: area
    anchors.fill: parent
    hoverEnabled: true
    preventStealing: true
    cursorShape: Qt.PointingHandCursor
    property bool onIcon: false
    property bool moving: false
    property real start: 0
    // How far past an end the finger went, as the rail gives: less and less.
    property real over: 0
    property real turned: 0
    readonly property bool overIcon: containsMouse && slide.icon !== "" && mouseX < slide.from - 4
    readonly property bool onMark: tag.visible && containsMouse && mouseY > tag.y - 1 && mouseX > tag.x - 6 && mouseX < tag.x + tag.width + 6
    readonly property real rail: Math.max(1, slide.to - slide.from)
    function at(x) { var v = Math.max(0, Math.min(1, (x - slide.from) / rail)); return slide.mark >= 0 && Math.abs(v - slide.mark) < 0.025 ? slide.mark : v }
    function past(x) { var d = x - slide.from < 0 ? x - slide.from : x > slide.to ? x - slide.to : 0; return (d < 0 ? -1 : 1) * 14 * (1 - 1 / (Math.abs(d) * 0.55 / 60 + 1)) }
    onPressed: function(mouse) { start = mouse.x; over = 0; moving = false; onIcon = slide.icon !== "" && mouse.x < slide.from - 4; if (!onIcon) { slide.held = onMark ? slide.mark : at(mouse.x); if (slide.live) slide.moved(slide.held) } }
    onPositionChanged: function(mouse) {
      if (!pressed || onIcon && mouse.x < slide.from) return
      onIcon = false
      if (Math.abs(mouse.x - start) > 2) moving = true
      var was = slide.held
      if (!onMark || Math.abs(mouse.x - tag.x - tag.width / 2) > tag.width) slide.held = at(mouse.x)
      // Felt as it falls into the place it has from the factory.
      if (slide.mark >= 0 && slide.held === slide.mark && was !== slide.mark) Knock.play("snap")
      var gone = Math.abs(over) > 1.5; over = past(mouse.x)
      if (!gone && Math.abs(over) > 1.5) Knock.end()
      if (slide.live) slide.moved(slide.held)
    }
    onReleased: function(mouse) { if (!onIcon) slide.moved(slide.held); else if (contains(Qt.point(mouse.x, mouse.y))) slide.iconClicked(); onIcon = false; moving = false; over = 0 }
    onCanceled: { onIcon = false; moving = false; over = 0 }
    onContainsMouseChanged: if (!containsMouse) rested.on = false
    // A notch of a wheel is a step; the small change of a touchpad adds up to one.
    onWheel: function(wheel) { if (!slide.wheels) { wheel.accepted = false; return } var d = wheel.angleDelta.y; if (turned * d < 0) turned = 0; turned += d; var n = Math.trunc(turned / 60); if (!n) return; turned -= n * 60; slide.nudge(n * 0.025) }
  }
}
