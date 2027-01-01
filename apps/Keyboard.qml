import QtQuick
import "Kit"
import "caps.js" as Caps

// A keyboard as it is on the table: the caps in the colours of the theme, and the light under them the one that is on.
Item {
  id: board
  // { at, x, y, w, h, code, knob }, in widths of a key. "more" is the other half of one that is not a rectangle, and "lean"
  // how much a part of the keyboard is turned, and around which point.
  property var keys: Caps.drawing(false)
  // How it is lit: which movement, its colour, and how much.
  property int shape: 1
  property int turn: 0
  property color one: Look.accent
  property color two: one
  property color three: one
  property bool rainbow: false
  property real strength: 1
  property real pace: 1
  // With no letters it is only a picture.
  property bool letters: true
  property bool picks: false
  property int chosen: -1
  property var name: function(k) { return "" }
  // What is printed above it, when a key has two.
  property var high: function(k) { return "" }
  // One that is being pointed at.
  property int marked: -1
  // What a key does when it is not what is written on it.
  property var other: function(k) { return "" }
  // The keys that are not as they came.
  property var changed: function(k) { return false }
  signal picked(int at)

  // From one corner to the other, the turned keys included.
  readonly property var ends: keys.reduce(function(m, k) {
    var boxes = [[k.x, k.y, k.w, k.h]].concat(k.more ? [[k.x + k.more[0], k.y + k.more[1], k.more[2], k.more[3]]] : [])
    boxes.forEach(function(b) { [[b[0], b[1]], [b[0] + b[2], b[1]], [b[0], b[1] + b[3]], [b[0] + b[2], b[1] + b[3]]].forEach(function(p) {
      if (k.lean) { var a = k.lean[0] * Math.PI / 180, x = p[0] - k.lean[1], y = p[1] - k.lean[2]; p = [k.lean[1] + x * Math.cos(a) - y * Math.sin(a), k.lean[2] + x * Math.sin(a) + y * Math.cos(a)] }
      m = [Math.min(m[0], p[0]), Math.min(m[1], p[1]), Math.max(m[2], p[0]), Math.max(m[3], p[1])]
    }) })
    return m
  }, [0, 0, 1, 1])
  readonly property real wide: ends[2] - ends[0]
  readonly property real tall: ends[3] - ends[1]
  readonly property real rim: letters ? 0.32 : 0.4
  // A small keyboard is a small one here too: its keys are not blown up to fill the page.
  property real widest: 15
  readonly property real unit: width / (Math.max(widest, wide) + rim * 2)
  readonly property real gap: Math.max(1.5, unit * 0.09)
  readonly property real across: (wide + rim * 2) * unit
  implicitHeight: (tall + rim * 2) * unit

  // It only moves where there is something moving.
  readonly property bool moves: visible && !Look.prefs.calm && shape > 1 && strength > 0
  property bool counted: false
  function count() { if (moves !== counted) { counted = moves; Pace.users += counted ? 1 : -1 } }
  onMovesChanged: count()
  Component.onCompleted: count()
  Component.onDestruction: if (counted) Pace.users--
  // Another clock, for who moves together with something else.
  property real clock: -1
  readonly property real now: Look.prefs.calm ? 0.7 : clock >= 0 ? clock : Pace.now
  readonly property alias bright: glow.value
  Spring { id: glow; target: board.strength; kind: Pace.fill; rest: 0.004 }
  Behavior on one { ColorAnimation { duration: Pace.turn } }

  component Lamp: ShaderEffect {
    property var words: written
    property real time: board.now * board.pace
    property real power: board.bright
    property real shape: board.shape
    property size size: Qt.size(width, height)
    property real unit: board.unit
    property real turn: board.turn
    property color one: board.one
    property color two: board.two
    property color three: board.three
    property color ink: "transparent"
    property real rainbow: board.rainbow ? 1 : 0
    property real corner: 0
    property real px: 1 / (Screen.devicePixelRatio || 1)
    property real lit: 0
    blending: true
    fragmentShader: Qt.resolvedUrl("lights.frag.qsb")
  }

  Item {
  id: table
  anchors.horizontalCenter: parent.horizontalCenter; width: board.across; height: board.height
  Rectangle {
    id: body
    anchors.fill: parent; radius: board.unit * 0.42
    color: Look.pale ? Qt.tint(Look.solid, Qt.alpha(Look.text, 0.1)) : Qt.tint(Look.solid, Qt.rgba(0, 0, 0, 0.42))
    border.width: 1; border.color: Look.line
  }
  Lamp { x: plate.x - board.gap; y: plate.y - board.gap; width: plate.width + board.gap * 2; height: plate.height + board.gap * 2; words: under; lit: -1; power: board.bright * (Look.pale ? 0.9 : 0.8) }
  Item {
    id: under
    visible: false; x: plate.x - board.gap; y: plate.y - board.gap; width: plate.width + board.gap * 2; height: plate.height + board.gap * 2; layer.enabled: true
    Repeater {
      model: board.keys.length
      Place {
        id: pool
        required property int index
        key: board.keys[index] || ({ at: -1, x: 0, y: 0, w: 1, h: 1 })
        // A little more than the key, so that neighbours become one.
        Rectangle { x: -board.gap * 0.5; y: x; width: parent.width + board.gap * 3; height: parent.height + board.gap * 3; radius: board.unit * 0.24; color: "#ffffff" }
        Rectangle { readonly property var m: pool.key.more || [0, 0, 1, 1]; x: m[0] * board.unit - board.gap * 0.5; y: m[1] * board.unit - board.gap * 0.5; width: m[2] * board.unit + board.gap * 2; height: m[3] * board.unit + board.gap * 2; radius: board.unit * 0.24; color: "#ffffff" }
      }
    }
  }

  Item {
    id: plate
    x: board.rim * board.unit; y: x; width: board.wide * board.unit; height: board.tall * board.unit
    component Place: Item {
      property var key: ({ at: -1, x: 0, y: 0, w: 1, h: 1 })
      x: (key.x - board.ends[0]) * board.unit + board.gap / 2; y: (key.y - board.ends[1]) * board.unit + board.gap / 2
      width: key.w * board.unit - board.gap; height: key.h * board.unit - board.gap
      transform: Rotation { angle: key.lean ? key.lean[0] : 0; origin.x: key.lean ? (key.lean[1] - key.x) * board.unit - board.gap / 2 : 0; origin.y: key.lean ? (key.lean[2] - key.y) * board.unit - board.gap / 2 : 0 }
    }
    Repeater {
      model: board.keys.length
      Place {
        id: cap
        required property int index
        key: board.keys[index] || ({ at: -1, x: 0, y: 0, w: 1, h: 1 })
        readonly property bool on: board.chosen === key.at && board.picks
        readonly property bool aim: board.marked === index
        readonly property color edge: on ? Look.text : aim || board.letters && board.changed(key) ? Look.accent : Look.pale ? Qt.rgba(0, 0, 0, 0.08) : Qt.rgba(1, 1, 1, 0.06)
        readonly property color skin: { var c = Look.pale ? "#ffffff" : Qt.tint(Look.solid, Qt.rgba(1, 1, 1, 0.045)); return aim ? Qt.tint(c, Qt.alpha(Look.accent, 0.35)) : touch.containsMouse && board.picks ? Qt.tint(c, Look.fillHover) : c }
        readonly property real round: key.knob ? width / 2 : Math.min(board.unit * 0.17, height / 2)
        scale: touch.pressed ? 0.94 : 1
        Behavior on scale { NumberAnimation { duration: Pace.still(90) } }
        // A little of the light comes through the cap too, unless it is made of two boxes, where the two would show.
        Rectangle { anchors.fill: parent; radius: cap.round; color: cap.key.more ? cap.skin : Qt.alpha(cap.skin, Look.pale ? 0.9 : 0.88); border.width: cap.on || cap.aim ? 2 : 1; border.color: cap.edge }
        Loader {
          active: !!cap.key.more; anchors.fill: parent
          sourceComponent: Item {
            id: other
            readonly property var m: cap.key.more
            readonly property real line: cap.on || cap.aim ? 2 : 1
            Rectangle { id: half; x: other.m[0] * board.unit; y: other.m[1] * board.unit; width: other.m[2] * board.unit - board.gap; height: other.m[3] * board.unit - board.gap; radius: cap.round; color: cap.skin; border.width: other.line; border.color: cap.edge }
            // Without the line between the two.
            Rectangle { anchors.fill: parent; anchors.margins: other.line; radius: cap.round - other.line; color: cap.skin }
            Rectangle { anchors.fill: half; anchors.margins: other.line; radius: cap.round - other.line; color: cap.skin }
          }
        }
        Rectangle { visible: !!cap.key.knob; anchors.centerIn: parent; width: parent.width * 0.62; height: width; radius: width / 2; color: "transparent"; border.width: 1; border.color: Look.line }
        MouseArea { id: touch; anchors.fill: parent; enabled: board.picks; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: board.picked(cap.key.at) }
      }
    }
    // The letters are drawn once, and the light is what gives them colour.
    Item {
      id: written
      visible: false; anchors.fill: parent; layer.enabled: true
      Repeater {
        model: board.letters ? board.keys.length : 0
        Place {
          id: says
          required property int index
          key: board.keys[index] || ({ at: -1, x: 0, y: 0, w: 1, h: 1 })
          readonly property string own: board.name(key)
          readonly property string does: board.other(key)
          readonly property string up: does || !own ? "" : board.high(key)
          Label {
            anchors.fill: parent; anchors.leftMargin: 2; anchors.rightMargin: 2; anchors.bottomMargin: says.does ? parent.height * 0.36 : 0
            horizontalAlignment: Text.AlignHCenter; color: "#ffffff"; text: says.up ? says.up + "\n" + says.own : says.own; elide: Text.ElideNone; font.weight: Font.Medium; lineHeight: 0.92
            font.pixelSize: Math.max(6, Math.round(board.unit * (says.up || says.key.h < 0.6 ? 0.24 : says.own.length < 2 ? 0.31 : says.own.length < 4 ? 0.25 : 0.225)))
          }
          Label {
            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 2; height: parent.height * 0.4
            horizontalAlignment: Text.AlignHCenter; color: "#ffffff"; opacity: 0.8; text: says.does; font.pixelSize: Math.max(6, Math.round(board.unit * 0.195))
          }
        }
      }
    }
    Lamp { visible: board.letters; anchors.fill: parent; ink: Qt.alpha(Look.text, board.picks ? 0.88 : Look.pale || board.strength === 0 ? 0.74 : 0.6); lit: board.picks ? 0.5 : Look.pale ? 0.62 : 0.76 }
  }
  }
}
