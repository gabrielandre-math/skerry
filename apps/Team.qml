import QtQuick
import QtQuick.Controls.Basic as C
import Quickshell
import Quickshell.Io
import "Kit"

// Where the agents are given work: what to do, who does it, what each one is at, and what came of it. Under that,
// what the sentinels noticed by themselves.
Item {
  id: page
  required property var app
  property bool on: true
  readonly property string home: Quickshell.env("HOME")
  readonly property string tool: home + "/.local/share/skerry/skerry-core"
  readonly property string kept: home + "/.local/state/skerry/"
  function t(k) { return app.t("eq." + k) }

  property var list: []
  property var seen: []
  property var team: []
  property var open: ({})
  FileView { path: page.kept + "team/list.json"; watchChanges: true; printErrors: false; onFileChanged: reload(); onLoaded: { try { page.list = JSON.parse(text()) } catch (e) {} } }
  FileView { path: page.kept + "sentinel/notices.json"; watchChanges: true; printErrors: false; onFileChanged: reload(); onLoaded: { try { page.seen = JSON.parse(text()) } catch (e) {} } }
  Process {
    id: roll
    running: true; command: [page.tool, "team", "members"]
    stdout: StdioCollector { onStreamFinished: { try { var d = JSON.parse(text); page.team = d.team; if (!d.team.some(function(m) { return m.key === page.to })) page.to = d.duties.ask.who || (d.team[0] || { key: "" }).key } catch (e) {} } }
  }
  onOnChanged: if (on) { roll.running = true; focusing.restart() }
  Timer { id: focusing; interval: 60; onTriggered: if (page.on) ask.input.forceActiveFocus() }
  Component.onCompleted: focusing.restart()

  // ---- what goes with the request
  property string to: ""
  property string words: ""
  property string picture: ""
  property string wanted: ""
  function start(with_) {
    wanted = ""
    if (with_ === "text") { picture = ""; material.reload(); words = material.text().trim() }
    else if (with_ === "screen") cutting.running = true
    else if (with_ === "image") { words = ""; picture = ""; picture = kept + "team/screen.png" }
    else if (with_) { wanted = with_; reach.restart() }
    focusing.restart()
  }
  FileView { id: material; path: page.kept + "team/selection.txt"; printErrors: false; preload: false; blockLoading: true }
  Process { id: cutting; command: [page.tool, "team", "screen"]; stdout: StdioCollector { onStreamFinished: { var p = text.trim(); if (p) { page.words = ""; page.picture = ""; page.picture = p; focusing.restart() } } } }
  Timer { id: reach; interval: 260; onTriggered: { var i = page.list.findIndex(function(j) { return j.id === page.wanted }); if (i >= 0) { page.unfold(page.wanted, true); view.positionViewAtIndex(i, ListView.Beginning) } } }
  function unfold(id, wide) { var o = Object.assign({}, open); o[id] = wide; open = o }

  Process { id: doing; property bool asked: false; onExited: function(code) { page.wrong = code !== 0; if (code === 0 && asked) { ask.text = ""; page.words = ""; page.picture = ""; view.positionViewAtBeginning() } } }
  property bool wrong: false
  function run(args) { if (doing.running) return; wrong = false; doing.asked = args[0] === "ask"; doing.command = [tool, "team"].concat(args); doing.running = true }
  function send(kind, said) {
    var a = ["ask", "--kind", kind]
    if (to) a.push("--to", to)
    if (words) a.push("--text", kept + "team/selection.txt")
    if (picture) a.push("--picture", picture)
    run(a.concat(["--", said]))
  }
  function submit() { var said = ask.text.trim(); if (said || picture) send(picture ? "screen" : words ? "text" : "ask", said) }

  function when(at) {
    var d = new Date(at * 1000), now = new Date(), days = Math.round((new Date(now.getFullYear(), now.getMonth(), now.getDate()) - new Date(d.getFullYear(), d.getMonth(), d.getDate())) / 86400000)
    return (days === 0 ? app.t("cr.today") : days === 1 ? app.t("cr.yesterday") : d.toLocaleDateString(app.loc, Locale.ShortFormat)) + ", " + Qt.formatTime(d, "HH:mm")
  }

  component Plain: Label { font.pixelSize: 11; color: Look.dim }
  component Button: Press {
    id: button
    property string text: ""
    property bool strong: false
    width: word.implicitWidth + 28; height: 34; radius: 10; base: strong ? Look.accent : Look.fillHover; hover: Qt.lighter(strong ? Look.accent : Look.fillHover, 1.15); opacity: enabled ? 1 : 0.5
    Label { id: word; anchors.centerIn: parent; text: button.text; font.pixelSize: 12; color: button.strong ? Look.accentText : Look.text }
  }
  component Chip: Press {
    id: chip
    property string text: ""
    property bool on: false
    width: name.implicitWidth + 24; height: 30; radius: 9; hover: Look.fillHover; base: on ? Look.fillHover : "transparent"
    Rectangle { anchors.fill: parent; radius: 9; color: "transparent"; border.width: chip.on ? 1.5 : 1; border.color: chip.on ? Look.accent : Look.line }
    Label { id: name; anchors.centerIn: parent; text: chip.text; font.pixelSize: 12; color: chip.on ? Look.text : Look.dim }
  }
  component Said: Column {
    property string title: ""
    property string text: ""
    property bool mono: false
    visible: text !== ""; width: parent.width; spacing: 1
    Plain { visible: parent.title !== ""; text: parent.title }
    Label { width: parent.width; wrapMode: Text.Wrap; text: parent.text; textFormat: Text.PlainText; font.family: parent.mono ? "monospace" : Look.font; font.pixelSize: parent.mono ? 12 : 13 }
  }

  // ---- asking
  Rectangle {
    id: desk
    x: 14; y: 14; width: parent.width - 28; height: form.height + 28; radius: 18; color: Look.fill
    Column {
      id: form
      x: 16; y: 14; width: parent.width - 32; spacing: 10
      // The text or the picture that goes along, in sight before it is sent.
      Item {
        visible: page.words !== "" || page.picture !== ""; width: parent.width; height: page.picture ? 96 : 44
        Image { visible: page.picture !== ""; height: parent.height; width: Math.min(implicitWidth * height / Math.max(1, implicitHeight), parent.width - 60); source: page.picture ? "file://" + page.picture : ""; cache: false; asynchronous: true; sourceSize.height: 320; fillMode: Image.PreserveAspectFit; horizontalAlignment: Image.AlignLeft; smooth: true; mipmap: true }
        Column {
          visible: page.words !== ""; width: parent.width - 50; anchors.verticalCenter: parent.verticalCenter; spacing: 2
          Plain { text: page.t("selected").replace("%1", page.words.length) }
          Label { width: parent.width; elide: Text.ElideRight; maximumLineCount: 1; textFormat: Text.PlainText; text: page.words.replace(/\s+/g, " ") }
        }
        Press { tip: "detach"; anchors.right: parent.right; width: 32; height: 32; radius: 10; onClicked: { page.words = ""; page.picture = "" } Glyph { anchors.centerIn: parent; text: "󰅖"; font.pixelSize: 14; color: Look.dim } }
      }
      Item {
        width: parent.width; height: 40
        Field { id: ask; width: parent.width - go.width - 10; height: 40; size: 14; hint: page.t(page.picture ? "hint.screen" : page.words ? "hint.text" : "hint"); onAccepted: page.submit(); input.Keys.onEscapePressed: function(e) { if (ask.text) ask.text = ""; else if (page.words || page.picture) { page.words = ""; page.picture = "" } else e.accepted = false } }
        Button { id: go; anchors.right: parent.right; height: 40; strong: true; enabled: !doing.running && page.team.length > 0 && (ask.text.trim() !== "" || page.picture !== ""); text: page.t("send"); onClicked: page.submit() }
      }
      Item {
        width: parent.width; height: Math.max(who.height, quick.height)
        Row { id: who; spacing: 6; visible: page.team.length > 0; Repeater { model: page.team; Chip { required property var modelData; text: modelData.name; on: page.to === modelData.key; onClicked: page.to = modelData.key } } }
        Label { visible: !page.team.length && !roll.running; height: 30; font.pixelSize: 12; color: Look.warn; text: page.t("nobody") }
        Row {
          id: quick
          anchors.right: parent.right; spacing: 6
          Repeater { model: page.words ? ["translate", "summarize", "correct", "explain"] : []; Button { required property string modelData; height: 30; text: page.t(modelData); enabled: !doing.running; onClicked: page.send("text", page.t(modelData + ".ask")) } }
          Button { visible: !page.words && !page.picture; height: 30; text: page.t("screen"); onClicked: cutting.running = true }
          Button { visible: !page.words && !page.picture; height: 30; text: page.t("tidy"); enabled: !doing.running && page.team.length > 0; onClicked: page.run(["ask", "--kind", "files", "--to", page.to, "--folder", "downloads", "--title", page.t("tidy"), "--", ""]) }
        }
      }
      Plain { visible: page.wrong; color: Look.warn; text: page.t("wrong") }
    }
  }

  Column {
    visible: !page.list.length && !page.seen.length
    anchors { horizontalCenter: parent.horizontalCenter; top: desk.bottom; topMargin: Math.max(40, (page.height - desk.height - 60) / 2 - 30) }
    spacing: 6
    Label { anchors.horizontalCenter: parent.horizontalCenter; text: page.t("none"); font.pixelSize: 15; font.weight: Font.DemiBold }
    Label { anchors.horizontalCenter: parent.horizontalCenter; text: page.t("none.more"); color: Look.dim }
  }

  // ---- what they were given
  ListView {
    id: view
    Reel { flick: view }
    anchors { left: parent.left; right: parent.right; top: desk.bottom; bottom: parent.bottom; leftMargin: 14; rightMargin: 14; topMargin: 10; bottomMargin: 14 }
    clip: true; spacing: 10; boundsBehavior: Flickable.StopAtBounds; cacheBuffer: 1200
    C.ScrollBar.vertical: Rail {}
    // A number, so that news about one task does not rebuild the others.
    model: page.list.length
    delegate: Rectangle {
      id: row
      required property int index
      readonly property var job: page.list[index] || ({ id: "", state: "" })
      readonly property bool going: job.state === "working"
      readonly property bool waits: job.state === "queued" || job.state === "held"
      readonly property bool over: !going && !waits
      readonly property var files: job.files || []
      readonly property var moves: job.moves || []
      readonly property bool wide: page.open[job.id] === true
      readonly property string more: job.details || ""
      readonly property string step: job.command && !job.applied && job.state !== "undone" ? job.command : ""
      // Short answers are shown whole.
      readonly property bool folds: more.length > 420 || files.length > 0 || moves.length > 0 || (job.ran || []).length > 0
      width: view.width; height: words.height + 28; radius: 18; color: Look.fill
      Column {
        id: words
        x: 16; y: 14; width: parent.width - 32; spacing: 10
        Item {
          width: parent.width; height: Math.max(what.height, acts.height)
          Column {
            id: what
            width: parent.width - acts.width - 14; spacing: 4
            Label { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; text: row.job.title || row.job.ask || page.t("kind." + row.job.kind); font.pixelSize: 14; font.weight: Font.DemiBold }
            Row {
              spacing: 10
              Row {
                visible: row.going; spacing: 4; anchors.verticalCenter: parent.verticalCenter
                Repeater {
                  model: 3
                  Rectangle {
                    id: beat
                    required property int index
                    width: 5; height: 5; radius: 2.5; color: Look.accent; opacity: 0.25
                    SequentialAnimation on opacity {
                      running: row.going && page.on && page.visible; loops: Animation.Infinite
                      PauseAnimation { duration: beat.index * 180 }
                      NumberAnimation { to: 1; duration: 260 }
                      NumberAnimation { to: 0.25; duration: 420 }
                      PauseAnimation { duration: (2 - beat.index) * 180 + 200 }
                    }
                  }
                }
              }
              Label { id: how; font.pixelSize: 12; color: row.job.state === "fixed" || row.job.state === "plan" ? Look.accent : row.job.state === "failed" ? Look.warn : Look.dim; text: page.t(row.going ? "step." + (row.job.step || "read") : "is." + row.job.state + (row.job.state === "plan" && !row.moves.length ? ".acts" : row.job.state !== "found" ? "" : !row.job.auto ? ".asked" : ["brief", "news"].indexOf(row.job.kind) >= 0 ? ".told" : "")) }
              Plain { height: how.height; text: (row.job.name || "") + ", " + page.when(row.job.at || 0).toLowerCase() }
              Plain { visible: !!row.job.auto; height: how.height; text: page.t("alone") }
            }
          }
          Row {
            id: acts
            anchors.right: parent.right; spacing: 6
            Button { visible: row.over && row.more !== ""; text: page.t(copied.running ? "copied" : "copy"); onClicked: { Quickshell.clipboardText = row.more; copied.restart() } Timer { id: copied; interval: 1600 } }
            // What waits for a yes in the conversation is answered there.
            Button { visible: row.job.state === "plan" && !row.moves.length && row.job.kind !== "sound"; strong: true; text: page.t("review"); onClicked: Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/skerry-ask"]) }
            Button { visible: row.job.state === "plan" && row.moves.length > 0; strong: true; enabled: !doing.running; text: page.t("move").replace("%1", row.moves.length); onClicked: page.run(["do", row.job.id]) }
            Button { visible: row.job.state === "fixed" && (row.files.length > 0 || (row.job.back || []).length > 0 || (row.job.moved || []).length > 0); enabled: !doing.running; text: app.t("cr.undo"); onClicked: page.run(["undo", row.job.id]) }
            Button { visible: row.job.state === "working" && row.job.kind === "ask" && !(row.job.parts || []).length && row.job.step !== "write"; enabled: !doing.running; text: page.t("now"); onClicked: page.run(["now", row.job.id]) }
            Button { visible: !row.over; enabled: !doing.running; text: page.t("cancel"); onClicked: page.run(["cancel", row.job.id]) }
            Press { tip: "remove"; visible: row.over; width: 34; height: 34; radius: 10; onClicked: page.run(["delete", row.job.id]); Glyph { anchors.centerIn: parent; text: "󰅖"; font.pixelSize: 14; color: Look.dim } }
          }
        }
        Said { visible: text !== "" && row.over; text: row.job.state === "failed" ? page.t("failed.more") : row.job.cause || "" }
        Said { visible: text !== "" && row.over && row.job.state !== "failed"; title: page.t(row.job.state === "undone" ? "tried" : row.job.state === "plan" ? "plan" : "did"); text: row.job.did || "" }
        Said { visible: text !== "" && row.over && row.job.state !== "failed" && !row.folds; text: row.more }
        Press {
          visible: row.over && row.folds; width: more.implicitWidth + 40; height: 26; radius: 8; x: -8; hover: Look.fillHover
          onClicked: page.unfold(row.job.id, !row.wide)
          Label { id: more; x: 8; height: parent.height; font.pixelSize: 12; color: Look.dim; text: page.t(row.wide ? "less" : "more") }
          Glyph { anchors.right: parent.right; anchors.rightMargin: 8; height: parent.height; text: "󰅀"; font.pixelSize: 14; color: Look.dim; rotation: fold.value; Spring { id: fold; target: row.wide ? 180 : 0; kind: Pace.move; rest: 0.5 } }
        }
        Column {
          visible: row.over && row.folds && row.wide; width: parent.width; spacing: 10
          Said { text: row.more }
          Said { title: page.t("ran"); mono: true; text: (row.job.ran || []).join("\n") }
          Said { title: page.t("files"); mono: true; text: row.files.map(function(f) { return f.replace(page.home + "/", "~/") }).join("\n") }
          Said { title: page.t("moves"); mono: true; text: row.moves.slice(0, 60).map(function(m) { return m.from + "  →  " + m.to }).join("\n") + (row.moves.length > 60 ? "\n" + page.t("rest").replace("%1", row.moves.length - 60) : "") }
        }
        // What needs the password of the computer waits for the person, with the command in sight.
        Column {
          visible: row.step !== "" && row.over; width: parent.width; spacing: 8
          Label { width: parent.width; wrapMode: Text.Wrap; text: page.app.t(row.job.can ? "cr.step" : "cr.hand") + (row.job.why ? ". " + row.job.why : "") }
          Rectangle {
            width: parent.width; height: Math.max(order.height + 20, 44); radius: 12; color: Look.fill
            Label { id: order; x: 12; anchors.verticalCenter: parent.verticalCenter; width: parent.width - apply.width - 34; wrapMode: Text.WrapAnywhere; textFormat: Text.PlainText; font.family: "monospace"; font.pixelSize: 12; text: row.step }
            Button { id: apply; anchors.right: parent.right; anchors.rightMargin: 5; anchors.verticalCenter: parent.verticalCenter; enabled: !row.job.can || !doing.running; text: row.job.can ? page.app.t("cr.apply") : page.t(taken.running ? "copied" : "copy"); onClicked: { if (row.job.can) page.run(["apply", row.job.id]); else { Quickshell.clipboardText = row.step; taken.restart() } } Timer { id: taken; interval: 1600 } }
          }
        }
      }
    }
    // ---- what the sentinels noticed
    footer: Column {
      width: view.width; visible: page.seen.length > 0
      Item { width: 1; height: page.list.length ? 16 : 4 }
      Label { x: 4; height: 30; font.pixelSize: 12; color: Look.dim; text: page.t("seen") }
      Rectangle {
        width: parent.width; height: notes.height + 12; radius: 18; color: Look.fill
        Column {
          id: notes
          y: 6; width: parent.width
          Repeater {
            model: Math.min(12, page.seen.length)
            Item {
              id: note
              required property int index
              readonly property var says: page.seen[index] || ({ title: "", body: "", at: 0 })
              width: notes.width; height: 52
              Rectangle { visible: note.index > 0; x: 16; width: parent.width - 32; height: 1; color: Look.line }
              Column {
                x: 16; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 180; spacing: 2
                Label { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; text: note.says.title }
                Plain { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; text: String(note.says.body).replace(/\n/g, ", ") }
              }
              Plain { anchors.right: parent.right; anchors.rightMargin: 16; height: parent.height; text: page.when(note.says.at) }
            }
          }
        }
      }
    }
  }
}
