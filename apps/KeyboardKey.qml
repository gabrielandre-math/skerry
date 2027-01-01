import QtQuick
import "Kit"
import "caps.js" as Caps

// What one key does: seen, changed and put back as it came.
Column {
  id: editor
  property var t: function(k) { return k }
  property var say: function(a) { return "" }
  property string title: ""
  property var now: ["off"]
  // What this keyboard can put on a key.
  property var kinds: ["key", "media", "off"]
  property int layers: 0
  property bool saving: false
  property string wrong: ""
  signal wanted(var action)
  // The button that asked says what became of it.
  property bool mine: false
  onSavingChanged: if (!saving && mine) { mine = false; Qt.callLater(function() { if (editor.wrong) put.fail(); else put.done() }) }
  spacing: 14

  property string kind: "key"
  property var made: ["off"]
  function start() { hearing = false; made = now; kind = kinds.indexOf(now[0]) >= 0 ? now[0] : now[0] === "off" ? "off" : "key" }
  onNowChanged: start()
  onTitleChanged: start()
  Component.onCompleted: start()
  function turn(to) { hearing = false; kind = to; made = to === now[0] ? now : to === "key" ? ["key", []] : to === "macro" ? ["macro", 0, 0] : to === "off" || to === "clear" ? [to] : ["", -1] }
  readonly property var codes: made[0] === "key" ? made[1] : []
  readonly property bool ready: made[0] !== "" && !(made[0] === "key" && !made[1].length) && String(made) !== String(now)
  function press(code) {
    var has = codes.indexOf(code) >= 0, all = has ? codes.filter(function(c) { return c !== code }) : codes.concat([code])
    // One plain key at a time takes the place of the one before; the ones that are held add up.
    if (!has && code < 224 && codes.filter(function(c) { return c < 224 }).length) all = all.filter(function(c) { return c >= 224 || c === code })
    made = ["key", Caps.combined(all)]
  }

  // ---- listening to the real keyboard
  property bool hearing: false
  property var held: []
  property var heard: []
  function listen() { hearing = !hearing; held = []; heard = []; if (hearing) ear.forceActiveFocus() }
  Item {
    id: ear
    Keys.onShortcutOverride: function(e) { if (editor.hearing) e.accepted = true }
    Keys.onPressed: function(e) { if (!editor.hearing) return; e.accepted = true; var c = Caps.typed(e.nativeScanCode); if (!c || e.isAutoRepeat || editor.held.indexOf(c) >= 0) return; editor.held = editor.held.concat([c]); editor.heard = Caps.combined(editor.heard.concat([c])); editor.made = ["key", editor.heard] }
    Keys.onReleased: function(e) { if (!editor.hearing || e.isAutoRepeat) return; e.accepted = true; var c = Caps.typed(e.nativeScanCode); editor.held = editor.held.filter(function(h) { return h !== c }); if (!editor.held.length && editor.heard.length) editor.hearing = false }
    onActiveFocusChanged: if (!activeFocus) editor.hearing = false
  }

  Item {
    width: parent.width; height: 38
    Column {
      anchors.verticalCenter: parent.verticalCenter; width: parent.width - acts.width - 16; spacing: 2
      Label { width: parent.width; font.weight: Font.DemiBold; text: editor.title }
      Pieces.Plain { width: parent.width; color: editor.wrong ? Look.warn : Look.dim; text: editor.wrong || (editor.saving ? editor.t("saving") : editor.say(editor.now)) }
    }
    Row {
      id: acts
      anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; spacing: 6
      Act { id: put; strong: true; visible: editor.ready || told !== ""; enabled: editor.ready && !editor.saving; opacity: 1; pad: 30; height: 34; radius: 10; size: 12; weight: Font.Normal; busy: editor.saving; text: editor.t("put"); onClicked: { editor.mine = true; editor.wanted(editor.made) } }
    }
  }
  Segments { size: 12; pad: editor.width < 560 ? 14 : 24; options: editor.kinds.map(function(k) { return [k, editor.t("kind." + k)] }); value: editor.kind; onChosen: function(to) { editor.turn(to) } }

  component Chips: Flow {
    id: chips
    property var list: []
    property var on: function(v) { return false }
    property var says: function(v) { return String(v) }
    signal chosen(var v)
    width: parent ? parent.width : 0; spacing: 6
    Repeater {
      model: chips.list.length
      Press {
        id: chip
        required property int index
        readonly property var what: chips.list[index]
        readonly property bool lit: chips.on(what)
        width: Math.max(34, word.implicitWidth + 20); height: 30; radius: 9; base: lit ? Look.accent : Look.fill; hover: lit ? Look.accent : Look.fillHover
        onClicked: chips.chosen(what)
        Label { id: word; anchors.centerIn: parent; font.pixelSize: 12; color: chip.lit ? Look.accentText : Look.text; text: chips.says(chip.what) }
      }
    }
  }

  // ---- a key, or up to three together
  Column {
    visible: editor.kind === "key"; width: parent.width; spacing: 12
    Item {
      width: parent.width; height: 34
      Row {
        height: parent.height; spacing: 6
        Label { visible: !editor.codes.length; height: parent.height; color: Look.dim; text: editor.t(editor.hearing ? "hear.now" : "hear.none") }
        Repeater {
          model: editor.codes.length
          Row {
            id: one
            required property int index
            spacing: 6
            Label { visible: one.index > 0; height: 30; color: Look.dim; text: "+" }
            Rectangle { width: Math.max(32, capWord.implicitWidth + 20); height: 30; radius: 8; color: Look.fillHover; Label { id: capWord; anchors.centerIn: parent; text: editor.say(["key", [editor.codes[one.index]]]) } }
          }
        }
      }
      Pieces.Button { anchors.right: parent.right; text: editor.t(editor.hearing ? "hear.stop" : "hear"); base: editor.hearing ? Look.accent : Look.fillHover; hover: base; onClicked: editor.listen() }
    }
    Segments { id: group; property string shown: "letters"; size: 11; pad: editor.width < 620 ? 9 : 20; cell: 26; options: Caps.groups.map(function(g) { return [g[0], editor.t("group." + g[0])] }); value: shown; onChosen: function(to) { shown = to } }
    Chips { list: (Caps.groups.find(function(g) { return g[0] === group.shown }) || [0, []])[1]; on: function(c) { return editor.codes.indexOf(c) >= 0 } says: function(c) { return editor.say(["key", [c]]) } onChosen: function(c) { editor.press(c) } }
  }
  Chips { visible: editor.kind === "media"; list: Caps.media; on: function(c) { return editor.made[0] === "media" && editor.made[1] === c } says: function(c) { return editor.say(["media", c]) } onChosen: function(c) { editor.made = ["media", c] } }
  Chips { visible: editor.kind === "fn"; list: Caps.run(1, Math.max(1, editor.layers - 1)); on: function(c) { return editor.made[0] === "fn" && editor.made[1] === c } says: function(c) { return editor.say(["fn", c]) } onChosen: function(c) { editor.made = ["fn", c] } }
  Column {
    visible: editor.kind === "macro"; width: parent.width; spacing: 12
    Chips { list: Caps.run(0, 15); on: function(c) { return editor.made[0] === "macro" && editor.made[1] === c } says: function(c) { return String(c + 1) } onChosen: function(c) { editor.made = ["macro", c, editor.made[0] === "macro" ? editor.made[2] : 0] } }
    Segments { size: 12; options: [[0, editor.t("macro.times")], [2, editor.t("macro.while")], [1, editor.t("macro.toggle")]]; value: editor.made[0] === "macro" ? editor.made[2] : -1; onChosen: function(to) { editor.made = ["macro", editor.made[0] === "macro" ? editor.made[1] : 0, to] } }
  }
  Pieces.Plain { visible: editor.kind === "off" || editor.kind === "clear"; width: parent.width; wrapMode: Text.Wrap; text: editor.t(editor.kind + ".note") }
}
