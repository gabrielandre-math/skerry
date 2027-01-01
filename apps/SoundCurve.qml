import QtQuick
import QtQuick.Shapes
import "Kit"

// What a treatment does to each tone, from the lowest on the left to the highest on the right. In the simple mode it is
// only to be looked at; in the advanced one each band is a point to be dragged.
Item {
  id: plot
  // Pairs of Hz and dB around nothing.
  property var line: []
  property bool lit: true
  // No running from one shape to the other: the pointer is the one that moves it.
  property bool live: false
  property bool open: false
  property var bands: []
  property int chosen: -1
  property real most: 6
  property real least: -15
  // Names under the line: [Hz, text].
  property var names: []
  property var say: function(hz, db) { return "" }
  signal moved(int at, real hz, real db)
  signal dropped()
  signal added(real hz, real db)
  signal removed(int at)
  signal picked(int at)

  // Most of what is done by hand takes away, so the line of nothing stands high there.
  Spring { id: high; target: plot.open ? plot.most + 2.5 : 7; kind: Pace.unfold; rest: 0.01; onValueChanged: plot.draw() }
  Spring { id: low; target: plot.open ? plot.least - 1.5 : -7; kind: Pace.unfold; rest: 0.01; onValueChanged: plot.draw() }
  readonly property real floor: height - 20
  // The numbers of the side have a place of their own, so the curve never runs over them.
  Spring { id: side; target: plot.open ? 26 : 0; kind: Pace.unfold; rest: 0.05; onValueChanged: plot.draw() }
  function px(hz) { return side.value + Math.log(hz / 20) / Math.log(1000) * (width - side.value) }
  function hzAt(x) { return 20 * Math.pow(1000, Math.max(0, Math.min(1, (x - side.value) / Math.max(1, width - side.value)))) }
  function raw(db) { return (high.value - db) / (high.value - low.value) * floor }
  function py(db) { return Math.max(3, Math.min(floor - 2, raw(db))) }
  function dbAt(y) { return high.value - y / floor * (high.value - low.value) }

  property var was: []
  property var shown: []
  onLineChanged: { was = shown; if (live || !was.length) run.jump(1); else { run.target = 1; run.jump(0); run.running = true } draw() }
  Spring { id: run; target: 1; kind: Pace.unfold; rest: 0.002; onValueChanged: plot.draw() }
  onWidthChanged: draw()
  onHeightChanged: draw()
  property var stroke: []
  property var body: []
  function draw() {
    if (width < 8 || height < 30) return
    var l = line.length ? line : [[20, 0], [20000, 0]], f = run.value, now = [], o = []
    for (var i = 0; i < l.length; i++) {
      var d = was.length === l.length ? was[i][1] + (l[i][1] - was[i][1]) * f : l[i][1] * (was.length ? f : 1)
      now.push([l[i][0], d]); o.push(Qt.point(px(l[i][0]), Math.min(floor + 60, raw(d))))
    }
    shown = now; stroke = o
    body = [Qt.point(side.value, py(0))].concat(o, [Qt.point(width, py(0)), Qt.point(side.value, py(0))])
  }
  Component.onCompleted: draw()

  // ---- the paper
  Repeater {
    model: plot.open ? [50, 100, 200, 500, 1000, 2000, 5000, 10000] : []
    Rectangle { required property real modelData; x: Math.round(plot.px(modelData)); width: 1; height: plot.floor; color: Qt.alpha(Look.text, [100, 1000, 10000].indexOf(modelData) >= 0 ? 0.1 : 0.05) }
  }
  Repeater {
    model: plot.open ? [-12, -9, -6, -3, 3, 6] : []
    Item {
      required property real modelData
      y: plot.py(modelData); width: plot.width; opacity: 0.9
      Rectangle { x: side.value; width: parent.width - x; height: 1; color: Qt.alpha(Look.text, 0.05) }
      Label { y: -7; height: 14; width: side.value - 8; horizontalAlignment: Text.AlignRight; font.pixelSize: 9; color: Look.faint; text: (parent.modelData > 0 ? "+" : "") + parent.modelData }
    }
  }
  Rectangle { x: side.value; y: Math.round(plot.py(0)); width: parent.width - x; height: 1; color: Qt.alpha(Look.text, 0.16) }
  Repeater {
    model: plot.names
    Label { required property var modelData; x: Math.max(0, Math.min(plot.width - width, plot.px(modelData[0]) - width / 2)); y: plot.floor + 4; height: 14; font.pixelSize: 10; color: Look.dim; text: modelData[1] }
  }

  Shape {
    width: plot.width; height: plot.floor; clip: true; preferredRendererType: Shape.CurveRenderer
    opacity: plot.lit ? 1 : 0.4; Behavior on opacity { NumberAnimation { duration: Pace.fade } }
    ShapePath {
      strokeWidth: -1; strokeColor: "transparent"
      fillGradient: LinearGradient {
        x1: 0; y1: 0; x2: 0; y2: plot.floor
        GradientStop { position: 0; color: Qt.alpha(Look.accent, 0.34) }
        GradientStop { position: 0.5; color: Qt.alpha(Look.accent, 0.03) }
        GradientStop { position: 1; color: Qt.alpha(Look.accent, 0.34) }
      }
      PathPolyline { path: plot.body }
    }
    ShapePath { strokeWidth: 2; strokeColor: Look.accent; fillColor: "transparent"; joinStyle: ShapePath.RoundJoin; capStyle: ShapePath.RoundCap; PathPolyline { path: plot.stroke } }
  }

  // ---- the bands
  MouseArea {
    id: ground
    anchors.fill: parent; enabled: plot.open; visible: plot.open; hoverEnabled: true
    onClicked: plot.picked(-1)
    onDoubleClicked: function(m) { plot.added(plot.hzAt(m.x), Math.max(plot.least, Math.min(plot.most, plot.dbAt(m.y)))) }
  }
  Repeater {
    model: plot.open ? plot.bands.length : 0
    Item {
      id: dot
      required property int index
      readonly property var band: plot.bands[index] || { hz: 1000, db: 0 }
      readonly property bool on: plot.chosen === index
      readonly property bool flat: band.shape === "notch"
      x: plot.px(band.hz); y: plot.py(flat ? 0 : band.db)
      activeFocusOnTab: true
      onActiveFocusChanged: if (activeFocus) plot.picked(index)
      function push(hz, db) { plot.moved(index, Math.max(20, Math.min(20000, hz)), flat ? 0 : Math.max(plot.least, Math.min(plot.most, db))); plot.dropped() }
      Keys.onLeftPressed: push(band.hz / 1.03, band.db)
      Keys.onRightPressed: push(band.hz * 1.03, band.db)
      Keys.onUpPressed: push(band.hz, band.db + 0.5)
      Keys.onDownPressed: push(band.hz, band.db - 0.5)
      Keys.onDeletePressed: plot.removed(index)
      Rectangle {
        x: -8; y: -8; width: 16; height: 16; radius: 8; scale: near.value
        color: dot.on ? Look.accent : Look.solid; border.width: 2; border.color: dot.on ? "#ffffff" : Look.accent
        Behavior on color { ColorAnimation { duration: Pace.tint } }
      }
      Spring { id: near; target: grip.pressed ? 1.25 : grip.containsMouse || dot.on ? 1.1 : 0.85; kind: Pace.quick }
      // What it is, while it is being moved.
      Rectangle {
        readonly property bool under: dot.y < 34
        visible: opacity > 0.01; opacity: grip.pressed ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Pace.tint } }
        x: Math.max(-dot.x, Math.min(plot.width - dot.x - width, -width / 2)); y: under ? 14 : -38; width: tag.implicitWidth + 18; height: 24; radius: 8; color: Qt.tint(Look.solid, Look.fillHover); border.width: 1; border.color: Look.line
        Label { id: tag; anchors.centerIn: parent; font.pixelSize: 11; font.features: ({ tnum: 1 }); text: plot.say(dot.band.hz, dot.flat ? null : dot.band.db) }
      }
      MouseArea {
        id: grip
        x: -14; y: -14; width: 28; height: 28; hoverEnabled: true; preventStealing: true; cursorShape: Qt.PointingHandCursor; acceptedButtons: Qt.LeftButton
        property point off
        property bool went: false
        onPressed: function(m) { off = Qt.point(m.x - 14, m.y - 14); went = false; dot.forceActiveFocus(); plot.picked(dot.index) }
        onPositionChanged: function(m) {
          if (!pressed) return
          var p = mapToItem(plot, m.x - off.x, m.y - off.y)
          went = true
          plot.moved(dot.index, plot.hzAt(p.x), dot.flat ? 0 : Math.max(plot.least, Math.min(plot.most, plot.dbAt(p.y))))
        }
        onReleased: if (went) plot.dropped()
        onCanceled: if (went) plot.dropped()
      }
    }
  }
}
