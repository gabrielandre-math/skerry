import QtQuick
import Quickshell
import Quickshell.Io
import "Kit"
import "caps.js" as Caps

// One keyboard, whole: its light and what each key does. What it cannot do is not here.
Column {
  id: panel
  property var device: ({ id: "", name: "" })
  property var t: function(k) { return k }
  property bool lit: true
  // How it is drawn, as the helper says: its keys, their letters, and who told.
  property var shape: null
  signal touched()
  signal reshaped(string size, string kind)
  spacing: 6
  readonly property bool colorful: device.color === true
  readonly property int layers: device.layers || 0
  readonly property var tabs: (device.light ? [["light", t("tab.light")]] : []).concat(layers ? [["keys", t("tab.keys")]] : [])
  property string tab: "light"
  Component.onCompleted: { if (!tabs.length) tab = ""; else if (!device.light) tab = "keys"; if (tabs.length) fill() }

  // ---- asking
  property string wrong: ""
  property var line: []
  function helper(words, done) { line = line.concat([[words, done]]); step() }
  function step() { if (work.running || !line.length) return; work.done = line[0][1]; work.command = [Quickshell.env("HOME") + "/.local/share/skerry/skerry-core", "lights"].concat(line[0][0]); line = line.slice(1); work.running = true }
  Process {
    id: work
    property var done: null
    stdout: StdioCollector { onStreamFinished: { var r = null; try { r = JSON.parse(text) } catch (e) {} panel.wrong = !r || r.error ? panel.t("failed") : ""; if (r && !r.error) work.done(r) } }
    onExited: Qt.callLater(panel.step)
  }

  // ---- reading, only what is being looked at
  property var light: null
  property var board: null
  property string sheet: "0"
  function fill() {
    if (!light) readLight()
    if (tab === "keys" && !board) readKeys()
  }
  onTabChanged: { chosen = -1; fill() }
  onSheetChanged: { board = null; chosen = -1; readKeys() }
  function readLight() {
    if (device.light) helper(["light", device.id], function(r) { panel.light = panel.plain(r) })
  }
  function readKeys() {
    if (layers) helper(["keys", device.id, sheet], function(r) { panel.board = r.keys.map(function(k, i) { return Object.assign({ at: i, code: k.base[0] === "key" && k.base[1].length === 1 ? k.base[1][0] : 0 }, k) }) })
  }

  // ---- the light, in the same words for every keyboard: mode, bright and speed from 0 to 1, color
  readonly property var effects: [[0, "off", 0, false, 0, 0], [1, "steady", 0, true, 0, 1], [2, "animated", 1, true, 0, 4]]
  function plain(r) { return { mode: r.mode, bright: r.bright / 255, speed: r.speed / 255, color: Qt.hsva(r.hue / 256, r.full / 255, 1, 1), group: r.group } }
  // Put out on the keyboard itself, which the button of all the lights knows nothing of.
  readonly property bool dim: !!light && (light.mode === 0 || light.bright === 0)
  readonly property var effect: Caps.effect(effects, light ? Math.min(light.mode, 2) : 0)
  function shine(what) { light = Object.assign({}, light, what); sending.restart() }
  // One write for each choice, and not one for each step of the way: it may be going to the permanent memory.
  Timer { id: sending; interval: 650; onTriggered: panel.send() }
  function send() {
    var l = light
    helper(["light", device.id, JSON.stringify({ mode: l.mode, bright: Math.round(l.bright * 255), speed: Math.round(l.speed * 255), hue: Math.round(Math.max(0, l.color.hsvHue) * 255), full: Math.round(l.color.hsvSaturation * 255) })], function() { panel.touched() })
  }

  // ---- the keys
  property int chosen: -1
  readonly property var caps: board || (shape ? shape.keys.map(function(k, i) { return Object.assign({ at: i }, k) }) : Caps.drawing(false))
  readonly property var letters: shape ? shape.letters : ({})
  function capOf(at) { return caps.find(function(k) { return k.at === at }) || null }
  function does(at) { return board && board[at] ? board[at].does : null }
  function keyName(c, brief) {
    if (letters[c]) return letters[c][0]
    if (brief && Caps.short_[c] !== undefined) return Caps.short_[c]
    return Caps.named[c] || (c === 44 || c >= 79 && c <= 82 || c >= 224 && c <= 231 ? t("k." + c) : "0x" + c.toString(16))
  }
  function say(a, brief) {
    if (!a) return ""
    if (a[0] === "key") return a[1].map(function(c) { return panel.keyName(c, brief) || panel.t("k.44") }).join(brief ? "+" : " + ")
    if (brief && (a[0] === "macro" || a[0] === "fn")) return t("short." + a[0]).replace("%1", a[0] === "macro" ? a[1] + 1 : a[1])
    if (brief && (a[0] === "off" || a[0] === "clear" || a[0] === "other")) return t(a[0] === "other" ? "short.other" : "short.off")
    if (a[0] === "macro") return t("does.macro").replace("%1", a[1] + 1)
    if (a[0] === "fn") return t("does.fn").replace("%1", a[1])
    if (a[0] === "off") return t("does.off")
    if (a[0] === "clear") return t("kind.clear")
    if (a[0] === "other") return t("does.other").replace("%1", a[1])
    return t((brief ? "short." : "does.") + a[0] + "." + a[1])
  }
  function capName(k) { return k.knob ? "" : k.fn ? "Fn" : k.code ? keyName(k.code, true) : k.base ? say(k.base, true) : "" }
  function capHigh(k) { var l = letters[k.code]; return l && l.length > 1 ? l[1] : "" }
  readonly property bool above: sheet !== "0"
  function capOther(k) {
    if (tab !== "keys") return ""
    var a = does(k.at)
    return !a || !above || a[0] === "off" || a[0] === "clear" ? "" : say(a, true)
  }
  property bool writing: false
  function put(a) {
    var at = chosen, k = board[at]; writing = true
    helper(["key", device.id, sheet, String(k.row), String(k.column), JSON.stringify(a)], function() { panel.writing = false; panel.board = panel.board.map(function(o) { return o.at === at ? Object.assign({}, o, { does: a }) : o }) })
  }
  onWrongChanged: if (wrong) writing = false

  // ==== what is seen
  Item {
    width: parent.width; height: 40
    Label { x: 4; height: parent.height; width: parent.width - pages.width - 20; font.weight: Font.DemiBold; text: panel.device.name || panel.t("own") }
    Segments { id: pages; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; visible: panel.tabs.length > 1; size: 12; pad: panel.width < 560 ? 14 : 24; options: panel.tabs; value: panel.tab; onChosen: function(to) { panel.tab = to } }
  }
  Keyboard {
    id: drawn
    width: parent.width
    keys: panel.caps
    name: panel.capName; high: panel.capHigh; marked: checking.item && checking.item.asking ? Caps.aim(panel.caps, checking.item.now) : -1; other: panel.capOther
    picks: panel.tab === "keys" && !!panel.board; chosen: panel.chosen; onPicked: function(at) { if (panel.board[at].row !== undefined) panel.chosen = panel.chosen === at ? -1 : at }
    shape: panel.light ? panel.effect[5] : 0
    one: panel.light ? panel.light.color : Look.accent
    strength: panel.light && panel.lit ? panel.light.bright * (panel.tab === "light" ? 1 : 0.55) : 0
    pace: 0.4 + 1.2 * (panel.light ? panel.light.speed : 0.5)
  }
  Item {
    width: parent.width; height: word.text ? 26 : 2
    Pieces.Plain {
      id: word
      x: 4; height: parent.height; width: parent.width - 8; color: panel.wrong ? Look.warn : Look.dim
      text: {
        if (panel.wrong) return panel.wrong
        var all = []
        if (panel.shape) all.push(panel.t("keys.count").replace("%1", panel.shape.count), panel.t("size." + panel.shape.size + ".long"), panel.t("kind." + panel.shape.kind), panel.t("from." + panel.shape.from))
        return all.join(", ")
      }
    }
  }

  component Board: Rectangle {
    default property alias body: inside.data
    property real room: 0
    width: parent ? parent.width : 0; height: inside.height + 12 + room; radius: 12; color: Look.fill
    Column { id: inside; x: 16; y: 6 + parent.room / 2; width: parent.width - 32 }
  }

  // ---- which one it is, where it did not say
  Board {
    visible: !!panel.shape && (panel.shape.from === "guess" || panel.shape.from === "person"); room: 16
    Loader {
      id: checking
      active: parent.parent.visible; width: parent.width
      sourceComponent: KeyboardCheck { t: panel.t; own: panel.device.own === true; size: panel.shape ? panel.shape.size : ""; kind: panel.shape ? panel.shape.kind : ""; onFound: function(size, kind) { panel.reshaped(size, kind) } }
    }
  }

  // ---- light
  Board {
    visible: panel.tab === "light" && !!panel.light
    Item {
      width: parent.width; height: modes.height + 24
      Flow {
        id: modes
        y: 12; width: parent.width; spacing: 6
        Repeater {
          model: panel.effects.length
          Press {
            id: mode
            required property int index
            readonly property var what: panel.effects[index] || [0, "off"]
            readonly property bool on: panel.effect[0] === what[0]
            width: called.implicitWidth + 22; height: 30; radius: 9; base: on ? Look.accent : Look.fill; hover: on ? Look.accent : Look.fillHover
            onClicked: if (!on) panel.shine({ mode: what[0], bright: panel.light.bright > 0 ? panel.light.bright : 0.75 })
            Label { id: called; anchors.centerIn: parent; font.pixelSize: 12; color: mode.on ? Look.accentText : Look.text; text: panel.t("fx." + mode.what[1]) }
          }
        }
      }
    }
    Entry {
      visible: panel.effect[0] === 2; title: panel.t("fx.number"); note: panel.t("fx.number.note")
      Row {
        spacing: 4
        component Nudge: Press { property string sign: ""; width: 32; height: 32; radius: 9; base: Look.fillHover; Label { anchors.centerIn: parent; text: parent.parent.sign } }
        Nudge { sign: "−"; onClicked: panel.shine({ mode: Math.max(2, panel.light.mode - 1) }) }
        Label { width: 34; height: 32; horizontalAlignment: Text.AlignHCenter; font.features: ({ tnum: 1 }); text: panel.light ? panel.light.mode : "" }
        Nudge { sign: "+"; onClicked: panel.shine({ mode: Math.min(60, panel.light.mode + 1) }) }
      }
    }
    Entry { visible: panel.effect[0] !== 0; title: panel.t("bright"); Slide { width: Math.min(260, panel.width * 0.42); height: 34; live: false; value: panel.light ? panel.light.bright : 0; onMoved: function(to) { panel.shine({ bright: Math.max(0.04, to) }) } } }
    Entry { visible: panel.effect[2] > 0; title: panel.t("speed"); Slide { width: Math.min(260, panel.width * 0.42); height: 34; live: false; value: panel.light ? panel.light.speed : 0; onMoved: function(to) { panel.shine({ speed: to }) } } }
    Entry { visible: panel.colorful && panel.effect[3]; title: panel.t("color"); Hue { room: panel.width - 32; value: panel.light ? panel.light.color : Look.accent; onChosen: function(to) { panel.shine({ color: to }) } } }
  }
  Pieces.Plain { visible: panel.tab === "light" && !!panel.light && (!panel.lit || panel.dim); width: parent.width; leftPadding: 4; topPadding: 4; wrapMode: Text.Wrap; text: panel.t(!panel.lit ? "unlit" : "dim") }

  // ---- keys
  Item {
    visible: panel.tab === "keys"; width: parent.width; height: 40
    Segments { anchors.verticalCenter: parent.verticalCenter; size: 12; options: Caps.run(0, Math.max(0, panel.layers - 1)).map(function(n) { return [String(n), n ? panel.t("layer").replace("%1", n) : panel.t("layer.base")] }); value: panel.sheet; onChosen: function(to) { panel.sheet = to } }
    Pieces.Plain { anchors.right: parent.right; height: parent.height; text: panel.board || panel.wrong ? "" : panel.t("reading") }
  }
  Board {
    visible: panel.tab === "keys" && !!panel.board
    room: 16
    Pieces.Plain { visible: panel.chosen < 0; width: parent.width; height: 34; text: panel.t("pick") }
    Loader {
      active: panel.chosen >= 0; visible: active; width: parent.width
      sourceComponent: KeyboardKey {
        t: panel.t; say: function(a) { return panel.say(a) }
        readonly property var cap: panel.capOf(panel.chosen)
        title: (panel.above ? panel.t("layer").replace("%1", panel.sheet) + ", " : "") + (cap ? cap.knob ? panel.t("knob") : cap.fn ? "Fn" : cap.code ? panel.keyName(cap.code) : panel.capName(cap) : "")
        now: panel.does(panel.chosen) || ["off"]
        kinds: panel.layers > 1 ? ["key", "media", "fn", "macro", "clear", "off"] : ["key", "media", "macro", "off"]
        layers: panel.layers; saving: panel.writing; wrong: panel.wrong
        onWanted: function(a) { panel.put(a) }
      }
    }
  }
}
