import QtQuick
import "Kit"

// One effect of the advanced mode, drawn from what the engine says it has: whether it is on, how strong, and each number
// for who opens it.
Item {
  id: fx
  property var page: null
  // { type, ready?, fields } and what is set now, or nothing.
  property var spec: ({ type: "", fields: [] })
  property var mine: null
  // What each ready strength is in numbers, to go on by hand from where it is.
  property var numbers: ({})
  property var press: null
  property bool open: false
  signal changed(var to)
  signal dropped()

  readonly property string type: spec.type
  readonly property var fields: spec.fields
  readonly property bool pick: fields.length === 1 && !!fields[0].pick
  // Some are there or not; others are always there and only stand somewhere.
  readonly property bool comes: !!spec.ready || ["highpass", "expander"].indexOf(type) >= 0
  readonly property bool on: !comes && !pick || !!mine
  readonly property bool single: fields.length === 1 && !spec.ready && !pick
  readonly property bool deep: !single && !pick
  readonly property bool slim: width < 560
  function at(f) {
    if (mine && mine[f.id] !== undefined) return mine[f.id]
    if (mine && mine.strength && numbers[mine.strength] && numbers[mine.strength][f.id] !== undefined) return numbers[mine.strength][f.id]
    return f.start
  }
  // All the numbers go together: an effect with only half of them would take the rest from elsewhere.
  function filled() { var o = { type: type }; fields.forEach(function(f) { o[f.id] = at(f) }); return o }
  function write(id, v) { var o = filled(); o[id] = v; changed(o) }
  function turn() { changed(mine ? null : spec.ready ? { type: type, strength: "medium" } : filled()); dropped() }
  function share(f, v) { return f.scale === "log" ? Math.log(v / f.min) / Math.log(f.max / f.min) : (v - f.min) / (f.max - f.min) }
  function back(f, s) { var v = f.scale === "log" ? f.min * Math.pow(f.max / f.min, s) : f.min + (f.max - f.min) * s; return Number((Math.round(v / f.step) * f.step).toFixed(3)) }

  width: parent ? parent.width : 0
  height: brow + drop.value
  readonly property real brow: slim && !deepOnly ? 88 : 56
  readonly property bool deepOnly: deep && !spec.ready && !comes
  clip: true

  Rectangle { width: parent.width; height: 1; color: Look.line }
  Press {
    enabled: fx.deep; width: parent.width - (fx.slim || fx.deepOnly ? 0 : side.width + 8); height: 56; radius: 10; hover: "transparent"
    onClicked: fx.open = !fx.open
    Label { id: name; y: 10; width: Math.min(implicitWidth, parent.width - 24); text: fx.page.t("t." + fx.type); color: fx.on ? Look.text : Look.dim }
    Glyph { visible: fx.deep; x: name.width + 5; y: 10; width: 16; height: name.height; text: "󰅀"; font.pixelSize: 14; color: Look.dim; rotation: fx.open ? 180 : 0; Behavior on rotation { NumberAnimation { duration: Pace.still(180); easing.type: Easing.OutCubic } } }
    Label { y: 29; width: parent.width - 10; font.pixelSize: 11; color: Look.dim; text: fx.deepOnly && !fx.open ? fx.fields.map(function(f, i) { var w = fx.page.t("f." + f.id) + " " + fx.page.measure(fx.type, f, fx.at(f)).replace(/^[A-Z](?=[a-zà-ú])/, function(c) { return c.toLowerCase() }); return i ? w.charAt(0).toLowerCase() + w.slice(1) : w }).join(", ") : fx.page.t("t." + fx.type + ".h") }
  }
  Row {
    id: side
    visible: !fx.deepOnly
    anchors.right: parent.right; y: fx.slim ? 52 : 28 - height / 2; spacing: 10
    Segments {
      visible: !!fx.spec.ready; anchors.verticalCenter: parent.verticalCenter; size: 12; pad: 20; cell: 26
      options: [["", fx.page.t("m.off")]].concat((fx.spec.ready || []).map(function(r) { return [r, fx.page.t("r." + r)] })).concat(fx.mine && !fx.mine.strength ? [["own", fx.page.t("m.own")]] : [])
      value: !fx.mine ? "" : fx.mine.strength || "own"
      onChosen: function(to) { if (to === "own") return; fx.changed(to === "" ? null : { type: fx.type, strength: to }); fx.dropped() }
    }
    Segments {
      visible: fx.pick; anchors.verticalCenter: parent.verticalCenter; size: 12; pad: 20; cell: 26
      options: [["", fx.page.t("m.off")]].concat((fx.pick ? fx.fields[0].pick : []).map(function(v) { return [v, fx.page.measure(fx.type, fx.fields[0], v)] }))
      value: fx.mine ? fx.mine[fx.fields[0].id] : ""
      onChosen: function(to) { var o = { type: fx.type }; o[fx.fields[0].id] = to; fx.changed(to === "" ? null : o); fx.dropped() }
    }
    Dial { visible: fx.single; width: 268; height: 34; field: fx.fields[0]; opacity: fx.on ? 1 : 0.5 }
    Pieces.Toggle { visible: fx.comes && !fx.spec.ready; anchors.verticalCenter: parent.verticalCenter; on: !!fx.mine; onClicked: fx.turn() }
  }

  component Dial: Item {
    id: dial
    property var field: ({ id: "", min: 0, max: 1, start: 0, step: 1 })
    property bool named: false
    readonly property real now: field.pick ? 0 : fx.at(field)
    height: named ? 46 : 34
    Label { visible: dial.named; y: 0; width: parent.width - 80; height: 16; font.pixelSize: 11; color: Look.dim; text: fx.page.t("f." + dial.field.id) }
    Label { anchors.right: parent.right; y: dial.named ? 0 : 0; width: 76; height: dial.named ? 16 : 34; horizontalAlignment: Text.AlignRight; font.pixelSize: dial.named ? 11 : 12; font.features: ({ tnum: 1 }); text: fx.page.measure(fx.type, dial.field, fx.back(dial.field, track.held)) }
    Slide {
      id: track
      y: dial.named ? 14 : 0; width: parent.width - (dial.named ? 0 : 80); height: dial.named ? 30 : 34; wheels: false; live: true
      value: dial.field.pick ? 0 : fx.share(dial.field, dial.now)
      onMoved: function(to) { fx.write(dial.field.id, fx.back(dial.field, to)) }
      onDraggingChanged: if (!dragging) fx.dropped()
    }
  }

  Spring { id: drop; target: fx.open && fx.deep ? inside.height + 14 : 0; kind: Pace.unfold; rest: 0.1 }
  Item {
    id: inside
    visible: drop.value > 0.5; y: fx.brow; width: parent.width; height: Math.max(rows.height, graph.visible ? graph.height : 0); opacity: (fx.on ? 1 : 0.55) * Math.min(1, drop.value / Math.max(1, height))
    SoundKnee { id: graph; visible: fx.type === "compressor"; width: fx.slim ? 120 : 168; height: width; points: fx.press; from: fx.type === "compressor" ? fx.at(fx.fields[0]) : 0; lit: fx.on }
    Grid {
      id: rows
      x: graph.visible ? graph.width + 24 : 0; width: parent.width - x; columns: graph.visible && fx.width < 620 || width < 400 ? 1 : 2; columnSpacing: 28; rowSpacing: 6
      Repeater { model: fx.deep ? fx.fields : []; Dial { required property var modelData; field: modelData; named: true; width: (rows.width - (rows.columns - 1) * 28) / rows.columns } }
    }
  }
}
