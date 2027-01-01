import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import qs.Commons as Commons
import "."

// Omarchy's maze mark as three strokes, so it can draw itself and let a light
// run through its corridors. Units are the mark's own: 54 by 52.
Item {
  id: mark
  property bool hot: false
  property bool lively: Look.prefs.light && Look.level !== "low"
  property real drawn: 0
  property real run: 0
  readonly property real unit: width / 54
  readonly property color light: Qt.lighter(Look.accent, 1.35)
  readonly property color deep: Qt.hsva((Look.accent.hsvHue + 0.94) % 1, Math.min(1, Look.accent.hsvSaturation * 1.35), Math.min(1, Look.accent.hsvValue * 1.02), 1)
  // Points of each stroke and how long it is, in pen widths of 4 units.
  readonly property var strokes: [
    { points: [[34, 50], [52, 50], [52, 2], [2, 2], [2, 50], [27, 50], [27, 44]], length: 48.8 },
    { points: [[38, 10], [44, 10], [44, 42], [10, 42], [10, 10], [27, 10], [27, 4]], length: 31.8 },
    { points: [[4, 26], [8, 26]], length: 1 }
  ]
  implicitWidth: 27
  height: width * 52 / 54

  function draw() { if (Commons.Style.reduceMotion) { drawn = 1; return } running.stop(); run = 0; tracing.restart() }
  function sweep() { if (!Commons.Style.reduceMotion && !tracing.running && !running.running) running.restart() }
  function stir() {}
  Component.onCompleted: draw()
  onHotChanged: if (hot) sweep()

  NumberAnimation { id: tracing; target: mark; property: "drawn"; from: 0; to: 1; duration: 1150; easing.type: Easing.InOutCubic; onFinished: running.restart() }
  NumberAnimation { id: running; target: mark; property: "run"; from: 0; to: 1; duration: 1300; easing.type: Easing.InOutSine; onFinished: mark.run = 0 }
  Timer { running: mark.lively && mark.visible && !Commons.Style.reduceMotion; interval: 45000; repeat: true; onTriggered: mark.sweep() }

  MultiEffect {
    anchors.fill: parent; source: whole
    blurEnabled: true; blur: 1; blurMax: 14; brightness: 0.15
    opacity: mark.drawn < 1 ? 0 : mark.hot ? 0.9 : running.running ? 0.6 : 0.25
    Behavior on opacity { NumberAnimation { duration: Pace.turn } }
  }

  // The part of a stroke between from and to, in pen widths.
  component Trace: ShapePath {
    id: trace
    required property var stroke
    property real from: 0
    property real to: stroke.length
    strokeWidth: 4 * mark.unit; fillColor: "transparent"; capStyle: ShapePath.FlatCap; joinStyle: ShapePath.MiterJoin
    strokeStyle: ShapePath.DashLine
    dashPattern: [Math.max(0.001, to - from), 200]
    dashOffset: -from
    startX: stroke.points[0][0] * mark.unit; startY: stroke.points[0][1] * mark.unit
    PathPolyline { path: trace.stroke.points.map(function(p) { return Qt.point(p[0] * mark.unit, p[1] * mark.unit) }) }
  }
  // A lit part that enters at one end and leaves at the other.
  component Beam: Trace {
    property real reach
    from: Math.max(0, (stroke.length + reach) * beam.at - reach)
    to: Math.max(from, Math.min(stroke.length, (stroke.length + reach) * beam.at))
  }

  // The finished mark is a filled shape, because only a fill takes a gradient.
  Shape {
    id: whole
    anchors.fill: parent; preferredRendererType: Shape.CurveRenderer; z: 1
    opacity: mark.drawn >= 1 ? 1 : 0
    Behavior on opacity { id: veil; enabled: veil.targetValue === 1; NumberAnimation { duration: Pace.slow } }
    ShapePath {
      strokeColor: "transparent"; fillRule: ShapePath.WindingFill
      scale: Qt.size(mark.unit, mark.unit)
      fillGradient: LinearGradient { x1: 0; y1: 0; x2: mark.width; y2: mark.height; GradientStop { position: 0; color: mark.light } GradientStop { position: 0.55; color: Look.accent } GradientStop { position: 1; color: mark.deep } }
      PathSvg { path: "M0 0H54V52H34V48H50V4H29V12H12V40H42V12H38V8H46V44H29V52H0ZM4 4V24H8V8H25V4ZM4 28V48H25V44H8V28Z" }
    }
  }
  Shape {
    anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
    visible: whole.opacity < 1
    Trace { stroke: mark.strokes[0]; strokeColor: Look.accent; to: stroke.length * mark.drawn }
    Trace { stroke: mark.strokes[1]; strokeColor: Look.accent; to: stroke.length * mark.drawn }
    Trace { stroke: mark.strokes[2]; strokeColor: mark.drawn > 0.6 ? Look.accent : "transparent" }
  }
  Shape {
    id: beam
    readonly property real at: tracing.running ? mark.drawn : mark.run
    anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
    visible: mark.run > 0 || tracing.running; z: 2
    Beam { stroke: mark.strokes[0]; reach: 11; strokeColor: Qt.rgba(1, 1, 1, 0.3) }
    Beam { stroke: mark.strokes[0]; reach: 6.5; strokeColor: Qt.rgba(1, 1, 1, 0.45) }
    Beam { stroke: mark.strokes[0]; reach: 3; strokeColor: "white" }
    Beam { stroke: mark.strokes[1]; reach: 8; strokeColor: Qt.rgba(1, 1, 1, 0.3) }
    Beam { stroke: mark.strokes[1]; reach: 5; strokeColor: Qt.rgba(1, 1, 1, 0.45) }
    Beam { stroke: mark.strokes[1]; reach: 2.4; strokeColor: "white" }
  }
}
