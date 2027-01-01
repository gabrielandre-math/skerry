import QtQuick
import Quickshell.Io
import "Kit"

// Eight boxes around the head, heard on a pair of headphones: where they stand, which head hears them, and a test that
// finds the head that suits who listens. Nothing makes a sound by itself.
Rectangle {
  id: room
  property var page: null
  property var motor: null
  function t(k) { return page.t(k) }
  readonly property var now: motor.surround
  readonly property var heads: now ? now.heads : []
  readonly property bool on: !!now && now.on
  readonly property bool all: page.outId === "skerry.seven"
  readonly property var places: page.outs.filter(function(o) { return !o.spare && o.name !== "skerry.seven" && !/^sink-sunshine/.test(o.name) && page.layout(o).length <= 2 && !!motor.device(o.key + ":out") })
  // Where it plays. Headphones come first, and then what is in use.
  readonly property var dest: places.find(function(o) { return !!room.now && o.key + ":out" === room.now.to }) || (page.out && places.indexOf(page.out) >= 0 && worn(page.out) ? page.out : null) || places.find(worn) || places.find(function(o) { return o === page.out }) || places[0] || null
  function worn(o) { return ["headphones", "headset"].indexOf(page.kindOf(o)) >= 0 }
  property bool open: false
  property string fault: ""
  property bool wanted: false

  visible: motor.ready && heads.length > 0 && places.length > 0
  width: parent ? parent.width : 0; radius: 12; color: Look.fill; clip: true
  height: 60 + drop.value
  readonly property bool slim: width < 600

  // ---- its own commands: turning it on takes a moment and a sound of the test lasts as long as it lasts
  property var then: null
  property string body: ""
  function run(args, what, after) { if (doing.running) return; body = what ? JSON.stringify(what) : ""; then = after || null; doing.stdinEnabled = body !== ""; doing.command = [page.tool, "audio", "seven"].concat(args); doing.running = true }
  Process {
    id: doing
    onStarted: if (room.body !== "") { write(room.body + "\n"); stdinEnabled = false }
    stdout: StdioCollector { id: said }
    onExited: {
      var r, f = room.then
      try { r = JSON.parse(said.text) } catch (e) { r = { ok: false, error: "any" } }
      room.fault = r.ok ? "" : r.error
      Qt.callLater(function() { if (f) f(r); room.motor.read() })
    }
  }
  function turn() {
    if (on) {
      if (all && dest) page.use(dest)
      run(["off"])
    } else { open = true; wanted = true; run(["on"].concat(dest ? ["--to", dest.key + ":out"] : []), null, function(r) { if (!r.ok) room.wanted = false; else room.take() }) }
  }
  // It becomes what is heard as soon as it is there to be chosen.
  function take() { var e = page.outs.find(function(o) { return o.name === "skerry.seven" }); if (wanted && e && page.nodeOf(e.name)) { wanted = false; page.use(e) } }
  Connections { target: room.page; function onOutsChanged() { room.take() } }

  // ---- the boxes
  property var boxes: []
  readonly property var held: now ? now.boxes : []
  onHeldChanged: if (!grabbed) boxes = held
  property bool grabbed: false
  property string chosen: ""
  readonly property var pairs: ({ FL: "FR", FR: "FL", SL: "SR", SR: "SL", RL: "RR", RR: "RL" })
  function box(at) { return boxes.find(function(b) { return b.at === at }) || { at: at, degrees: 0, db: 0 } }
  // Both sides move alike: a room that hangs to one side is nobody's wish.
  function move(at, degrees) {
    var left = at.charAt(1) === "L", d = Math.round(Math.max(5, Math.min(175, left ? degrees : -degrees)))
    grabbed = true
    boxes = boxes.map(function(b) { return b.at !== at && b.at !== pairs[at] ? b : { at: b.at, db: b.db, degrees: b.at.charAt(1) === "L" ? d : -d } })
  }
  function level(at, db) { grabbed = true; boxes = boxes.map(function(b) { return b.at !== at && b.at !== pairs[at] ? b : { at: b.at, db: db, degrees: b.degrees } }) }
  function dropped() { if (!grabbed) return; grabbed = false; run(["adjust", "-"], { boxes: boxes }) }

  // ---- the test
  property bool testing: false
  property int turnNow: 0
  property int total: 24
  property bool sounding: false
  property var result: null
  property int last: -1
  function begin() { result = null; last = -1; run(["hearing", "begin"].concat(dest ? ["--to", dest.key + ":out"] : []), null, function(r) { if (!r.ok) { room.testing = false; return } room.total = r.total; room.turnNow = 1; room.play() }) }
  function play() { if (doing.running) return; sounding = true; run(["hearing", "play"], null, function() { room.sounding = false }) }
  function answer(deg) {
    if (doing.running || !turnNow) return
    last = deg
    run(["hearing", "answer", String(deg)], null, function(r) {
      if (!r.ok) return
      if (!r.done) { room.turnNow = r.n; breath.restart(); return }
      room.result = r.result; room.turnNow = 0; room.last = -1
      if (r.result.sure && r.result.best !== room.now.head) room.run(["adjust", "-"], { head: r.result.best })
    })
  }
  Timer { id: breath; interval: 420; onTriggered: { room.last = -1; if (room.testing) room.play() } }
  function stop() { testing = false; turnNow = 0; result = null; sounding = false; breath.stop(); closing.running = true }
  Process { id: closing; command: [room.page.tool, "audio", "seven", "hearing", "stop"] }
  function headName(id) { var n = heads.findIndex(function(h) { return h.id === id }); return String(n + 1) }

  // ---- what is seen
  Press {
    width: parent.width - 70; height: 60; radius: 12; hover: "transparent"
    onClicked: room.open = !room.open
    Label { id: name; x: 16; y: 11; text: room.t("7") }
    Glyph { x: name.x + name.width + 5; y: 11; width: 16; height: name.height; text: "󰅀"; font.pixelSize: 14; color: Look.dim; rotation: room.open ? 180 : 0; Behavior on rotation { NumberAnimation { duration: Pace.still(180); easing.type: Easing.OutCubic } } }
    Pieces.Plain { x: 16; y: 32; width: parent.width - 20; color: room.fault !== "" ? Look.warn : Look.dim; text: room.fault !== "" ? room.t(room.page.has("e." + room.fault) ? "e." + room.fault : "e.any") : room.wanted ? room.t("m.7.coming") : room.t("7.h") }
  }
  Pieces.Toggle { anchors.right: parent.right; anchors.rightMargin: 10; y: 16; on: room.on || room.wanted; onClicked: room.turn() }

  Spring { id: drop; target: room.open ? inside.height + 20 : 0; kind: Pace.unfold; rest: 0.1 }
  Item {
    id: inside
    visible: drop.value > 0.5; y: 62; x: 16; width: parent.width - 32; opacity: Math.min(1, drop.value / Math.max(1, height))
    height: room.slim ? view.height + 16 + (room.testing ? quiz.height : sets.height) : Math.max(view.height, room.testing ? quiz.height : sets.height)

    Item {
      id: view
      width: room.slim ? parent.width : 268; height: 268
      readonly property real r: 104
      readonly property real cx: width / 2
      readonly property real cy: height / 2
      Rectangle { x: view.cx - view.r; y: view.cy - view.r; width: view.r * 2; height: width; radius: view.r; color: Qt.alpha(Look.text, 0.03); border.width: 1; border.color: Look.line }
      Pieces.Plain { x: view.cx - width / 2; y: -2; height: 14; font.pixelSize: 10; text: room.t("m.7.front"); visible: room.testing }
      Pieces.Plain { x: view.cx - width / 2; y: view.height - 12; height: 14; font.pixelSize: 10; text: room.t("m.7.back"); visible: room.testing }
      // Who listens, from above.
      Item {
        x: view.cx - 22; y: view.cy - 22; width: 44; height: 44
        Rectangle { visible: room.sounding && Look.prefs.calm !== true; anchors.centerIn: parent; width: 44 + 40 * grow; height: width; radius: width / 2; color: "transparent"; border.width: 1.5; border.color: Look.accent; opacity: 0.6 * (1 - grow); property real grow: 0; NumberAnimation on grow { running: room.sounding && Look.prefs.calm !== true; from: 0; to: 1; duration: 900; loops: Animation.Infinite } }
        Rectangle { x: -3; y: 15; width: 7; height: 15; radius: 3.5; color: Look.solid; border.width: 1.5; border.color: Look.dim }
        Rectangle { x: 40; y: 15; width: 7; height: 15; radius: 3.5; color: Look.solid; border.width: 1.5; border.color: Look.dim }
        Rectangle { x: 18; y: -3; width: 8; height: 8; radius: 2; rotation: 45; color: Look.solid; border.width: 1.5; border.color: Look.dim }
        Rectangle { x: 1; y: 1; width: 42; height: 42; radius: 21; color: Look.solid; border.width: 1.5; border.color: room.sounding ? Look.accent : Look.dim; Behavior on border.color { ColorAnimation { duration: Pace.fade } } }
      }
      Repeater {
        model: ["FC", "FL", "FR", "SL", "SR", "RL", "RR", "LFE"]
        Item {
          id: one
          required property string modelData
          readonly property var b: room.box(modelData)
          readonly property bool free: !!room.pairs[modelData]
          readonly property bool picked: room.chosen === modelData || room.chosen !== "" && room.pairs[room.chosen] === modelData
          readonly property real a: turn.value * Math.PI / 180
          readonly property real far: modelData === "LFE" ? view.r * 0.56 : view.r
          Spring { id: turn; target: one.b.degrees; kind: room.grabbed ? Pace.track : Pace.unfold; rest: 0.05 }
          x: view.cx - Math.sin(a) * far; y: view.cy - Math.cos(a) * far
          opacity: room.testing ? 0 : 1; visible: opacity > 0.01; Behavior on opacity { NumberAnimation { duration: Pace.fade } }
          Rectangle {
            x: -13; y: -9; width: 26; height: 18; radius: 5; rotation: -turn.value; scale: lift.value
            color: one.picked ? Look.accent : Look.solid; border.width: 1.5; border.color: one.picked ? Look.accent : Look.dim
            Behavior on color { ColorAnimation { duration: Pace.tint } }
            Rectangle { visible: one.modelData !== "LFE"; x: 5; y: 12; width: 16; height: 2; radius: 1; color: one.picked ? Look.accentText : Look.dim }
            Rectangle { visible: one.modelData === "LFE"; anchors.centerIn: parent; width: 8; height: 8; radius: 4; color: one.picked ? Look.accentText : Look.dim }
          }
          Spring { id: lift; target: pull.pressed ? 1.15 : pull.containsMouse ? 1.07 : 1; kind: Pace.quick }
          Tip { visible: pull.containsMouse && !pull.pressed; x: -width / 2; y: 16; text: room.t("ch." + one.modelData) }
          MouseArea {
            id: pull
            x: -18; y: -18; width: 36; height: 36; hoverEnabled: true; preventStealing: true; cursorShape: Qt.PointingHandCursor
            property bool went: false
            onPressed: { went = false; room.chosen = one.modelData }
            onPositionChanged: function(m) { if (!pressed || !one.free) return; var p = mapToItem(view, m.x, m.y); went = true; room.move(one.modelData, Math.atan2(view.cx - p.x, view.cy - p.y) * 180 / Math.PI) }
            onReleased: if (went) room.dropped()
          }
        }
      }
      // The places a sound of the test can come from.
      Repeater {
        model: 8
        Press {
          id: spot
          required property int index
          readonly property int deg: index * 45
          x: view.cx - Math.sin(deg * Math.PI / 180) * view.r - 22; y: view.cy - Math.cos(deg * Math.PI / 180) * view.r - 22; width: 44; height: 44; radius: 22
          opacity: room.testing ? 1 : 0; visible: opacity > 0.01; Behavior on opacity { NumberAnimation { duration: Pace.fade } }
          readonly property bool free: room.turnNow > 0 && !room.sounding
          readonly property bool said: room.last === deg
          enabled: free; hover: "transparent"
          onClicked: room.answer(deg)
          Rectangle {
            anchors.centerIn: parent; width: 28; height: 28; radius: 14; scale: swell.value
            color: spot.said ? Look.accent : Qt.tint(Look.solid, spot.hovered && spot.free ? Look.fillHover : Look.fill); border.width: 1.5; border.color: spot.said ? Look.accent : spot.free ? Look.dim : Look.faint
            Behavior on color { ColorAnimation { duration: Pace.fade } }
            Behavior on border.color { ColorAnimation { duration: Pace.fade } }
          }
          Spring { id: swell; target: spot.said ? 1.16 : spot.hovered && spot.free ? 1.1 : 1; kind: Pace.quick }
        }
      }
    }

    Column {
      id: sets
      x: room.slim ? 0 : view.width + 28; y: room.slim ? view.height + 16 : 0; width: parent.width - x; spacing: 4
      opacity: room.testing ? 0 : 1; visible: opacity > 0.01; enabled: !room.testing; Behavior on opacity { NumberAnimation { duration: Pace.fade } }
      Item {
        width: parent.width; height: room.chosen === "" ? 20 : 48
        Pieces.Plain { visible: room.chosen === ""; width: parent.width; height: parent.height; text: room.t("m.7.drag") }
        Label { visible: room.chosen !== ""; height: 18; width: parent.width - 90; font.pixelSize: 12; text: room.chosen === "" ? "" : room.t("ch." + room.chosen) + (room.pairs[room.chosen] ? ", " + Math.abs(Math.round(room.box(room.chosen).degrees)) + "°" : "") }
        Label { visible: room.chosen !== ""; anchors.right: parent.right; width: 86; height: 18; horizontalAlignment: Text.AlignRight; font.pixelSize: 12; font.features: ({ tnum: 1 }); text: (room.box(room.chosen).db > 0 ? "+" : "") + room.page.decimal(room.box(room.chosen).db).replace("-", "−") + " dB" }
        Slide { visible: room.chosen !== ""; y: 16; width: parent.width; height: 32; wheels: false; value: (room.box(room.chosen).db + 12) / 18; onMoved: function(to) { room.level(room.chosen, Math.round((to * 18 - 12) * 2) / 2) } onDraggingChanged: if (!dragging) room.dropped() }
      }
      Pieces.Plain { height: 24; verticalAlignment: Text.AlignBottom; text: room.t("m.7.for") }
      Segments { size: 12; pad: 20; cell: 26; enabled: room.on; opacity: room.on ? 1 : 0.5; options: [[true, room.t("m.7.all")], [false, room.t("m.7.some")]]; value: room.all; onChosen: function(to) { if (to) { room.wanted = true; room.take() } else if (room.dest) room.page.use(room.dest) } }
      Pieces.Plain { height: 24; verticalAlignment: Text.AlignBottom; visible: room.places.length > 1; text: room.t("m.7.to") }
      Flow {
        width: parent.width; spacing: 6; visible: room.places.length > 1
        Repeater { model: room.places; Pieces.Pick { required property var modelData; height: 32; text: modelData.title; on: !!room.dest && room.dest.name === modelData.name; onClicked: room.run(["adjust", "-"], { to: modelData.key + ":out" }) } }
      }
      Pieces.Plain { visible: !!room.dest && !room.worn(room.dest); width: parent.width; topPadding: 4; wrapMode: Text.Wrap; text: room.t("m.7.worn") }
      Pieces.Plain { height: 24; verticalAlignment: Text.AlignBottom; visible: room.heads.length > 1; text: room.t("m.7.head") }
      Flow {
        width: parent.width; spacing: 6; visible: room.heads.length > 1
        Repeater { model: room.heads; Pieces.Pick { required property var modelData; required property int index; height: 32; text: String(index + 1); on: !!room.now && room.now.head === modelData.id; onClicked: room.run(["adjust", "-"], { head: modelData.id }) } }
        Pieces.Button { height: 32; text: room.t("7.test"); onClicked: { room.result = null; room.turnNow = 0; room.testing = true } }
      }
      // Who is sending more than two sides, which is how one knows that a game found it.
      Repeater {
        model: room.motor.now ? room.motor.now.programs.filter(function(p) { return p.device === "skerry.seven" && p.channels > 0 }) : []
        Pieces.Plain { required property var modelData; height: 22; width: sets.width; verticalAlignment: Text.AlignBottom; text: room.t(modelData.channels > 2 ? "m.7.gets" : "m.7.two").replace("%1", modelData.name).replace("%2", room.page.format(modelData.channels)) }
      }
    }

    Column {
      id: quiz
      x: room.slim ? 0 : view.width + 28; y: room.slim ? view.height + 16 : Math.max(0, (view.height - height) / 2); width: parent.width - x; spacing: 8
      opacity: room.testing ? 1 : 0; visible: opacity > 0.01; enabled: room.testing; Behavior on opacity { NumberAnimation { duration: Pace.fade } }
      Label { width: parent.width; font.pixelSize: 15; font.weight: Font.DemiBold; wrapMode: Text.Wrap; text: !room.result ? room.t("7.test") : room.result.sure ? room.t("7.test.best").replace("%1", room.headName(room.result.best)) : room.t("7.test.tie") }
      Label { visible: !room.result; width: parent.width; wrapMode: Text.Wrap; font.pixelSize: 12; color: Look.dim; lineHeight: 1.15; text: room.turnNow ? room.t("m.7.count").replace("%1", room.turnNow).replace("%2", room.total) : room.t("7.test.h") }
      Rectangle { visible: room.turnNow > 0; width: parent.width; height: 4; radius: 2; color: Qt.alpha(Look.text, 0.13); Rectangle { height: 4; radius: 2; color: Look.accent; width: parent.width * along.value; Spring { id: along; target: Math.max(0, room.turnNow - 1) / room.total; kind: Pace.unfold } } }
      Repeater {
        model: room.result ? room.result.heads : []
        Item { required property var modelData; width: quiz.width; height: 22; Label { height: parent.height; font.pixelSize: 12; text: room.t("m.7.one").replace("%1", room.headName(parent.modelData.id)) } Pieces.Plain { anchors.right: parent.right; height: parent.height; text: room.t("m.7.off").replace("%1", Math.round(parent.modelData.error)) } }
      }
      Row {
        spacing: 6; topPadding: 4
        Pieces.Button { visible: !room.turnNow; text: room.result ? room.t("m.7.redo") : room.t("m.7.begin"); onClicked: room.begin() }
        Pieces.Button { visible: room.turnNow > 0; enabled: !room.sounding; opacity: enabled ? 1 : 0.5; text: room.t("7.test.again"); onClicked: room.play() }
        Pieces.Button { text: room.result ? room.t("m.close") : room.t("m.stop"); onClicked: room.stop() }
      }
    }
  }
}
