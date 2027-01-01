import QtQuick
import Quickshell
import Quickshell.Io
import "Kit"

// How a device sounds: places to start from, a few controls in whole steps, and every number for who asks. What is heard
// is always what is drawn, and everything can be taken back.
Rectangle {
  id: care
  property var page: null
  property var motor: null
  property string side: "out"
  function t(k) { return page.t(k) }

  // ---- whose sound it is
  // With the 7.1 in use, what can be treated is the device it plays on.
  function usable(way) {
    var e = way === "out" ? page.out : page.mic
    if (e && e.name === "skerry.seven" && motor.surround) e = page.outs.find(function(o) { return o.key + ":out" === motor.surround.to }) || null
    return e && motor.device(e.key + ":" + way) ? e : null
  }
  readonly property var ends: motor.now ? ["out", "in"].filter(function(w) { return !!care.usable(w) }) : []
  readonly property string way: ends.indexOf(side) >= 0 ? side : ends[0] || ""
  readonly property var end: way ? usable(way) : null
  readonly property string key: end ? end.key + ":" + way : ""
  readonly property string kind: page.kindOf(end)
  readonly property bool worn: way === "out" && ["headphones", "headset"].indexOf(kind) >= 0
  readonly property var seen: key ? motor.device(key) : null
  readonly property string book: key + (worn ? "+" : "")
  readonly property var things: motor.things[book] || null
  onBookChanged: { motor.learn(key, worn); adopt() }
  readonly property var controls: things ? things.simple : []
  readonly property var effects: {
    var order = ["highpass", "noise", "hum", "expander", "deesser", "compressor", "loudness", "crossfeed", "stereo", "gain", "limiter"], n = seen ? seen.channels : 2
    return (things ? things.advanced : []).filter(function(a) { return a.type !== "eq" && (!a.channels || a.channels === n) }).sort(function(a, b) { var x = order.indexOf(a.type), y = order.indexOf(b.type); return (x < 0 ? 99 : x) - (y < 0 ? 99 : y) })
  }
  readonly property var tones: { var e = (things ? things.advanced : []).find(function(a) { return a.type === "eq" }); return e || { many: 0, fields: [] } }
  function toneField(id) { return tones.fields.find(function(f) { return f.id === id }) || { min: 1, max: 2, start: 1, step: 1 } }

  // ---- what is being set. It follows the engine, except while a hand is on it.
  property var draft: ({ simple: {}, settings: [] })
  property var check: null
  property bool held: false
  property bool sent: false
  readonly property bool full: Look.prefs.soundFull === true
  readonly property bool treated: !!seen && !!seen.profile
  readonly property bool plain: !!seen && seen.using === "original"
  readonly property int remains: seen ? Math.max(0, seen.trial - motor.gone) : 0
  readonly property bool trying: !!seen && seen.using === "trial" && !held && !settling
  // The short while in which what was let go of is being kept.
  property bool settling: false
  function blank() { return { device: key, kind: kind, scene: "", simple: {}, settings: [], raw: [], note: "" } }
  onSeenChanged: adopt()
  function adopt() {
    if (held || motor.busy || !key) return
    settling = false
    var p = seen && seen.profile ? Object.assign(blank(), JSON.parse(JSON.stringify(seen.profile)), { kind: kind }) : blank()
    if (JSON.stringify(p) !== JSON.stringify(draft) || !check) { draft = p; weigh() }
    if (chosen >= bands.length) chosen = -1
  }
  function weigh() { sums.ask("check", draft, function(r) { if (r.profile.device === care.key) care.check = r }) }
  SoundMath { id: sums; tool: care.page.tool }

  // One change. `soft` is what can be sent while it is dragged; the rest dips for a moment and only goes when let go of.
  function edit(change, soft) {
    var d = JSON.parse(JSON.stringify(draft))
    change(d); d.scene = ""; d.note = ""
    held = true; sent = soft === true
    draft = d; weigh()
    if (sent) motor.push(key, ["apply", "-", "--back", "120"], JSON.stringify(d), true)
  }
  function release() {
    if (!held) return
    held = false; settling = true
    if (sent) motor.push(key, ["keep", key]); else motor.push(key, ["apply", "-"], JSON.stringify(draft))
  }
  function setting(type) { return draft.settings.find(function(s) { return s.type === type }) || null }
  function put(d, type, to) {
    var at = d.settings.findIndex(function(s) { return s.type === type })
    if (at < 0) { if (to) d.settings.push(to) } else if (to) d.settings[at] = to; else d.settings.splice(at, 1)
  }
  function listen(p, seconds) { held = false; settling = false; draft = Object.assign(blank(), p, { kind: kind }); weigh(); motor.push(key, ["apply", "-", "--back", String(seconds)], JSON.stringify(draft)) }
  function scene(s) {
    if (s.scene !== "flat") return listen({ scene: s.scene, simple: s.simple, settings: s.settings, raw: draft.raw || [] }, 30)
    if (!treated) return
    // Something tried over nothing has nothing to be taken off: to end the trial is enough.
    motor.push(key, ["take", key], "", false, function(r) { if (!r.ok) motor.push(key, ["undo", key]) })
  }
  function undo() { motor.push(key, ["undo", key]) }
  function keep() { settling = true; motor.push(key, ["keep", key]) }

  // ---- numbers and names
  function num(v, most) { var s = Number(Math.abs(v)).toLocaleString(Qt.locale(page.formats), "f", most === undefined ? 1 : most); if (most !== 0) s = s.replace(/([.,]\d*?)0+$/, "$1").replace(/[.,]$/, ""); return (v < 0 && Number(v.toFixed(most === undefined ? 1 : most)) !== 0 ? "−" : "") + s }
  function hertz(v) { return v < 1000 ? num(v, 0) + " Hz" : num(v / 1000, v < 10000 ? 2 : 1) + " kHz" }
  function measure(type, f, v) {
    if (f.unit === "Hz") return hertz(v)
    if (f.id === "ratio") return num(v) + " : 1"
    if (type === "stereo" && f.id === "balance") return v === 0 ? t("center") : t(v < 0 ? "more.left" : "more.right").replace("%1", num(Math.abs(v)) + " dB")
    if (type === "stereo" && f.id === "width" && v === 0) return t("d.mono")
    return num(v, f.id === "q" ? 2 : 1) + (f.unit === "%" ? "%" : f.unit ? " " + f.unit : "")
  }
  function step(c, v) {
    if (v === 0) return c.min < 0 ? "0" : t("m.off")
    if (c.min < 0) return (v > 0 ? "+" : "−") + Math.abs(v)
    return c.max === 3 ? t("r." + ["light", "medium", "strong"][v - 1]) : String(v)
  }
  // "eq.0.db" or "simple.bass", as the engine calls a place.
  function place(at) {
    var p = String(at).split("."), s = way
    if (p[0] === "simple") return t("k." + s + "." + p[1])
    if (p[0] === "eq") return p[2] ? t("f." + p[2]) : t("t.eq")
    return p[1] && page.has("f." + p[1]) && p[0] !== "gain" ? t("t." + p[0]) + ", " + t("f." + p[1]).toLowerCase() : page.has("t." + p[0]) ? t("t." + p[0]) : p[0]
  }
  function amount(at, v) {
    var p = String(at).split("."), c, f
    if (v === null || v === undefined) v = 0
    if (typeof v === "string") return page.has("r." + v) ? t("r." + v) : v
    if (typeof v !== "number") return t("m.changed")
    if (p[0] === "simple") { c = controls.find(function(x) { return x.id === p[1] }); return c ? step(c, v) : num(v) }
    if (p[0] === "eq") f = toneField(p[2])
    else { c = (things ? things.advanced : []).find(function(a) { return a.type === p[0] }); f = c ? c.fields.find(function(x) { return x.id === p[1] }) : null }
    return f ? measure(p[0], f, v) : num(v)
  }
  function cut(c) { var k = "w." + c.code; return page.has(k) ? t(k).replace("%1", place(c.at || "")).replace("%2", amount(c.at || "", c.to)) : "" }
  readonly property var soft: ["bass", "warmth", "voice", "air", "clarity", "soft", "level"]

  // ---- the strengths in numbers, learned the first time the advanced mode is opened
  property var numbers: ({})
  property string learned: ""
  onFullChanged: count()
  onThingsChanged: count()
  function count() {
    if (!full || !things || learned === book) return
    learned = book
    var all = {}, from = ({ compressor: "even", noise: "clean", deesser: "hiss", crossfeed: "room" }), names = ["light", "medium", "strong"], mine = book
    var go = function(i) {
      if (i > 2 || care.book !== mine) { care.numbers = all; return }
      var s = {}; things.simple.forEach(function(c) { if (["even", "clean", "hiss", "room"].indexOf(c.id) >= 0) s[c.id] = i + 1 })
      measures.ask("open", Object.assign(blank(), { simple: s }), function(r) {
        r.profile.settings.forEach(function(x) { if (from[x.type]) { all[x.type] = all[x.type] || {}; all[x.type][names[i]] = x } })
        Qt.callLater(go, i + 1)
      })
    }
    go(0)
  }
  SoundMath { id: measures; tool: care.page.tool }

  // ---- the bands
  property int chosen: -1
  readonly property var bands: { var e = setting("eq"); return e ? e.bands : [] }
  function band(i, to, soft) { edit(function(d) { Object.assign(d.settings.find(function(s) { return s.type === "eq" }).bands[i], to) }, soft !== false) }
  function addBand(hz, db) {
    if (bands.length >= tones.many) return
    var n = bands.length
    edit(function(d) { var e = d.settings.find(function(s) { return s.type === "eq" }); if (!e) { e = { type: "eq", bands: [] }; d.settings.push(e) } e.bands.push({ shape: "peak", hz: Math.round(hz), db: Math.round(db * 10) / 10, q: 1 }) }, true)
    chosen = n; release()
  }
  function dropBand(i) { chosen = -1; edit(function(d) { var e = d.settings.find(function(s) { return s.type === "eq" }); e.bands.splice(i, 1); if (!e.bands.length) care.put(d, "eq", null) }, true); release() }

  // ---- the shape of it
  readonly property var line: check && check.curve && !plain ? check.curve.map(function(p) { return [p[0], p[1] - (care.way === "out" ? care.check.before : Math.min(0, care.check.before))] }) : []
  readonly property string worry: {
    if (!motor.now) return motor.fault === "no-pipewire" ? t("e.no-pipewire") : ""
    if (!motor.ready) return t("w.old-pipewire")
    return motor.fault !== "" && motor.fault !== "no-trial" && (motor.whose === key || motor.fault === "no-pipewire") ? t(page.has("e." + motor.fault) ? "e." + motor.fault : "e.any") : ""
  }
  readonly property bool can: motor.ready && ends.length > 0
  readonly property bool slim: width < 560

  visible: motor.now !== null && (ends.length > 0) || worry !== ""
  width: parent ? parent.width : 0; radius: 12; color: Look.fill; clip: true
  height: can ? all.height + 16 : 52

  Label { visible: !care.can; x: 16; width: parent.width - 32 - (retry.visible ? retry.width + 12 : 0); height: 52; text: care.worry; wrapMode: Text.Wrap; maximumLineCount: 2; font.pixelSize: 12; color: Look.dim }
  Pieces.Button { id: retry; visible: !care.can && care.motor.fault === "no-pipewire"; anchors.right: parent.right; anchors.rightMargin: 10; y: 9; text: care.t("m.again"); onClicked: care.motor.read() }

  Column {
    id: all
    visible: care.can
    x: 16; width: parent.width - 32

    // ---- which one, and how much of it
    Item {
      width: parent.width; height: 54
      Segments {
        visible: care.ends.length > 1; y: 10; size: 12; pad: 24; cell: 28
        options: care.ends.map(function(w) { var k = care.page.kindOf(care.usable(w)); return [w, care.t(w === "in" ? "kind.mic" : "kind." + (k === "other" ? "speaker" : k))] })
        value: care.way; onChosen: function(to) { care.release(); care.chosen = -1; care.side = to }
      }
      Label { visible: care.ends.length === 1; height: parent.height; width: parent.width * 0.5; text: care.end ? care.end.title : ""; font.weight: Font.DemiBold }
      Segments {
        anchors.right: parent.right; y: 10; size: 12; pad: 24; cell: 28
        options: [[false, care.t("k.mode.simple")], [true, care.t("k.mode.advanced")]]; value: care.full
        onChosen: function(to) { care.release(); Look.choose("soundFull", to) }
      }
    }

    // ---- the line
    SoundCurve {
      id: plot
      width: parent.width; height: tall.value
      line: care.line; lit: care.treated && !care.plain; live: care.held; open: care.full
      bands: care.bands; chosen: care.chosen
      most: care.toneField("db").max; least: care.toneField("db").min
      names: care.full ? [[50, "50"], [100, "100 Hz"], [200, "200"], [500, "500"], [1000, "1 kHz"], [2000, "2"], [5000, "5"], [10000, "10 kHz"]] : care.way === "in" ? [[170, care.t("k.in.warmth")], [3800, care.t("k.in.clarity")], [10000, care.t("k.in.air")]] : [[60, care.t("k.out.bass")], [250, care.t("k.out.warmth")], [2500, care.t("k.out.voice")], [10000, care.t("k.out.air")]]
      say: function(hz, db) { return care.hertz(hz) + (db === null ? "" : ", " + (db > 0 ? "+" : "") + care.num(db) + " dB") }
      onMoved: function(at, hz, db) { care.band(at, { hz: Math.round(hz), db: Math.round(db * 10) / 10 }) }
      onDropped: care.release()
      onAdded: function(hz, db) { care.addBand(hz, db) }
      onRemoved: function(at) { care.dropBand(at) }
      onPicked: function(at) { care.chosen = at }
      Spring { id: tall; target: care.full ? 216 : 112; kind: Pace.unfold; rest: 0.1 }
    }

    // ---- the band in hand
    Item {
      width: parent.width; height: hand.value; clip: true; visible: care.full
      Spring { id: hand; target: !care.full ? 0 : care.chosen >= 0 ? tool.height + 12 : 40; kind: Pace.unfold; rest: 0.1 }
      Item {
        width: parent.width; height: 40; visible: opacity > 0.01; opacity: care.chosen < 0 ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Pace.fade } }
        Pieces.Plain { width: parent.width - more.width - 12; height: parent.height; text: care.bands.length >= care.tones.many ? care.t("w.bands") : care.t("m.double") }
        Pieces.Button { id: more; anchors.right: parent.right; y: 5; height: 30; enabled: care.bands.length < care.tones.many; opacity: enabled ? 1 : 0.4; text: care.t("m.band"); onClicked: care.addBand([250, 1000, 3000, 80, 6000, 500, 12000, 150][care.bands.length % 8], 0) }
      }
      Column {
        id: tool
        // What it was stays drawn while the strip closes.
        readonly property var band: care.bands[care.chosen] || last
        property var last: ({ shape: "peak", hz: 1000, db: 0, q: 1 })
        onBandChanged: last = band
        width: parent.width; y: 6; spacing: 4; visible: opacity > 0.01; opacity: care.chosen >= 0 ? 1 : 0; enabled: care.chosen >= 0; Behavior on opacity { NumberAnimation { duration: Pace.fade } }
        Item {
          width: parent.width; height: 34
          Segments { size: 12; pad: care.slim ? 12 : 20; cell: 26; options: (care.toneField("shape").pick || []).map(function(s) { return [s, care.t("f.shape." + s)] }); value: tool.band.shape || "peak"; onChosen: function(to) { care.band(care.chosen, { shape: to }); care.release() } }
          Pieces.Button { anchors.right: parent.right; y: 1; height: 30; text: care.t("m.drop"); onClicked: care.dropBand(care.chosen) }
        }
        Row {
          width: parent.width; spacing: 24
          component Fine: Item {
            id: fine
            required property string field
            readonly property var f: care.toneField(field)
            readonly property real now: tool.band[field] !== undefined ? tool.band[field] : f.start
            // Q is wide on the left and doubles by the same way everywhere.
            readonly property bool log: field !== "db"
            function share(v) { return log ? Math.log(v / f.min) / Math.log(f.max / f.min) : (v - f.min) / (f.max - f.min) }
            function back(s) { var v = log ? f.min * Math.pow(f.max / f.min, s) : f.min + (f.max - f.min) * s; return Number((Math.round(v / f.step) * f.step).toFixed(2)) }
            width: (parent.width - 48) / 3; height: 46; enabled: field !== "db" || tool.band.shape !== "notch"; opacity: enabled ? 1 : 0.4
            Pieces.Plain { width: parent.width - 70; height: 16; text: care.t("f." + fine.field) }
            Label { anchors.right: parent.right; width: 70; height: 16; horizontalAlignment: Text.AlignRight; font.pixelSize: 11; font.features: ({ tnum: 1 }); text: care.measure("eq", fine.f, fine.back(way.held)) }
            Slide { id: way; y: 14; width: parent.width; height: 30; wheels: false; value: fine.share(fine.now); onMoved: function(to) { var o = {}; o[fine.field] = fine.back(to); care.band(care.chosen, o) } onDraggingChanged: if (!dragging) care.release() }
          }
          Fine { field: "hz" }
          Fine { field: "db" }
          Fine { field: "q" }
        }
      }
    }

    // ---- what it is now, and the ways back
    Item {
      width: parent.width; height: ground.value; clip: true
      Spring { id: ground; target: care.treated || care.worry !== "" || care.seen && care.seen.undo > 0 ? 46 : 10; kind: Pace.unfold; rest: 0.1 }
      Row {
        id: backs
        height: 46; spacing: 8; visible: !care.trying
        Segments { visible: care.treated; anchors.verticalCenter: parent.verticalCenter; size: 12; pad: 20; cell: 26; options: [[true, care.t("m.before")], [false, care.t("m.after")]]; value: care.plain; onChosen: function(to) { care.release(); care.motor.push(care.key, ["swap", care.key, to ? "original" : "profile"]) } }
        Pieces.Button { visible: !!care.seen && care.seen.undo > 0; anchors.verticalCenter: parent.verticalCenter; height: 32; text: care.t("m.undo"); onClicked: care.undo() }
      }
      // What was taken off to fit, or how much softer it got. One thing at a time, the most important first.
      Row {
        id: says
        anchors.right: parent.right; height: 46; spacing: 8; visible: !care.trying
        readonly property var node: care.way === "out" && care.end ? care.page.nodeOf(care.end.under || care.end.name) : null
        readonly property real loud: node ? care.page.volume(node) : 0
        readonly property real less: care.check && care.treated && !care.plain && !care.held && care.way === "out" ? -care.check.louder : 0
        // The scale of the volume is the cube root of how loud it is.
        readonly property real to: Math.min(1, loud * Math.pow(10, less / 60))
        readonly property var cuts: care.check && care.treated ? care.check.cuts : []
        readonly property bool up: care.worry === "" && !cuts.length && less >= 2 && loud > 0.02 && loud < 0.97 && raised !== care.key + Math.round(less)
        property string raised: ""
        Label {
          anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, all.width - backs.width - (raise.visible ? raise.width + 8 : 0) - 20); font.pixelSize: 11; wrapMode: Text.Wrap; maximumLineCount: 2; lineHeight: 1.05; horizontalAlignment: Text.AlignRight
          color: care.worry !== "" ? Look.warn : Look.dim
          text: care.worry !== "" ? care.worry : says.cuts.length ? care.cut(says.cuts[0]) : says.up ? care.t("w.louder").replace("%1", care.num(says.less)) : ""
        }
        Pieces.Button { id: raise; visible: says.up; anchors.verticalCenter: parent.verticalCenter; height: 32; text: care.t("m.raise"); onClicked: { care.page.setVolume(says.node, says.to); says.raised = care.key + Math.round(says.less) } }
      }
      // Something to listen to before it stays.
      Item {
        width: parent.width; height: 46; visible: opacity > 0.01; opacity: care.trying ? 1 : 0; enabled: care.trying; Behavior on opacity { NumberAnimation { duration: Pace.fade } }
        Label { id: name; height: parent.height; width: Math.min(implicitWidth, parent.width - choose.width - back.width - 24); font.pixelSize: 12; text: care.t("m.trying").replace("%1", care.draft.scene && care.page.has("c." + care.draft.scene) ? care.t("c." + care.draft.scene) : care.t("m.this")) }
        Pieces.Plain { id: back; visible: parent.width > name.width + choose.width + width + 24; x: name.width + 10; height: parent.height; font.features: ({ tnum: 1 }); text: care.t("ai.left").replace("%1", care.remains) }
        Row {
          id: choose
          anchors.right: parent.right; height: parent.height; spacing: 6
          Pieces.Button { anchors.verticalCenter: parent.verticalCenter; height: 32; text: care.t("ai.back"); onClicked: care.undo() }
          Act { strong: true; anchors.verticalCenter: parent.verticalCenter; pad: 30; height: 32; radius: 10; size: 12; weight: Font.DemiBold; text: care.t("ai.keep"); onClicked: care.keep() }
        }
      }
    }

    // ---- places to start from
    Flow {
      width: parent.width; spacing: 6; bottomPadding: 8
      Repeater {
        model: care.things ? care.things.scenes : []
        Pieces.Pick { required property var modelData; height: 34; text: care.t("c." + modelData.scene); on: modelData.scene === "flat" ? !care.treated : care.treated && care.draft.scene === modelData.scene; onClicked: care.scene(modelData) }
      }
    }

    // What the one in use does, in words, and the other thing that changes what is heard here.
    Said {
      readonly property bool own: care.treated && !care.named
      text: !care.treated ? care.t("c.flat.h") : own ? care.t("c.own").replace("%1", care.mine) : care.t("c." + care.draft.scene + ".h")
    }
    Said { visible: care.way === "out" && care.around; text: care.t("c.around") }

    // ---- the two modes, each at its own height
    Item {
      width: parent.width; height: room.value; clip: true
      Spring { id: room; target: care.full ? whole.height : few.height; kind: Pace.unfold; rest: 0.1 }
      Column {
        id: few
        width: parent.width; visible: opacity > 0.01; opacity: care.full ? 0 : 1; enabled: !care.full; Behavior on opacity { NumberAnimation { duration: Pace.fade } }
        Grid {
          id: steps
          width: parent.width; columns: care.slim ? 1 : 2; columnSpacing: 32; rowSpacing: 8; topPadding: 4; bottomPadding: 6
          // While the original is heard, nothing of this is.
          opacity: care.plain ? 0.5 : 1; Behavior on opacity { NumberAnimation { duration: Pace.fade } }
          Repeater {
            model: care.controls
            SoundStep {
              required property var modelData
              width: (steps.width - (steps.columns - 1) * 32) / steps.columns
              title: care.t("k." + care.way + "." + modelData.id); note: care.t("k." + care.way + "." + modelData.id + ".h")
              from: modelData.min; to: modelData.max; value: care.draft.simple[modelData.id] || 0
              say: function(v) { return care.step(modelData, v) }
              onMoved: function(to) { care.edit(function(d) { if (to === 0) delete d.simple[modelData.id]; else d.simple[modelData.id] = to }, care.soft.indexOf(modelData.id) >= 0) }
              onDropped: care.release()
            }
          }
        }
        Said { visible: care.twice; text: care.t("w.double-noise") }
        Said { visible: care.draft.settings.length > 0 && !care.draft.scene; text: care.t("m.under"); act: care.t("m.see"); onClicked: Look.choose("soundFull", true) }
      }
      Column {
        id: whole
        width: parent.width; visible: opacity > 0.01; opacity: care.full ? 1 : 0; enabled: care.full; Behavior on opacity { NumberAnimation { duration: Pace.fade } }
        Said {
          visible: Object.keys(care.draft.simple).some(function(k) { return care.draft.simple[k] !== 0 })
          text: care.t("m.over"); act: care.t("m.bring")
          onClicked: sums.ask("open", care.draft, function(r) { care.settling = true; care.draft = Object.assign(care.blank(), r.profile); care.weigh(); care.motor.push(care.key, ["apply", "-"], JSON.stringify(care.draft)) })
        }
        Said { visible: care.twice; text: care.t("w.double-noise") }
        Repeater {
          model: care.effects
          SoundDial {
            required property var modelData
            page: care; spec: modelData; mine: care.setting(modelData.type); numbers: care.numbers[modelData.type] || ({}); press: modelData.type === "compressor" && care.check ? care.check.press : null
            onChanged: function(to) { care.edit(function(d) { care.put(d, modelData.type, to) }, ["gain", "highpass", "hum", "loudness"].indexOf(modelData.type) >= 0) }
            onDropped: care.release()
          }
        }
        // The programs that do their own cleaning can have the microphone as it is.
        Column {
          id: bare
          readonly property var heard: care.way !== "in" ? [] : (care.draft.raw || []).concat(care.motor.now ? care.motor.now.programs.filter(function(p) { return p.role === "capture" && p.device === care.key }).map(function(p) { return p.name }) : []).filter(function(n, i, l) { return n && l.indexOf(n) === i })
          visible: heard.length > 0 && care.treated; width: parent.width
          Rectangle { width: parent.width; height: 1; color: Look.line }
          Label { height: 30; topPadding: 8; text: care.t("m.raw") }
          Pieces.Plain { height: 18; width: parent.width; text: care.t("m.raw.h") }
          Flow {
            width: parent.width; spacing: 6; topPadding: 6; bottomPadding: 12
            Repeater { model: bare.heard; Pieces.Pick { required property string modelData; height: 32; text: modelData; on: (care.draft.raw || []).indexOf(modelData) >= 0; onClicked: { care.edit(function(d) { var l = d.raw || []; d.raw = l.indexOf(modelData) >= 0 ? l.filter(function(n) { return n !== modelData }) : l.concat([modelData]).slice(0, 12) }, false); care.release() } } }
          }
        }
      }
    }

    Said { visible: care.motor.warnings.some(function(w) { return w.code === "other-rules" }); text: care.t("w.other-rules") }
    SoundWish { id: ask; width: parent.width; care: care }
  }
  readonly property bool twice: way === "in" && motor.warnings.some(function(w) { return w.code === "double-noise" && w.key === care.key }) && (!!setting("noise") || (draft.simple.clean || 0) > 0)

  readonly property bool named: !!draft.scene && page.has("c." + draft.scene + ".h")
  // What the person moved, by name and number: what is heard is no longer one of the ready ones.
  readonly property string mine: {
    var out = controls.filter(function(c) { return (care.draft.simple[c.id] || 0) !== 0 }).map(function(c) { return care.t("k." + care.way + "." + c.id) + " " + care.step(c, care.draft.simple[c.id]) })
    var deep = draft.settings.length
    return out.slice(0, 3).join(", ") + (out.length > 3 || deep && out.length ? "…" : deep ? care.t("k.mode.advanced") : "")
  }
  readonly property bool around: !!motor.surround && motor.surround.on && motor.surround.to === key

  // A line of text, and something to do about it.
  component Said: Item {
    id: said
    property string text: ""
    property string act: ""
    signal clicked()
    width: parent ? parent.width : 0; height: said.act ? 40 : Math.max(26, line.implicitHeight + 10)
    Pieces.Plain { id: line; width: parent.width - (said.act ? go.width + 12 : 0); height: parent.height; wrapMode: Text.Wrap; maximumLineCount: 2; text: said.text }
    Pieces.Button { id: go; visible: said.act !== ""; anchors.right: parent.right; y: 4; height: 32; text: said.act; onClicked: said.clicked() }
  }
}
