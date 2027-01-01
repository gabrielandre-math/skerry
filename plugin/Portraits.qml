import QtQuick
import QtQuick.Shapes
import "."

// The devices, seen from the front and made of what everything else here is made of: clear glass with a thin rim, and the
// ink of the text. The accent is only ever the sound itself.
// Each one lives in a square of 240 units, and `level` (0 to 1) is the sound that goes through it now.
QtObject {
  component Model: Item {
    id: model
    property real level: 0
    // The side the sound enters by is what lights up on a device that both hears and speaks.
    property bool hears: false
    // Small in a list, where a thin line would be lost.
    property bool small: false
    // What it says on its display, where it has one.
    property string says: ""
    property real turn: 0.6
    // How far it goes to each side of its middle: the string of the sound stops there.
    property real reach: 76
    width: 240; height: 240
    // Solid, because one piece lies over another.
    readonly property color ink: Qt.tint(Look.solid, Qt.alpha(Look.text, Look.pale ? 0.84 : 0.9))
    readonly property color rest: Qt.alpha(Look.text, Look.pale ? 0.2 : 0.26)
    readonly property real thin: small ? 4 : 1.8
  }
  // A body of glass: lighter above, where the light comes from.
  component Pane: Rectangle {
    property real thin: 1.8
    antialiasing: true
    border.width: thin; border.color: Qt.alpha(Look.text, Look.pale ? 0.26 : 0.36)
    gradient: Gradient {
      GradientStop { position: 0; color: Look.pale ? Qt.rgba(1, 1, 1, 0.9) : Qt.alpha(Look.text, 0.17) }
      GradientStop { position: 1; color: Look.pale ? Qt.rgba(1, 1, 1, 0.42) : Qt.alpha(Look.text, 0.05) }
    }
  }
  component Solid: Rectangle { radius: Math.min(width, height) / 2; antialiasing: true }
  component Ringlet: Rectangle { property real r: 20; property real cx: 0; property real cy: 0; x: cx - r; y: cy - r; width: 2 * r; height: 2 * r; radius: r; color: "transparent"; antialiasing: true }
  component Wire: Shape {
    id: wire
    property string d: ""
    property color ink: "white"
    property real thick: 9
    width: 240; height: 240; preferredRendererType: Shape.CurveRenderer
    ShapePath { strokeColor: wire.ink; strokeWidth: wire.thick; fillColor: "transparent"; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; PathSvg { path: wire.d } }
  }
  // What sounds, on whatever has a face: dots in silence, and bars that stand up with the level.
  component Voice: Row {
    id: voice
    property real level: 0
    property real tall: 54
    property real thick: 9
    property color rest: "gray"
    spacing: thick * 0.9
    height: tall
    Repeater {
      model: [0.42, 0.78, 1, 0.66, 0.36]
      Item {
        required property real modelData
        width: voice.thick; height: voice.tall
        Solid { anchors.centerIn: parent; width: parent.width; height: width + (voice.tall - width) * Math.min(1, voice.level * 1.25) * parent.modelData; color: voice.level > 0.01 ? Look.accent : voice.rest; Behavior on color { ColorAnimation { duration: Pace.fade } } }
      }
    }
  }

  // The grille is the meter: it fills from below.
  component Mic: Model {
    id: mic
    reach: 62
    Wire { d: "M66 98v16a54 54 0 0 0 108 0v-16"; ink: mic.ink; thick: 8 }
    Rectangle { x: 116; y: 167; width: 8; height: 40; color: mic.ink }
    Solid { x: 78; y: 203; width: 84; height: 9; color: mic.ink }
    Pane { x: 83; y: 22; width: 74; height: 130; radius: 37; thin: mic.thin }
    Repeater {
      model: mic.small ? 5 : 8
      Solid {
        id: slat
        required property int index
        readonly property int n: mic.small ? 5 : 8
        readonly property real at: 136 - index * (mic.small ? 24.5 : 14)
        // Shorter where the glass is round.
        readonly property real off: at > 115 ? at - 115 : at < 59 ? 59 - at : 0
        width: 2 * Math.sqrt(Math.max(0, 37 * 37 - off * off)) - 26; height: mic.small ? 9 : 5; x: 120 - width / 2; y: at - height / 2
        color: mic.rest
        Solid { anchors.fill: parent; color: Look.accent; opacity: Math.max(0, Math.min(1, mic.level * 1.15 * slat.n - slat.index)) }
      }
    }
  }

  component Phones: Model {
    id: phones
    property bool boom: false
    reach: 92
    Wire { d: "M52 140v-18a68 68 0 0 1 136 0v18"; ink: phones.ink; thick: 10 }
    Wire { visible: phones.boom; d: "M52 200c0 17 11 23 27 23h12"; ink: phones.ink; thick: 6 }
    Solid { visible: phones.boom; x: 88; y: 215; width: 32; height: 16; color: phones.hears && phones.level > 0.01 ? Look.accent : phones.ink; Behavior on color { ColorAnimation { duration: Pace.fade } } }
    Repeater {
      model: 2
      Item {
        id: side
        required property int index
        width: 240; height: 240
        transform: Scale { origin.x: 120; xScale: side.index ? -1 : 1 }
        // Between the band and the glass, so that the band does not show through it.
        Rectangle { x: 32; y: 124; width: 40; height: 82; radius: 20; color: Look.pale ? "#ffffff" : Look.solid }
        Pane { x: 32; y: 124; width: 40; height: 82; radius: 20; thin: phones.thin }
        Solid { x: 76; y: 136; width: 11; height: 58; color: phones.rest }
        Solid { readonly property real v: phones.hears ? 0 : phones.level; x: 48; width: 8; height: 8 + 42 * v; y: 165 - height / 2; color: v > 0.01 ? Look.accent : phones.rest; Behavior on color { ColorAnimation { duration: Pace.fade } } }
        Wire { visible: !phones.small; d: "M98 149q7 16 0 32"; ink: Look.accent; thick: 4; opacity: phones.hears ? 0 : Math.min(1, phones.level * 2.2) }
        Wire { visible: !phones.small; d: "M109 142q11 23 0 46"; ink: Look.accent; thick: 4; opacity: phones.hears ? 0 : Math.max(0, Math.min(0.6, phones.level * 2 - 0.7)) }
      }
    }
  }
  component Headset: Phones { boom: true }

  component Speaker: Model {
    id: speaker
    reach: 100
    Repeater {
      model: 2
      Item {
        required property int index
        x: index * 102
        Pane { x: 25; y: 48; width: 88; height: 158; radius: 22; thin: speaker.thin }
        Ringlet { cx: 69; cy: 84; r: 12; border.width: speaker.small ? 6 : 3.5; border.color: speaker.rest }
        Ringlet { cx: 69; cy: 152; r: 31; border.width: 0; color: Qt.alpha(Look.accent, 0.3 * speaker.level) }
        Ringlet { cx: 69; cy: 152; r: 31; border.width: speaker.small ? 7 : 5; border.color: speaker.ink }
        Ringlet { cx: 69; cy: 152; r: 8 + 12 * Math.min(1, speaker.level * 1.2); color: speaker.level > 0.01 ? Look.accent : speaker.rest; Behavior on color { ColorAnimation { duration: Pace.fade } } }
      }
    }
  }

  component Laptop: Model {
    id: laptop
    reach: 102
    Pane { x: 44; y: 76; width: 152; height: 104; radius: 14; thin: laptop.thin }
    Voice { anchors.horizontalCenter: parent.horizontalCenter; y: 101; level: laptop.level; rest: laptop.rest; thick: laptop.small ? 12 : 9 }
    Solid { x: 20; y: 189; width: 200; height: 11; color: laptop.ink }
  }

  component Screen: Model {
    id: screen
    reach: 104
    Pane { x: 22; y: 50; width: 196; height: 120; radius: 16; thin: screen.thin }
    Voice { anchors.horizontalCenter: parent.horizontalCenter; y: 80; tall: 60; level: screen.level; rest: screen.rest; thick: screen.small ? 13 : 10 }
    Rectangle { x: 115; y: 171; width: 10; height: 28; color: screen.ink }
    Solid { x: 78; y: 195; width: 84; height: 9; color: screen.ink }
  }

  component Receiver: Model {
    id: receiver
    reach: 106
    Pane { x: 18; y: 92; width: 204; height: 96; radius: 24; thin: receiver.thin }
    Label { x: 38; y: 92; height: 96; text: receiver.says; font.family: Look.display; font.pixelSize: receiver.small ? 50 : 36; font.weight: receiver.small ? Font.Medium : Font.Light; font.features: ({ tnum: 1 }); elide: Text.ElideNone }
    Voice { visible: !receiver.small; x: 109; y: 123; tall: 34; thick: 5; level: receiver.level; rest: receiver.rest }
    Ringlet { id: knob; cx: 190; cy: 140; r: 19; border.width: receiver.small ? 7 : 4.5; border.color: receiver.ink
      Solid { x: 17; y: 7; width: 4; height: 8; color: receiver.level > 0.01 ? Look.accent : receiver.ink; transform: Rotation { origin.x: 2; origin.y: 12; angle: -135 + 270 * Math.max(0, Math.min(1, receiver.turn)) } } }
    Solid { x: 44; y: 192; width: 26; height: 6; color: receiver.rest }
    Solid { x: 170; y: 192; width: 26; height: 6; color: receiver.rest }
  }

  component Camera: Model {
    id: camera
    reach: 78
    Rectangle { x: 116; y: 150; width: 8; height: 48; color: camera.ink }
    Solid { x: 80; y: 196; width: 80; height: 9; color: camera.ink }
    Pane { x: 48; y: 60; width: 144; height: 92; radius: 46; thin: camera.thin }
    Ringlet { cx: 120; cy: 106; r: 29; border.width: camera.small ? 7 : 5; border.color: camera.ink }
    Ringlet { cx: 120; cy: 106; r: 9 + 9 * camera.level; color: camera.level > 0.01 ? Look.accent : camera.rest; Behavior on color { ColorAnimation { duration: Pace.fade } } }
  }

  // Something that sounds, and nobody knows what it looks like.
  component Other: Model {
    id: other
    reach: 80
    Pane { x: 46; y: 54; width: 148; height: 148; radius: 42; thin: other.thin }
    Voice { anchors.horizontalCenter: parent.horizontalCenter; y: 96; tall: 64; level: other.level; rest: other.rest; thick: other.small ? 13 : 10 }
  }
}
