import QtQuick
import Quickshell
import Quickshell.Io
import "Kit"

// Asking in words. What comes back is only an offer: each thing that would change, what was held back, and a way to
// listen to it first.
Item {
  id: wish
  property var care: null
  function t(k) { return care.t(k) }
  // The request in hand, and whose sound it was about.
  property string ticket: ""
  property string key: ""
  property bool nobody: false
  property bool tried: false
  readonly property var job: ticket ? Services.list.find(function(j) { return j.id === wish.ticket }) || null : null
  readonly property bool going: sending.running || ticket !== "" && (!job || ["queued", "held", "working"].indexOf(job.state) >= 0)
  readonly property var sound: job && job.sound && job.sound.device === care.key ? job.sound : null
  // What would change, one line for each thing. An effect that was not there comes with all its numbers: one line says it.
  readonly property var changes: {
    var rows = [], seen = {}
    ;(sound && sound.changes ? sound.changes : []).forEach(function(c) {
      var p = String(c.at).split("."), fresh = c.from === null || c.from === undefined
      if (p[0] === "eq") { var l = Array.isArray(c.to) ? c.to : []; rows.push({ name: care.t("t.eq"), from: "", to: l.slice(0, 3).map(function(b) { return care.hertz(b.hz) + (b.shape === "notch" ? "" : " " + (b.db > 0 ? "+" : "") + care.num(b.db) + " dB") }).join(", ") + (l.length > 3 ? ", +" + (l.length - 3) : "") || care.t("m.off") }); return }
      if (p[0] === "simple" || !fresh) { rows.push({ name: care.place(c.at), from: care.amount(c.at, c.from), to: care.amount(c.at, c.to) }); return }
      if (seen[p[0]] === undefined) { seen[p[0]] = rows.length; rows.push({ name: care.t("t." + p[0]), from: "", to: care.amount(c.at, c.to), more: 1 }) }
      else if (rows[seen[p[0]]].more < 2) { rows[seen[p[0]]].to += ", " + care.amount(c.at, c.to); rows[seen[p[0]]].more++ }
    })
    return rows
  }
  readonly property bool shown: nobody || !!job && !going && (key === care.key)
  function close() { ticket = ""; nobody = false; tried = false }

  function ask() {
    var words = field.text.trim()
    if (!words || going) return
    close(); key = care.key
    sending.data_ = JSON.stringify({ sound: { device: care.key, kind: care.kind, name: care.seen.name, mode: care.full ? "advanced" : "simple", profile: care.draft } })
    // The file is read at once, and goes away with the command.
    sending.command = ["bash", "-c", "f=$(mktemp) && trap 'rm -f \"$f\"' EXIT && cat > \"$f\" && \"$1\" team ask --kind sound --quiet --facts \"$f\" -- \"$2\"", "ask", care.page.tool, words]
    sending.stdinEnabled = true
    sending.running = true
  }
  Process {
    id: sending
    property string data_: ""
    onStarted: { write(data_); stdinEnabled = false }
    stdout: StdioCollector { id: number }
    onExited: function(code) { if (code === 0) wish.ticket = number.text.trim(); else wish.nobody = true }
  }

  height: 58 + fold.value
  Rectangle { width: parent.width; height: 1; color: Look.line }
  Field {
    id: field
    y: 11; width: parent.width - send.width - 8; height: 36; size: 13
    hint: wish.t(wish.care.way === "in" ? "ai.ask.in" : "ai.ask"); enabled: !wish.going
    onAccepted: wish.ask()
  }
  Pieces.Button {
    id: send
    anchors.right: parent.right; y: 11; height: 36
    opacity: field.text.trim() !== "" || wish.going ? 1 : 0.45
    text: wish.going ? wish.t("m.stop") : wish.t("m.ask")
    onClicked: if (wish.going) { if (wish.ticket !== "") Quickshell.execDetached([wish.care.page.tool, "team", "cancel", wish.ticket]); wish.close() } else wish.ask()
  }
  Spring { id: fold; target: wish.going ? 30 : wish.shown ? said.height + 10 : 0; kind: Pace.unfold; rest: 0.1 }
  Item {
    y: 54; width: parent.width; height: fold.value; clip: true
    Pieces.Plain { visible: wish.going; x: 2; height: 24; text: wish.t("m.thinking"); opacity: pulse.running ? 1 : 0.8; SequentialAnimation on opacity { id: pulse; running: wish.going && wish.visible && Look.prefs.calm !== true; loops: Animation.Infinite; NumberAnimation { to: 0.45; duration: 900; easing.type: Easing.InOutSine } NumberAnimation { to: 1; duration: 900; easing.type: Easing.InOutSine } } }
    Column {
      id: said
      visible: !wish.going; width: parent.width; spacing: 6; opacity: Math.min(1, fold.value / Math.max(1, height))
      Item {
        visible: wish.nobody; width: parent.width; height: 36
        Pieces.Plain { width: parent.width - agents.width - 12; height: parent.height; wrapMode: Text.Wrap; maximumLineCount: 2; text: wish.t("m.nobody") }
        Pieces.Button { id: agents; anchors.right: parent.right; y: 1; text: wish.t("m.agents"); onClicked: wish.care.page.go("agents") }
      }
      Column {
        visible: !!wish.job; width: parent.width; spacing: 4
        Label { width: parent.width; height: 22; font.weight: Font.DemiBold; text: !wish.job ? "" : wish.job.state === "failed" ? wish.t("m.failed") : wish.job.title || "" }
        Label { visible: text !== ""; width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 6; font.pixelSize: 12; color: Look.dim; lineHeight: 1.15; text: wish.job && wish.job.state !== "failed" ? wish.job.did || wish.job.cause || "" : "" }
        Repeater {
          model: wish.changes
          Item {
            id: change
            required property var modelData
            width: said.width; height: 26
            Label { width: parent.width - shift.width - 12; height: parent.height; font.pixelSize: 12; text: change.modelData.name }
            Row {
              id: shift
              anchors.right: parent.right; height: parent.height; spacing: 8
              Label { height: parent.height; font.pixelSize: 12; font.features: ({ tnum: 1 }); color: Look.dim; visible: text !== ""; text: change.modelData.from }
              Glyph { height: parent.height; width: 12; font.pixelSize: 12; color: Look.dim; text: "󰁔"; visible: change.modelData.from !== "" }
              Label { height: parent.height; font.pixelSize: 12; font.features: ({ tnum: 1 }); text: change.modelData.to }
            }
          }
        }
        Repeater { model: wish.sound && wish.sound.cuts ? wish.sound.cuts : []; Pieces.Plain { required property var modelData; visible: text !== ""; width: said.width; bottomPadding: 4; wrapMode: Text.Wrap; text: wish.care.cut(modelData) } }
      }
      Row {
        spacing: 6; visible: !!wish.job
        Press {
          visible: !!wish.sound && !!wish.sound.profile; width: listen.implicitWidth + 30; height: 32; radius: 10; base: Look.accent; hover: Qt.lighter(Look.accent, 1.1)
          onClicked: { if (wish.tried) { if (wish.care.trying) wish.care.keep(); return } wish.tried = true; wish.care.listen(Object.assign({ scene: "", raw: wish.care.draft.raw || [] }, wish.sound.profile), 30) }
          Label { id: listen; anchors.centerIn: parent; text: wish.t(wish.tried ? "ai.keep" : "ai.try"); font.pixelSize: 12; font.weight: Font.DemiBold; color: Look.accentText }
        }
        Pieces.Button { height: 32; text: wish.t(wish.tried ? "ai.back" : "m.close"); onClicked: if (wish.tried) { if (wish.care.trying) wish.care.undo() } else wish.close() }
        Pieces.Plain { visible: wish.tried && wish.care.trying; height: 32; leftPadding: 6; font.features: ({ tnum: 1 }); text: wish.t("ai.left").replace("%1", wish.care.remains) }
      }
    }
  }
  // Kept or gone back, there is nothing more to offer.
  Connections { target: wish.care; function onTryingChanged() { if (!wish.care.trying && wish.tried) ending.restart() } }
  Timer { id: ending; interval: 400; onTriggered: if (wish.tried && !wish.care.trying) { wish.close(); field.text = "" } }
}
