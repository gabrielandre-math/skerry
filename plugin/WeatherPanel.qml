import QtQuick
import QtQuick.Shapes
import "."

// The weather of the place: now, the next hours on a line, and the days that come.
Sheet {
  id: root
  panelWidth: 430
  panelHeight: all.height + 40
  focusItem: keys
  cascades: [all]
  readonly property var w: Store.weather || ({ place: "", feel: "", hum: "", wind: "", days: [], hours: [] })
  readonly property var hours: {
    var from = Store.now.getTime() - 5400000
    return w.hours.filter(function(h) { return new Date(h.d + "T" + ("0" + h.h).slice(-2) + ":00").getTime() > from }).slice(0, 9)
  }
  function say(k, a) { return Store.t("wx." + k).replace("%1", a === undefined ? "" : a) }
  readonly property var today: w.days[0] || ({})

  component Section: Rectangle { width: parent ? parent.width : 0; radius: 18; color: Look.fill }
  component Dim: Label { font.pixelSize: 11; color: Look.dim }

  Item { id: keys; focus: true; Keys.onEscapePressed: root.dismissed() }

  Column {
    id: all
    x: 20; y: 20; width: parent.width - 40; spacing: 12

    Item {
      width: parent.width; height: 92
      Label { width: 250; text: root.w.place; font.family: Look.display; font.pixelSize: 17; font.weight: Font.DemiBold }
      Roll { y: 22; x: -2; text: Store.weatherTemp; family: Look.display; size: 54; weight: Font.Light }
      Symbol { anchors.right: parent.right; y: 2; lively: true; name: Store.weatherName; size: 44; stroke: 1.5; color: Sense.tone(name) }
      Column {
        anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.bottomMargin: 4; spacing: 2
        Label { anchors.right: parent.right; font.pixelSize: 13; font.weight: Font.Medium; text: Store.t("feels").arg(root.w.feel) }
        Dim { anchors.right: parent.right; font.pixelSize: 12; text: Store.t("air").arg(root.w.hum).arg(root.w.wind) }
      }
    }

    // ---- the next hours: how warm, and how likely the rain
    Section {
      id: ahead
      visible: root.hours.length > 1
      height: 172
      readonly property var temps: root.hours.map(function(h) { return Number(h.t) })
      readonly property real low: Math.min.apply(null, temps)
      readonly property real high: Math.max.apply(null, temps)
      readonly property real step: (width - 24) / Math.max(1, root.hours.length)
      function px(i) { return 12 + step * (i + 0.5) }
      function py(v) { return 62 + 34 * (1 - (v - low) / Math.max(1, high - low)) }
      readonly property var curve: {
        var out = [], t = temps, n = t.length
        for (var i = 0; i < n - 1; i++) for (var s = 0; s < 8; s++) {
          var u = s / 8, a = t[Math.max(0, i - 1)], b = t[i], c = t[i + 1], d = t[Math.min(n - 1, i + 2)]
          var v = b + 0.5 * u * (c - a + u * (2 * a - 5 * b + 4 * c - d + u * (3 * (b - c) + d - a)))
          out.push(Qt.point(px(i) + step * u, py(Math.max(low, Math.min(high, v)))))
        }
        if (n) out.push(Qt.point(px(n - 1), py(t[n - 1])))
        return out
      }
      Dim { x: 16; y: 12; text: root.say("hours"); font.weight: Font.DemiBold }
      Shape {
        anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
        ShapePath {
          strokeColor: "transparent"
          fillGradient: LinearGradient { x1: 0; y1: 58; x2: 0; y2: 112; GradientStop { position: 0; color: Qt.alpha(Look.warn, 0.28) } GradientStop { position: 1; color: Qt.alpha(Look.warn, 0) } }
          PathPolyline { path: ahead.curve.length ? [Qt.point(ahead.curve[0].x, 112)].concat(ahead.curve, [Qt.point(ahead.curve[ahead.curve.length - 1].x, 112), Qt.point(ahead.curve[0].x, 112)]) : [] }
        }
        ShapePath { strokeColor: Look.warn; strokeWidth: 2; fillColor: "transparent"; joinStyle: ShapePath.RoundJoin; capStyle: ShapePath.RoundCap; PathPolyline { path: ahead.curve } }
      }
      Repeater {
        model: root.hours.length
        Item {
          id: hour
          required property int index
          readonly property var one: root.hours[index] || ({ t: 0, h: 0, c: 0, r: 0 })
          readonly property bool wet: Number(one.r) >= 20
          x: ahead.px(index) - ahead.step / 2; width: ahead.step; height: parent.height
          Label { width: parent.width; y: ahead.py(Number(hour.one.t)) - 24; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 12; font.weight: Font.DemiBold; text: hour.one.t + "°" }
          Rectangle { visible: hour.index === 0; x: parent.width / 2 - 4; y: ahead.py(Number(hour.one.t)) - 4; width: 8; height: 8; radius: 4; color: Look.warn }
          Symbol { width: parent.width; y: 110; height: 20; name: Store.weatherSymbol(hour.one.c, hour.one.h); size: 18; color: Sense.tone(name) }
          Dim { width: parent.width; y: 133; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 10; font.weight: Font.DemiBold; color: Sense.wet; text: hour.wet ? hour.one.r + "%" : "" }
          Dim { width: parent.width; y: 149; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 10; text: hour.index === 0 ? root.say("now") : hour.one.h + " h" }
        }
      }
    }

    // ---- the days, each one on the same scale
    Section {
      id: days
      visible: root.w.days.length > 0
      height: list.height + 16
      readonly property real low: Math.min.apply(null, root.w.days.map(function(d) { return Number(d.lo) }).concat([99]))
      readonly property real high: Math.max.apply(null, root.w.days.map(function(d) { return Number(d.hi) }).concat([-99]))
      Column {
        id: list
        x: 16; y: 8; width: parent.width - 32
        Repeater {
          model: root.w.days.length
          Item {
            id: day
            required property int index
            readonly property var one: root.w.days[index] || ({ d: "", lo: 0, hi: 0, c: 0 })
            readonly property string named: Store.locale.toString(new Date(one.d + "T12:00"), "dddd")
            width: parent.width; height: 38
            Rectangle { visible: day.index > 0; width: parent.width; height: 1; color: Look.line }
            Label { height: parent.height; width: 112; font.weight: Font.Medium; text: day.index === 0 ? Store.t("today") : day.named.charAt(0).toUpperCase() + day.named.slice(1) }
            Symbol { x: 116; width: 22; height: parent.height; name: Store.weatherSymbol(day.one.c, 12); size: 19; color: Sense.tone(name) }
            Dim { x: 144; height: parent.height; width: 36; font.weight: Font.DemiBold; color: Sense.wet; text: Number(day.one.r) >= 20 ? day.one.r + "%" : "" }
            Label { x: 182; width: 30; height: parent.height; horizontalAlignment: Text.AlignRight; color: Look.dim; text: day.one.lo + "°" }
            Rectangle {
              id: track
              x: 222; width: parent.width - x - 38; height: 5; radius: 2.5; anchors.verticalCenter: parent.verticalCenter; color: Look.fillHover
              readonly property real span: Math.max(1, days.high - days.low)
              Rectangle { height: 5; radius: 2.5; gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: Sense.wet } GradientStop { position: 1; color: Look.warn } } x: parent.width * (day.one.lo - days.low) / track.span; width: Math.max(6, parent.width * (day.one.hi - day.one.lo) / track.span) }
            }
            Label { anchors.right: parent.right; height: parent.height; font.weight: Font.DemiBold; text: day.one.hi + "°" }
          }
        }
      }
    }
    Dim { visible: !!root.today.up; x: 16; width: parent.width - 32; text: root.say("sun").replace("%2", root.today.up || "").replace("%3", root.today.down || "").replace("%4", root.today.uv || "0") }
  }
}
