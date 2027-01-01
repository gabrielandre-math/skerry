import QtQuick
import "Kit"

// A colour for lamps: a few at hand, the one of the theme, and every other along the rainbow.
Row {
  id: hues
  property color value: Look.accent
  property bool all: false
  property bool rainbow: false
  // How much there is to fill: the strip is what gives way.
  property real room: 480
  // "" is the colour of the theme.
  signal chosen(color to)
  signal wantsAll()
  spacing: 9
  Press {
    visible: hues.all; width: 26; height: 26; radius: 13; hover: "transparent"; onClicked: hues.wantsAll()
    Rectangle { anchors.fill: parent; radius: 13; rotation: 45; gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: "#ff5a6a" } GradientStop { position: 0.3; color: "#ffc53a" } GradientStop { position: 0.55; color: "#4fd27d" } GradientStop { position: 0.78; color: "#4aa3ff" } GradientStop { position: 1; color: "#b06aff" } } }
    Hoop { on: hues.rainbow }
  }
  Repeater {
    model: [Look.accent, "#ffffff", "#ff2f3f", "#ff8a1a", "#ffd21a", "#2fe06a", "#1ad6d6", "#2f7bff", "#a13cff"]
    Press {
      id: dot
      required property var modelData
      required property int index
      readonly property color tone: modelData
      width: 26; height: 26; radius: 13; base: tone; hover: Qt.lighter(tone, 1.12); onClicked: hues.chosen(tone)
      Rectangle { anchors.fill: parent; radius: 13; color: "transparent"; border.width: 1; border.color: Look.line }
      Hoop { on: !hues.rainbow && Qt.colorEqual(hues.value, dot.tone) }
    }
  }
  Item {
    id: strip
    width: Math.max(48, Math.min(128, hues.room - (hues.all ? 350 : 315))); height: 26
    readonly property real at: Math.max(0, hues.value.hsvHue)
    Rectangle {
      id: band
      anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 8; radius: 4
      gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: "#ff0000" } GradientStop { position: 0.167; color: "#ffff00" } GradientStop { position: 0.333; color: "#00ff00" } GradientStop { position: 0.5; color: "#00ffff" } GradientStop { position: 0.667; color: "#0000ff" } GradientStop { position: 0.833; color: "#ff00ff" } GradientStop { position: 1; color: "#ff0000" } }
    }
    Rectangle { opacity: hues.rainbow ? 0 : 1; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Pace.fade } } x: along.value * (strip.width - width); anchors.verticalCenter: parent.verticalCenter; width: 18; height: 18; radius: 9; color: hues.value; border.width: 2; border.color: "#ffffff"; scale: held.value
      // On the finger while it is held, gliding when a colour at hand is taken.
      Spring { id: along; target: strip.at; kind: pull.pressed ? Pace.track : Pace.move }
      Spring { id: held; target: pull.pressed ? 1.25 : pull.containsMouse ? 1.1 : 1; kind: Pace.quick } }
    MouseArea { id: pull; anchors.fill: parent; hoverEnabled: true; preventStealing: true; cursorShape: Qt.PointingHandCursor; function go(x) { hues.chosen(Qt.hsva(Math.max(0, Math.min(0.999, x / width)), 1, 1, 1)) } onPressed: function(m) { go(m.x) } onPositionChanged: function(m) { if (pressed) go(m.x) } }
  }
}
