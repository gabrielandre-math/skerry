import QtQuick
import QtQuick.Shapes
import qs.Commons as Commons
import "Kit"

// The way of the sound, as one string: from the microphone to who listens, and from who plays to the ears. What is heard
// now travels along it. In silence it is a straight line and nothing here runs.
Item {
  id: route
  // As measured, from 0 to 1.
  property real mic: 0
  property real out: 0
  // Smoothed, for whoever moves along.
  property real micLevel: 0
  property real outLevel: 0
  // Somebody records from the microphone, or plays.
  property bool heard: false
  property bool played: false
  // The room kept in the middle for the programs.
  property real room: 0
  // And at each end for the devices, which are of glass and would show it behind them.
  property real lead: 0
  property real trail: 0
  readonly property bool still: Commons.Style.reduceMotion || Look.prefs.calm === true
  readonly property bool plain: Look.level !== "full"
  readonly property int points: plain ? 56 : 84
  readonly property int span: 44
  property var past: ({ a: [], b: [] })
  property real clock: 0
  property var strands: [[], [], [], []]

  // A room is never silent. What it always sounds like is learned and does not count.
  property real hum: -60
  function decibels(v) { return v > 0.00001 ? 20 * Math.log(v) / Math.LN10 : -100 }
  function voiceOf(v) {
    var d = decibels(v)
    hum = d < hum ? hum + (d - hum) * 0.25 : Math.min(-34, hum + 0.02)
    var floor = Math.max(-50, hum + 9)
    return Math.max(0, Math.min(1, (d - floor) / (-8 - floor)))
  }
  function playOf(v) { return Math.max(0, Math.min(1, (decibels(v) + 52) / 48)) }
  readonly property bool awake: playOf(out) > 0 || mic > 0.0008 || rolling
  property bool rolling: false
  Timer { interval: route.plain ? 50 : 33; repeat: true; running: route.visible && route.awake; onTriggered: route.step(interval / 33) }

  function ease(now, to, pace) { var v = now + (to - now) * Math.min(1, (to > now ? 0.32 : 0.12) * pace); return v < 0.004 && to === 0 ? 0 : v }
  function step(pace) {
    micLevel = ease(micLevel, voiceOf(mic), pace)
    outLevel = ease(outLevel, playOf(out), pace)
    var a = past.a, b = past.b
    a.unshift(micLevel); b.unshift(outLevel)
    if (a.length > span) { a.pop(); b.pop() }
    var most = Math.max.apply(null, a.concat(b))
    var was = rolling
    rolling = most > 0
    // Already straight: nothing to draw again.
    if (still || !was && !rolling) return
    clock += 0.3 * pace
    draw()
  }
  onWidthChanged: draw()
  onHeightChanged: draw()
  onRoomChanged: draw()
  onLeadChanged: draw()
  onTrailChanged: draw()
  Component.onCompleted: draw()

  function draw() {
    var m = width / 2, g = room / 2
    strands = [ribbon(past.a, lead, m - g, 1, 0), ribbon(past.b, m + g, width - trail, 1, 0), plain ? [] : ribbon(past.a, lead, m - g, -0.55, 1.7), plain ? [] : ribbon(past.b, m + g, width - trail, -0.55, 1.7)]
  }
  // Drawn as a thin body and not as a stroke, so that it can fade along the way.
  function ribbon(past, from, to, tall, shift) {
    var top = [], low = [], n = points, long = to - from, mid = height / 2
    if (long < 4) return []
    for (var i = 0; i <= n; i++) {
      var u = i / n, at = u * (span - 1), k = Math.floor(at), f = at - k, one = past[k] || 0, two = past[k + 1] || 0, e = still ? 0 : one + (two - one) * f * f * (3 - 2 * f)
      // Tied at both ends.
      var tie = Math.sin(Math.PI * u), x = from + long * u
      var y = mid + tall * e * Math.sqrt(tie) * mid * 0.86 * (0.84 * Math.sin(x * 0.112 - clock + shift) + 0.16 * Math.sin(x * 0.262 - clock * 1.7 + shift)), h = (tall > 0 ? 0.95 : 0.6) + 0.7 * e
      top.push(Qt.point(x, y - h)); low.push(Qt.point(x, y + h))
    }
    return top.concat(low.reverse())
  }

  Spring { id: ears; target: route.heard ? 1 : 0; kind: Pace.fill; rest: 0.004 }
  Spring { id: song; target: route.played ? 1 : 0; kind: Pace.fill; rest: 0.004 }
  component Strand: ShapePath {
    id: strand
    property int which: 0
    property real from: 0
    property real to: 1
    property real start: 1
    property real end: 1
    property real light: 0
    readonly property color ink: Qt.alpha(Look.accent, 1)
    strokeWidth: -1; strokeColor: "transparent"
    fillGradient: LinearGradient {
      x1: strand.from; y1: 0; x2: Math.max(strand.from + 1, strand.to); y2: 0
      GradientStop { position: 0; color: Qt.alpha(strand.ink, strand.start * strand.light) }
      GradientStop { position: 0.55; color: Qt.alpha(strand.ink, (strand.start * 0.6 + strand.end * 0.4) * strand.light) }
      GradientStop { position: 1; color: Qt.alpha(strand.ink, strand.end * strand.light) }
    }
    PathPolyline { path: route.strands[strand.which] || [] }
  }
  Shape {
    anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
    // With nobody listening the string of the microphone fades out before it arrives anywhere.
    Strand { which: 0; from: route.lead; to: route.width / 2 - route.room / 2; end: ears.value; light: 0.42 + 0.58 * route.micLevel }
    Strand { which: 2; from: route.lead; to: route.width / 2 - route.room / 2; end: ears.value; light: 0.4 * route.micLevel }
    Strand { which: 1; from: route.width / 2 + route.room / 2; to: route.width - route.trail; start: 0.25 + 0.75 * song.value; light: 0.42 + 0.58 * route.outLevel }
    Strand { which: 3; from: route.width / 2 + route.room / 2; to: route.width - route.trail; start: 0.25 + 0.75 * song.value; light: 0.4 * route.outLevel }
  }
}
