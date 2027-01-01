import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs.Commons as Commons
import "Kit"

// Sound: the devices in use as objects on a table, the way of the sound between them, and what can be set on each.
// The helper says what the devices are; volumes, sides and levels are live. Nothing here changes the sound by itself.
Column {
  id: page
  spacing: 6

  Words { id: words; directory: Qt.resolvedUrl("i18n") }
  function t(k) { return words.t("s.so." + k) }
  function has(k) { return words.all["s.so." + k] !== undefined }
  readonly property string formats: words.formats.replace("-", "_")
  function go(to) { Quickshell.execDetached(["skerry-settings", to]) }
  readonly property string tool: Quickshell.env("HOME") + "/.local/share/skerry/skerry-core"

  // ---- what there is
  property var facts: null
  property string raw: ""
  function look() { settle.restart() }
  Timer { id: settle; interval: 220; onTriggered: if (reading.running) restart(); else reading.running = true }
  Process { id: reading; running: true; command: [page.tool, "devices"]; stdout: StdioCollector { onStreamFinished: { if (text && text === page.raw) { page.silent = false; return } try { page.facts = JSON.parse(text); page.raw = text; page.silent = false } catch (e) { page.silent = true } } } }
  // The sound service did not answer: it is asked again until it does.
  property bool silent: false
  Timer { interval: 3000; repeat: true; running: page.silent; onTriggered: page.look() }
  readonly property bool bare: silent || !!facts && !outs.length && !ins.length
  readonly property var nodes: Pipewire.nodes ? Pipewire.nodes.values : []
  onNodesChanged: look()
  // The rate and the format only exist once a device is running, which takes a moment.
  Timer { id: later; interval: 1300; onTriggered: page.look() }
  onInIdChanged: later.restart()
  onOutIdChanged: { later.restart(); trying.side = "" }

  readonly property var inNode: Pipewire.defaultAudioSource
  readonly property var outNode: Pipewire.defaultAudioSink
  readonly property string inId: inNode ? inNode.name : ""
  readonly property string outId: outNode ? outNode.name : ""
  function nodeOf(name) { return nodes.find(function(n) { return n && !n.isStream && n.name === name }) || null }
  readonly property var ends: facts ? facts.ends.filter(function(e) {
    var used = e.name === inId || e.name === outId
    // The place the server keeps when there is nothing to play on is not a device.
    return e.name !== "auto_null" && (used || e.there && !/^sink-sunshine-surround/.test(e.name) && !Commons.AudioNodes.platformHides(e.name, page.nodes.map(function(n) { return n ? n.name : "" })))
  }) : []
  readonly property var outs: named(ends.filter(function(e) { return e.way === "out" }).concat((facts ? facts.spare : []).map(function(s) { return Object.assign({ name: "spare:" + s.card + ":" + s.profile, way: "out", sure: true, spare: true }, s) })))
  readonly property var ins: named(ends.filter(function(e) { return e.way === "in" }))
  readonly property var out: outs.find(function(e) { return e.name === page.outId }) || null
  readonly property var mic: ins.find(function(e) { return e.name === page.inId }) || null

  // ---- names and kinds
  function title(e) {
    if (!e) return t("none")
    if (/^sink-sunshine-/.test(e.name)) return t("remote")
    if (e.name === "skerry.seven") return t("7")
    return e.label || (e.port && has("port." + e.port) ? t("port." + e.port) : t("noname." + (["usb", "bluetooth"].indexOf(e.link) >= 0 ? e.link : "any")))
  }
  // Two of the same name are told apart by a number.
  function named(list) {
    var seen = {}
    return list.map(function(e) { var n = title(e); seen[n] = (seen[n] || 0) + 1; return Object.assign({ title: seen[n] > 1 ? n + " " + seen[n] : n }, e) }).sort(function(a, b) { return !!a.spare - !!b.spare || a.title.localeCompare(b.title) })
  }
  // The answer of the person wins, and is kept by the code of the product: the next one of the same model needs no question.
  function answer(e) { var k = Look.prefs.soundKinds || {}; return e && k[e.key] ? k[e.key][e.way] || "" : "" }
  function kindOf(e) { return !e ? "other" : e.name === "skerry.seven" ? "headphones" : answer(e) || e.kind }
  function sure(e) { return !e || e.name === "skerry.seven" || e.sure || answer(e) !== "" }
  function correct(e, kind) {
    var all = Object.assign({}, Look.prefs.soundKinds), own = Object.assign({}, all[e.key]), pair = e.way === "out" ? "in" : "out"
    own[e.way] = kind
    // A headset is one thing with two ends.
    if (kind === "headset") own[pair] = kind; else if (own[pair] === "headset") delete own[pair]
    all[e.key] = own
    Look.choose("soundKinds", all)
  }
  function layout(e) { return e && e.channels && e.channels.length ? e.channels : ["FL", "FR"] }
  function decimal(v) { return Number(v).toLocaleString(Qt.locale(formats), "f", v % 1 ? 1 : 0) }
  function format(n) { return n === 8 ? "7.1" : n === 6 ? "5.1" : n === 4 ? "4.0" : n === 1 ? "1.0" : "2.0" }

  // ---- choosing. Omarchy's own commands also take along what is already playing or recording.
  property string wanted: ""
  function use(e) {
    // Another port of the same card: the card is set to it, and the device that then appears is taken.
    if (e.spare) { wanted = e.label; patience.restart(); Quickshell.execDetached(["wpctl", "set-profile", String(e.card), String(e.profile)]); later.restart(); return }
    var n = nodeOf(e.name)
    if (!n || e.name === (e.way === "out" ? outId : inId)) return
    if (e.way === "out") Pipewire.preferredDefaultAudioSink = n; else Pipewire.preferredDefaultAudioSource = n
    Quickshell.execDetached([e.way === "out" ? "omarchy-audio-output-set-default" : "omarchy-audio-input-set-default", String(n.id), e.name])
  }
  onOutsChanged: if (wanted !== "") { var e = outs.find(function(o) { return !o.spare && o.label === page.wanted }); if (e) { wanted = ""; use(e) } }
  Timer { id: patience; interval: 6000; onTriggered: page.wanted = "" }

  // ---- loudness. What a filter hides keeps its volume in the real device, as with the keys of the keyboard.
  readonly property var loud: out && out.under && nodeOf(out.under) ? nodeOf(out.under) : outNode
  // By what never changes in a node: what is read from one that is followed would otherwise change who is followed.
  readonly property var flows: nodes.filter(function(n) { return n && n.isStream && n.name !== "skerry-sound" && (n.type === PwNodeType.AudioOutStream || n.type === PwNodeType.AudioInStream) })
  PwObjectTracker { objects: [page.inNode, page.outNode, page.loud].concat(page.flows).filter(Boolean) }
  function sides(n) { return n && n.audio ? Array.from(n.audio.volumes) : [] }
  function volume(n) { var v = sides(n); return v.length ? Math.max.apply(null, v) : 0 }
  function muted(n) { return !!n && !!n.audio && n.audio.muted }
  // Both sides go up and down together. At nothing they are the same, so what they were is remembered.
  property var tilts: ({})
  function setVolume(n, to) {
    if (!n || !n.audio) return
    var v = sides(n), top = volume(n), was = tilts[n.name]
    if (top > 0.0001) { was = v.map(function(x) { return x / top }); tilts[n.name] = was }
    n.audio.volumes = v.map(function(x, i) { return Math.max(0, Math.min(1, to)) * (was && was.length === v.length ? was[i] : 1) })
    if (to > 0 && n.audio.muted) n.audio.muted = false
  }
  // -1 is only the left one and 1 only the right one.
  function balance(n) { var v = sides(n), top = volume(n); if (v.length !== 2) return 0; if (top <= 0.0001) { v = tilts[n.name] || [1, 1]; top = 1 } return (v[1] - v[0]) / top }
  function setBalance(n, to) { var top = volume(n); tilts[n.name] = [Math.min(1, 1 - to), Math.min(1, 1 + to)]; n.audio.volumes = tilts[n.name].map(function(x) { return x * top }) }
  function glyph(n) { var v = volume(n); return muted(n) || v < 0.005 ? "󰝟" : v < 0.34 ? "󰕿" : v < 0.67 ? "󰖀" : "󰕾" }

  // ---- the programs, one line for each
  function programs(type) {
    var by = {}, order = []
    flows.forEach(function(n) {
      if (n.type !== type || !n.audio) return
      var p = n.properties || {}, name = String(p["application.name"] || n.description || n.name || ""), key = name.toLowerCase()
      // Meters and the halves of filters are not somebody.
      if (!name || p["stream.monitor"] === "true" || p["stream.capture.sink"] === "true" || p["node.link-group"] || /cava|quickshell|pavucontrol|skerry-test|^peak/i.test(key + " " + n.name)) return
      if (!by[key]) { by[key] = { id: key, name: name, icon: String(p["application.icon-name"] || p["application.process.binary"] || ""), nodes: [] }; order.push(key) }
      by[key].nodes.push(n)
    })
    return order.sort().map(function(k) { return by[k] })
  }
  readonly property var voices: programs(PwNodeType.AudioOutStream)
  readonly property var listeners: programs(PwNodeType.AudioInStream)
  function stream(v) { var ids = v.nodes.map(function(n) { return n.id }); return (facts ? facts.streams : []).find(function(s) { return ids.indexOf(s.id) >= 0 }) || null }
  function send(v, e) {
    v.nodes.forEach(function(n) { Quickshell.execDetached(["pw-metadata", "--", String(n.id), "target.object", e ? e.serial : "-1", "Spa:Id"]) })
    later.restart(); look()
  }
  // The icon of a program, or its initial where it brought none.
  component Face: Item {
    id: face
    property string icon: ""
    property string name: ""
    readonly property var entry: Store.entryFor(icon) || Store.entryFor(name)
    readonly property string file: entry ? Store.iconOf(entry) : !icon ? "" : icon.charAt(0) === "/" ? "file://" + icon : Quickshell.iconPath(icon, true)
    Crisp { anchors.fill: parent; source: face.file }
    Rectangle { visible: face.file === ""; anchors.fill: parent; radius: width * 0.28; color: Look.solid; border.width: 1; border.color: Look.line; Label { anchors.centerIn: parent; text: face.name.charAt(0).toUpperCase(); font.pixelSize: 14; font.weight: Font.DemiBold } }
  }

  // ---- levels: only while this page can be seen
  Seen { id: sight }
  // The table can also be scrolled away.
  readonly property var roll: { var p = parent; while (p && p.contentY === undefined) p = p.parent; return p }
  readonly property bool seen: sight.on && (!roll || roll.contentY < hero.y + hero.size)
  PwNodePeakMonitor { id: ear; node: page.inNode; enabled: page.seen && !!page.inNode && !!page.mic }
  PwNodePeakMonitor { id: song; node: page.outNode; enabled: page.seen && !!page.outNode && !!page.out }
  readonly property real micPeak: seen && mic && !muted(inNode) ? ear.peak : 0
  readonly property real outPeak: seen && out && !muted(loud) ? song.peak * Math.sqrt(Math.min(1, volume(loud))) : 0

  // ---- a sound on one side, when asked for
  Process { id: trying; property string side: ""; onExited: side = "" }
  function hear(side) { trying.running = false; trying.side = side; trying.command = [tool, "devices", "try", outId, side, layout(out).join(",")]; trying.running = true }

  component Panel: Rectangle { width: parent ? parent.width : 0; radius: 12; color: Look.fill }
  component Card: Panel {
    id: card
    property string title: ""
    property string note: ""
    default property alias control: slot.data
    height: note ? 60 : 50
    Label { x: 16; y: card.note ? 11 : 0; height: card.note ? implicitHeight : parent.height; width: parent.width - slot.width - 44; text: card.title }
    Pieces.Plain { visible: card.note !== ""; x: 16; y: 32; width: parent.width - slot.width - 44; text: card.note }
    Item { id: slot; anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; width: childrenRect.width; height: childrenRect.height }
  }
  // Something that opens under its own title.
  component Fold: Column {
    id: fold
    property string title: ""
    property bool open: false
    default property alias body: inside.data
    width: parent ? parent.width : 0
    Press {
      width: parent.width; height: 34; radius: 10; hover: "transparent"
      onClicked: fold.open = !fold.open
      Label { id: word; x: 4; height: parent.height; text: fold.title; font.pixelSize: 12; color: parent.parent.hovered ? Look.text : Look.dim }
      Glyph { x: word.x + word.implicitWidth + 4; width: 16; height: parent.height; text: "󰅀"; font.pixelSize: 14; color: Look.dim; rotation: fold.open ? 180 : 0; Behavior on rotation { NumberAnimation { duration: Pace.still(180); easing.type: Easing.OutCubic } } }
    }
    Item {
      width: parent.width; height: drop.value; clip: true; visible: height > 0.5
      Column { id: inside; width: parent.width; spacing: 6; opacity: Math.min(1, drop.value / Math.max(1, height)) }
      Spring { id: drop; target: fold.open ? inside.height : 0; kind: Pace.unfold; rest: 0.1 }
    }
  }

  // ---- the table
  component Stand: Item {
    id: stand
    property var end: null
    property var node: null
    property bool hears: false
    readonly property real size: hero.size
    readonly property alias reach: figure.reach
    width: hero.column; height: hero.size + 96
    Press {
      id: thing
      anchors.horizontalCenter: parent.horizontalCenter; width: stand.size; height: stand.size; radius: 22; hover: "transparent"; enabled: !!stand.end && stand.end.name !== "skerry.seven"
      onClicked: hero.asking = hero.asking === stand.way ? "" : stand.way
      DevicePicture {
        id: figure
        width: stand.size; height: stand.size; opacity: stand.end ? 1 : 0.35; side: stand.hears ? -1 : 1
        kind: page.kindOf(stand.end); which: stand.end ? stand.end.name : ""; hears: stand.hears
        level: stand.hears ? wave.micLevel : wave.outLevel; turn: page.volume(stand.node); says: page.format(page.layout(stand.end).length)
      }
    }
    readonly property string way: hears ? "in" : "out"
    Label { y: stand.size + 4; width: parent.width; height: 22; horizontalAlignment: Text.AlignHCenter; text: stand.end ? stand.end.title : page.t(stand.hears ? "noin" : "noout"); font.pixelSize: 15; font.weight: Font.DemiBold }
    Press {
      id: what
      visible: !!stand.end
      anchors.horizontalCenter: parent.horizontalCenter; y: stand.size + 27; width: Math.min(parent.width, said.implicitWidth + 32); height: 22; radius: 8
      onClicked: thing.clicked(null); enabled: thing.enabled
      Label { id: said; x: 9; width: parent.width - 30; height: parent.height; font.pixelSize: 12; color: page.sure(stand.end) ? Look.dim : Look.accent; text: page.sure(stand.end) ? page.t("kind." + page.kindOf(stand.end)) : page.kindOf(stand.end) === "other" ? page.t("unknown") : page.t("maybe").replace("%1", page.t("kind." + page.kindOf(stand.end))) }
      Glyph { anchors.right: parent.right; anchors.rightMargin: 5; width: 14; height: parent.height; text: "󰅀"; font.pixelSize: 13; color: said.color; rotation: hero.asking === stand.way ? 180 : 0; Behavior on rotation { NumberAnimation { duration: Pace.still(180); easing.type: Easing.OutCubic } } }
    }
    Item {
      visible: !!stand.end && !!stand.node && !!stand.node.audio
      y: stand.size + 56; width: parent.width; height: 34
      Slide {
        width: parent.width - 46; height: parent.height
        wheels: false
        icon: stand.hears ? page.muted(stand.node) ? "󰍭" : "󰍬" : page.glyph(stand.node)
        value: page.volume(stand.node)
        onMoved: function(to) { page.setVolume(stand.node, to) }
        onIconClicked: stand.node.audio.muted = !stand.node.audio.muted
      }
      Label { anchors.right: parent.right; width: 42; height: parent.height; horizontalAlignment: Text.AlignRight; font.features: ({ tnum: 1 }); color: page.muted(stand.node) ? Look.dim : Look.text; text: page.muted(stand.node) ? page.t("mute") : Math.round(page.volume(stand.node) * 100) + "%" }
    }
  }
  Rectangle {
    visible: page.bare
    width: parent.width; height: 132; radius: 18; color: Look.fill
    Column {
      anchors.centerIn: parent; width: parent.width - 48; spacing: 6
      Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 15; font.weight: Font.DemiBold; text: page.t(page.silent ? "bare.silent" : "bare") }
      Pieces.Plain { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; text: page.t(page.silent ? "bare.silent.h" : "bare.h") }
    }
  }
  Rectangle {
    id: hero
    readonly property real size: Math.round(Math.max(118, Math.min(224, width * 0.3)))
    readonly property real column: Math.min(270, width * 0.4)
    readonly property real inset: Math.max(20, width * 0.05)
    // Whose kind is being asked: "in", "out" or nobody.
    property string asking: ""
    readonly property var asked: asking === "in" ? page.mic : asking === "out" ? page.out : null
    onAskedChanged: if (asked) last = asked
    property var last: null
    visible: !page.bare
    width: parent.width; height: size + 156 + strip.value; radius: 18; clip: true
    opacity: page.facts ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Pace.fade } }
    // The light of the room falls on the table.
    gradient: Gradient {
      GradientStop { position: 0; color: Qt.alpha(Look.text, Look.pale ? 0.02 : 0.045) }
      GradientStop { position: 0.62; color: Qt.alpha(Look.text, Look.pale ? 0.05 : 0.075) }
      GradientStop { position: 1; color: Qt.alpha(Look.text, Look.pale ? 0.075 : 0.1) }
    }
    SoundPath {
      id: wave
      x: hero.inset + hero.column / 2; width: parent.width - x * 2; y: 14 + hero.size * 0.52 - height / 2; height: hero.size * 0.42
      mic: page.micPeak; out: page.outPeak; heard: page.listeners.length > 0; played: page.voices.length > 0
      room: gap.value; lead: hearing.reach + 14; trail: sounding.reach + 14
      visible: page.seen
      Spring { id: gap; target: heads.count ? crowd.width + 22 : 0; kind: Pace.unfold; rest: 0.1 }
    }
    // The programs stand on the way: who listens on the left, who plays on the right.
    Row {
      id: crowd
      readonly property var all: page.listeners.concat(page.voices.filter(function(v) { return !page.listeners.some(function(l) { return l.id === v.id }) }))
      anchors.horizontalCenter: parent.horizontalCenter; y: wave.y + wave.height / 2 - 15; spacing: 8
      Repeater {
        id: heads
        model: Steady { objectProp: "id"; list: crowd.all.slice(0, hero.width > 620 ? 4 : 2).map(function(p) { return { id: p.id, name: p.name, icon: p.icon } }) }
        Item {
          id: head
          required property var modelData
          width: 30; height: 30; scale: 0.6 + 0.4 * land.value; opacity: Math.min(1, land.value * 1.5)
          Spring { id: land; target: 0; kind: Pace.open; Component.onCompleted: target = 1 }
          Face { anchors.fill: parent; icon: head.modelData.icon; name: head.modelData.name }
          HoverHandler { id: over }
          Tip { visible: over.hovered; x: (head.width - width) / 2; y: head.height + 6; text: head.modelData.name }
        }
      }
    }
    Pieces.Plain {
      readonly property var l: page.listeners
      anchors.horizontalCenter: parent.horizontalCenter; y: wave.y + wave.height; width: Math.max(80, hero.width - 2 * (hero.inset + hero.column / 2 + hero.size * 0.42)); wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter; maximumLineCount: 3
      text: !page.mic ? "" : page.muted(page.inNode) ? page.t("hush") : !l.length ? page.t("nobody") : l.length === 1 ? page.t("listens").replace("%1", l[0].name) : page.t("listen").replace("%1", l.slice(0, -1).map(function(p) { return p.name }).join(", ")).replace("%2", l[l.length - 1].name)
    }
    Stand { id: hearing; x: hero.inset; y: 14; hears: true; end: page.mic; node: page.inNode }
    Stand { id: sounding; x: parent.width - hero.inset - width; y: 14; end: page.out; node: page.loud }
    Pieces.Plain { y: hero.size + 122; width: parent.width; height: 20; horizontalAlignment: Text.AlignHCenter; text: page.t("only") }

    // What it is, asked with the drawings themselves.
    Spring { id: strip; target: hero.asking !== "" && hero.asked ? choices.height + 18 : 0; kind: Pace.move; rest: 0.1 }
    Item {
      y: hero.size + 154; width: parent.width; height: strip.value; clip: true; visible: height > 0.5; opacity: Math.min(1, strip.value / Math.max(1, choices.height))
      Column {
        id: choices
        x: 16; width: parent.width - 32; spacing: 8
        Rectangle { width: parent.width; height: 1; color: Look.line }
        Label { x: 2; height: 24; text: hero.last ? page.t("whatis").replace("%1", hero.last.title) : "" }
        Flow {
          id: kinds
          width: parent.width; spacing: 6
          readonly property var list: hero.last && hero.last.way === "in" ? ["mic", "headset", "camera", "laptop", "other"] : ["headphones", "headset", "speaker", "laptop", "monitor", "receiver", "other"]
          readonly property int across: Math.max(3, Math.min(list.length, Math.floor((width + 6) / 92)))
          Repeater {
            model: kinds.list
            Press {
              id: option
              required property string modelData
              readonly property bool on: hero.last && page.kindOf(hero.last) === modelData && page.sure(hero.last)
              width: Math.floor((kinds.width - (kinds.across - 1) * 6) / kinds.across); height: 92; radius: 12; base: on ? Look.fillHover : "transparent"; hover: on ? Look.fillHover : Look.fill
              onClicked: { page.correct(hero.last, modelData); shut.restart() }
              DevicePicture { anchors.horizontalCenter: parent.horizontalCenter; y: 6; width: 60; height: 60; small: true; kind: option.modelData; hears: hero.last && hero.last.way === "in" }
              Label { y: 68; width: parent.width; height: 18; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 11; color: option.on ? Look.text : Look.dim; text: page.t("kind." + option.modelData) }
              Rectangle { visible: option.on; anchors.fill: parent; radius: 12; color: "transparent"; border.width: 1.5; border.color: Look.accent }
            }
          }
        }
      }
      Timer { id: shut; interval: 420; onTriggered: hero.asking = "" }
    }
  }

  // ---- how it sounds. The devices coming and going, and who plays, are heard from Quickshell: nothing here asks by the clock.
  SoundEngine { id: motor; tool: page.tool }
  Timer { id: pulse; interval: 260; running: true; onTriggered: if (motor.busy) restart(); else motor.read() }
  onRawChanged: pulse.restart()
  onFlowsChanged: pulse.restart()
  Pieces.Head { visible: treat.visible; text: page.t("m.head") }
  SoundCare { id: treat; page: page; motor: motor }
  SoundRoom { page: page; motor: motor }

  // ---- the devices to choose from
  component Shelf: Flow {
    id: shelf
    property var list: []
    property string used: ""
    width: parent ? parent.width : 0; spacing: 6
    readonly property int across: Math.max(2, Math.min(Math.max(3, list.length), Math.floor((width + 6) / 146)))
    Repeater {
      model: Steady { objectProp: "name"; list: shelf.list }
      Press {
        id: tile
        required property var modelData
        readonly property bool on: modelData.name === shelf.used
        width: Math.floor((shelf.width - (shelf.across - 1) * 6) / shelf.across); height: 122; radius: 12; base: Look.fill
        onClicked: page.use(modelData)
        DevicePicture { anchors.horizontalCenter: parent.horizontalCenter; y: 6; width: 72; height: 72; small: true; opacity: tile.modelData.spare ? 0.55 : 1; kind: page.kindOf(tile.modelData); hears: tile.modelData.way === "in"; says: page.format(page.layout(tile.modelData).length) }
        Label { x: 10; y: 80; width: parent.width - 20; height: 18; horizontalAlignment: Text.AlignHCenter; text: tile.modelData.title; font.pixelSize: 12; font.weight: tile.on ? Font.DemiBold : Font.Normal }
        Pieces.Plain { x: 10; y: 97; width: parent.width - 20; height: 16; horizontalAlignment: Text.AlignHCenter; text: page.wanted !== "" && page.wanted === tile.modelData.label ? page.t("coming") : tile.modelData.spare ? page.t("spare") : page.linkOf(tile.modelData) }
        Rectangle { anchors.fill: parent; radius: 12; color: "transparent"; border.width: 2; border.color: Look.accent; opacity: tile.on ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Pace.fade } } }
      }
    }
  }
  function linkOf(e) {
    // The 7.1 plays on another device: that one is what it is tied to.
    if (e.name === "skerry.seven") { var o = motor.surround ? outs.find(function(x) { return x.key + ":out" === motor.surround.to }) : null; if (o) return t("m.7.on").replace("%1", o.title) }
    return e.under ? t("filtered") : t("link." + (e.port === "hdmi" ? "hdmi" : e.link))
  }

  Pieces.Head { visible: page.outs.length > 0; text: page.t("hear") }
  Shelf { visible: page.outs.length > 0; list: page.outs; used: page.outId }
  Card {
    visible: !!page.out && page.sides(page.loud).length === 2 && page.layout(page.out).length === 2
    title: page.t("balance"); note: page.t("balance.note")
    Item {
      id: scale
      width: Math.min(260, page.width * 0.42); height: 34
      readonly property real at: page.balance(page.loud)
      property real held: at
      onAtChanged: if (!grab.pressed) held = at
      function name(v) { var n = Math.round(Math.abs(v) * 100); return n === 0 ? page.t("center") : page.t(v < 0 ? "more.left" : "more.right").replace("%1", n + "%") }
      Rectangle {
        id: rail
        y: 9; width: parent.width; height: 5; radius: 2.5; color: Qt.alpha(Look.text, 0.2)
        Rectangle { height: 5; radius: 2.5; x: Math.min(parent.width / 2, parent.width / 2 * (1 + lean.value)); width: Math.abs(parent.width / 2 * lean.value); color: Look.pale ? Look.accent : "#f4f4f6" }
        Rectangle { x: parent.width / 2 - 1; y: -4; width: 2; height: 13; radius: 1; color: Qt.alpha(Look.text, 0.5) }
        Rectangle { width: 24; height: 16; radius: 8; color: "#ffffff"; border.width: Look.pale ? 1 : 0; border.color: Qt.rgba(0, 0, 0, 0.12); y: -5.500; x: (parent.width - width) * (lean.value + 1) / 2 }
      }
      Spring { id: lean; target: scale.held; kind: Pace.swap; rest: 0.0008 }
      Pieces.Plain { y: 19; width: parent.width; height: 15; font.pixelSize: 10; text: page.t("left") }
      Pieces.Plain { y: 19; width: parent.width; height: 15; font.pixelSize: 10; horizontalAlignment: Text.AlignHCenter; text: scale.name(scale.held) }
      Pieces.Plain { y: 19; width: parent.width; height: 15; font.pixelSize: 10; horizontalAlignment: Text.AlignRight; text: page.t("right") }
      MouseArea {
        id: grab
        anchors.fill: parent; cursorShape: Qt.PointingHandCursor; preventStealing: true
        function go(x) { var v = Math.max(-1, Math.min(1, (x - 12) / (width - 24) * 2 - 1)); scale.held = Math.abs(v) < 0.05 ? 0 : v; page.setBalance(page.loud, scale.held) }
        onPressed: function(m) { go(m.x) }
        onPositionChanged: function(m) { if (pressed) go(m.x) }
      }
    }
  }
  Panel {
    id: test
    visible: !!page.out
    readonly property bool wide: page.layout(page.out).length > 2 || width < 480
    height: wide ? tones.height + 70 : 60
    Label { x: 16; y: 11; text: page.t("try") }
    Pieces.Plain { x: 16; y: 32; text: page.t("try.note") }
    readonly property var ways: page.layout(page.out)
    Component {
      id: tone
      Pieces.Button {
        id: one
        required property string modelData
        readonly property bool on: trying.side === modelData
        text: test.ways.length === 2 && modelData === "FL" ? page.t("left") : test.ways.length === 2 && modelData === "FR" ? page.t("right") : page.has("ch." + modelData) ? page.t("ch." + modelData) : page.t("ch.any").replace("%1", modelData.replace(/^AUX/, ""))
        onClicked: page.hear(modelData)
        // How much of the sound is still to come.
        Rectangle { visible: one.on; height: parent.height; radius: 10; color: Qt.alpha(Look.accent, 0.35); NumberAnimation on width { running: one.on; from: 10; to: one.width; duration: 1200 } }
      }
    }
    Row { visible: !test.wide; anchors.right: parent.right; anchors.rightMargin: 12; y: 13; spacing: 6; Repeater { model: test.wide ? [] : test.ways; delegate: tone } }
    Flow { id: tones; visible: test.wide; x: 14; y: 58; width: parent.width - 28; spacing: 6; Repeater { model: test.wide ? test.ways : []; delegate: tone } }
  }

  Pieces.Head { visible: page.ins.length > 0; text: page.t("heard") }
  Shelf { visible: page.ins.length > 0; list: page.ins; used: page.inId }

  // ---- each program
  Pieces.Head { text: page.t("programs") }
  Panel {
    visible: !page.voices.length; height: 50
    Label { x: 16; height: parent.height; width: parent.width - 32; color: Look.dim; text: page.t("programs.none") }
  }
  Repeater {
    model: Steady { objectProp: "id"; list: page.voices.map(function(v) { return { id: v.id, name: v.name, icon: v.icon } }) }
    Panel {
      id: row
      required property var modelData
      readonly property var voice: page.voices.find(function(v) { return v.id === row.modelData.id }) || null
      readonly property var node: voice ? voice.nodes[0] : null
      readonly property var goes: voice ? page.stream(voice) : null
      readonly property var place: goes ? page.outs.find(function(o) { return o.name === row.goes.at }) || null : null
      property bool open: false
      readonly property bool slim: width < 560
      height: (slim ? 88 : 56) + shelf.value; clip: true
      Face { x: 16; y: 14; width: 28; height: 28; icon: row.modelData.icon; name: row.modelData.name }
      Label { x: 56; width: (row.slim ? parent.width - where.width - 76 : parent.width * 0.26); height: 56; text: row.modelData.name }
      Item {
        x: row.slim ? 12 : 56 + row.width * 0.26 + 8; y: row.slim ? 46 : 11; width: (row.slim ? row.width - 12 : where.x) - x - 14; height: 34
        Slide { width: parent.width - 46; height: 34; wheels: false; icon: page.glyph(row.node); value: page.volume(row.node); onMoved: function(to) { row.voice.nodes.forEach(function(n) { page.setVolume(n, to) }) } onIconClicked: { var now = !page.muted(row.node); row.voice.nodes.forEach(function(n) { n.audio.muted = now }) } }
        Label { anchors.right: parent.right; width: 42; height: 34; horizontalAlignment: Text.AlignRight; font.features: ({ tnum: 1 }); color: page.muted(row.node) ? Look.dim : Look.text; text: page.muted(row.node) ? page.t("mute") : Math.round(page.volume(row.node) * 100) + "%" }
      }
      Press {
        id: where
        anchors.right: parent.right; anchors.rightMargin: 12; y: 12; width: Math.min(row.width * 0.3, spot.implicitWidth + 42); height: 32; radius: 10; base: Look.fillHover
        visible: page.outs.length > 0
        onClicked: row.open = !row.open
        Label { id: spot; x: 13; width: parent.width - 38; height: parent.height; font.pixelSize: 12; text: row.goes && row.goes.chosen && row.place ? row.place.title : page.t("auto") }
        Glyph { anchors.right: parent.right; anchors.rightMargin: 8; width: 14; height: parent.height; text: "󰅀"; font.pixelSize: 13; color: Look.dim; rotation: row.open ? 180 : 0; Behavior on rotation { NumberAnimation { duration: Pace.still(180); easing.type: Easing.OutCubic } } }
      }
      Spring { id: shelf; target: row.open ? places.height + 14 : 0; kind: Pace.move; rest: 0.1 }
      Flow {
        id: places
        x: 16; y: (row.slim ? 88 : 56) + 2; width: parent.width - 32; spacing: 8; visible: shelf.value > 1; opacity: Math.min(1, shelf.value / Math.max(1, height))
        Pieces.Pick { text: page.t("auto.long"); on: !row.goes || !row.goes.chosen; onClicked: { page.send(row.voice, null); row.open = false } }
        Repeater { model: page.outs.filter(function(o) { return !o.spare }); Pieces.Pick { required property var modelData; text: modelData.title; on: !!row.goes && row.goes.chosen && row.goes.at === modelData.name; onClicked: { page.send(row.voice, modelData); row.open = false } } }
      }
    }
  }

  // ---- the sounds of the desktop
  Pieces.Head { text: page.t("desk") }
  SoundTones { page: page }

  // ---- for who wants to know
  function detail(e) {
    if (!e) return []
    var l = [[t("d.link"), t("link." + (e.port === "hdmi" ? "hdmi" : e.link))]], real = e.under ? ends.find(function(o) { return o.name === e.under }) : null
    if (real) l.push([t("d.under"), title(real)])
    if (e.link === "inner" && e.chip && e.chip !== e.title) l.push([t("d.chip"), e.chip])
    if (e.maker && e.port !== "hdmi" && e.link !== "inner") l.push([t("d.maker"), e.maker])
    if (e.code) l.push([t("d.code"), e.code])
    if (e.rate || !e.awake) l.push([t("d.rate"), e.rate ? Number(e.rate / 1000).toLocaleString(Qt.locale(words.formats.replace("-", "_")), "f", e.rate % 1000 ? 1 : 0) + " kHz" : t("d.idle")])
    if (e.bits) l.push([t("d.bits"), t("d.bits.n").replace("%1", e.bits)])
    if (e.channels.length) l.push([t("d.channels"), e.channels.length === 1 ? t("d.mono") : e.channels.length + ", " + e.channels.map(function(c) { return has("ch." + c) ? t("ch." + c).toLowerCase() : c }).join(", ")])
    return l
  }
  Fold {
    visible: !!page.mic || !!page.out
    title: page.t("details")
    Panel {
      height: Math.max(one.height, two.height) + 28
      component Sheet: Column {
        id: sheet
        property var end: null
        property string title: ""
        y: 14; width: (parent.width - 48) / 2; spacing: 7
        Label { width: parent.width; text: sheet.end ? sheet.end.title : sheet.title; font.weight: Font.DemiBold }
        Repeater {
          model: page.detail(sheet.end)
          Item {
            required property var modelData
            width: sheet.width; height: Math.max(16, value.implicitHeight)
            Pieces.Plain { id: head; width: 84; height: 16; text: parent.modelData[0] }
            Label { id: value; x: 90; width: parent.width - 90; font.pixelSize: 12; wrapMode: Text.Wrap; maximumLineCount: 4; text: parent.modelData[1] }
          }
        }
      }
      Sheet { id: one; x: 16; end: page.mic; title: page.t("noin") }
      Sheet { id: two; x: parent.width / 2 + 8; end: page.out; title: page.t("noout") }
    }
  }
  Fold {
    visible: !!page.facts && page.facts.away.length > 0
    title: page.t("away").replace("%1", page.facts ? page.facts.away.length : 0)
    Repeater {
      model: page.facts ? page.facts.away : []
      Card {
        id: gone
        required property var modelData
        title: modelData.label || page.t("noname.any"); note: page.t("away." + modelData.why + (modelData.way ? "." + modelData.way : ""))
        Pieces.Button { visible: gone.modelData.why === "off" && gone.modelData.profile !== null; text: page.t("away.on"); onClicked: { Quickshell.execDetached(["wpctl", "set-profile", String(gone.modelData.card), String(gone.modelData.profile)]); later.restart() } }
      }
    }
  }
}
