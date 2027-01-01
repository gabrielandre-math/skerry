import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons as Commons
import "Kit"

// The screens of this computer: one button brings each of them near the screen of a Mac, by what its panel says of itself,
// and another gives back what it had. What needs an eye, one white beside the other, is a slider.
Column {
  id: page
  spacing: 6
  Words { id: words; directory: Qt.resolvedUrl("i18n") }
  function t(k) { return words.t("s.sc." + k) }
  readonly property string home: Quickshell.env("HOME")
  readonly property string helper: home + "/.local/share/skerry/skerry-core"

  // The wallpaper in use, shown on the small picture of each screen.
  property string wall: ""
  property var facts: null
  readonly property var screens: facts ? facts.screens : []
  readonly property var able: screens.filter(function(s) { return s.hears })
  readonly property bool touched: screens.some(function(s) { return s.done })
  readonly property string mode: Look.prefs.colors || "auto"
  // What the brightest one still gives for long.
  readonly property int most: able.reduce(function(m, s) { return Math.max(m, Math.min(400, Math.floor(s.peak * 0.95))) }, 200)
  readonly property real widest: screens.reduce(function(m, s) { return Math.max(m, page.across(s)) }, 1)
  // It is worked out, not measured: a number to the unit would say more than is known.
  function near(n) { return Math.round(n / 5) * 5 }
  function across(s) { return s.inches * s.wide / Math.hypot(s.wide, s.tall) }

  Process {
    id: seeing
    running: true
    command: [page.helper, "screens", "list"]
    stdout: StdioCollector { onStreamFinished: { try { page.facts = JSON.parse(text) } catch (e) {} } }
  }
  // A monitor may be plugged in, or changed by its own buttons, while this is open.
  Timer { interval: 20000; repeat: true; running: !page.busy && !page.Window.window?.minimized; onTriggered: seeing.running = true }

  // ---- calibrating. The monitor answers faster than an eye reads: each thing it says waits for its turn.
  property var steps: ({})
  property var said: []
  property bool busy: false
  property bool back: false
  function calibrate() {
    if (busy) return
    if (mode !== "auto") { Look.choose("colorsWere", mode); Look.choose("colors", "auto") }
    steps = {}; said = []; back = false; busy = true; working.command = [helper, "screens", "calibrate"]; working.running = true
  }
  function giveBack() {
    if (busy) return
    var were = Look.prefs.colorsWere
    if (were) { Look.choose("colors", were); Look.choose("colorsWere", ""); Quickshell.execDetached([home + "/.local/bin/skerry", "colors", were]) }
    steps = {}; said = []; back = true; busy = true; working.command = [helper, "screens", "undo"]; working.running = true
  }
  Process {
    id: working
    property int left: 0
    stdout: SplitParser { onRead: function(l) { try { page.said = page.said.concat([JSON.parse(l)]) } catch (e) {} } }
    onExited: function(code) { left = code; if (page.back) page.said = []; if (!page.said.length) page.over() }
  }
  Timer {
    interval: Pace.ms(170); repeat: true; running: page.said.length > 0
    onTriggered: {
      var s = page.said[0]
      page.said = page.said.slice(1)
      if (s.screen) { var all = Object.assign({}, page.steps), one = Object.assign({}, all[s.screen]); one[s.step] = s; all[s.screen] = one; page.steps = all }
      if (!page.said.length && !working.running) page.over()
    }
  }
  function over() { busy = false; var b = back ? undo : go; if (working.left) b.fail(t("none")); else b.done(t("done")); again.restart() }
  Timer { id: again; interval: 500; onTriggered: seeing.running = true }

  // ---- one change after the other: a monitor takes its time
  property var queue: []
  function tell(args) { steps = {}; queue = queue.filter(function(q) { return q[0] !== args[0] || q.length > 2 && q[1] !== args[1] }).concat([args]); next() }
  function next() { if (telling.running || !queue.length) return; telling.command = [helper, "screens"].concat(queue[0]); queue = queue.slice(1); telling.running = true }
  Process { id: telling; onExited: { if (page.queue.length) Qt.callLater(page.next); else seeing.running = true } }

  component Board: Rectangle {
    default property alias body: inside.data
    width: parent ? parent.width : 0; height: inside.height + 8; radius: 12; color: Look.fill
    Column { id: inside; x: 16; y: 4; width: parent.width - 32 }
  }

  Board {
    Entry {
      first: true; title: page.t("near")
      note: !page.facts ? "" : !page.facts.tool ? page.t("tool") : page.screens.length ? page.t("near.note") : page.t("only.far")
      warns: !!page.facts && !page.facts.tool
      Row {
        spacing: 8
        Act { id: undo; visible: page.touched || page.back && page.busy; text: page.t("back"); busy: page.busy && page.back; enabled: !page.busy || page.back; onClicked: page.giveBack() }
        Act { id: go; strong: true; text: page.t("go"); busy: page.busy && !page.back; enabled: page.screens.length > 0 && !(page.busy && page.back); onClicked: page.calibrate() }
      }
    }
    Entry {
      visible: !!page.facts && page.facts.tint
      title: page.t("tint"); note: page.t("tint.note"); warns: true
      Act { text: page.t("tint.off"); onClicked: { Quickshell.execDetached(["omarchy", "toggle", "nightlight"]); again.restart() } }
    }
    Entry {
      visible: page.able.length > 0
      title: page.t(page.able.length > 1 ? "light.all" : "light"); note: page.able.length > 1 ? page.t("light.note") : ""
      Row {
        spacing: 12
        Slide {
          id: lamp
          function at(v) { return (v - 60) / (page.most - 60) }
          function of(v) { return Math.round((60 + v * (page.most - 60)) / 5) * 5 }
          width: 230; height: 34; live: false; wheels: false; value: at(page.facts ? page.facts.light : 190); mark: at(190); markName: "Mac"
          onMoved: function(to) { page.tell(["light", String(of(to))]) }
        }
        Item { width: 70; height: 24; Roll { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; weight: Font.Normal; text: lamp.of(lamp.held) + " cd/m²" } }
      }
    }
    Entry {
      title: words.t("s.colors"); note: page.t("colors." + page.mode)
      Segments {
        options: [["auto", page.t("o.auto")], ["exact", page.t("o.exact")], ["monitor", page.t("o.monitor")]]; value: page.mode
        onChosen: function(to) { Look.choose("colors", to); Quickshell.execDetached([page.home + "/.local/bin/skerry", "colors", to]) }
      }
    }
  }

  Repeater {
    model: page.screens.length
    Rectangle {
      id: one
      required property int index
      readonly property var s: page.screens[index] || ({ inches: 1, wide: 1, tall: 1 })
      readonly property var step: page.steps[s.id] || ({})
      readonly property bool going: page.busy && !page.back && !step.done
      readonly property bool slim: width < 520
      width: page.width; height: Math.max(panel.height, side.height) + (eye.visible ? eye.height + 10 : 0) + 32; radius: 12; color: Look.fill; clip: true

      // The screen, as large beside the others as it is on the table.
      Item {
        id: panel
        x: 16; y: 16; width: one.slim ? 120 : 184; height: one.slim ? 84 : 116
        readonly property real scale1: width / page.widest
        Rectangle {
          id: glass
          anchors.horizontalCenter: parent.horizontalCenter
          y: (panel.height - height) / 2; width: Math.max(64, page.across(one.s) * panel.scale1); height: Math.min(panel.height, width * one.s.tall / one.s.wide)
          radius: 7; color: Qt.alpha(Look.text, 0.05); border.width: 1.5; border.color: one.going ? Look.accent : Look.line; clip: true
          Behavior on border.color { ColorAnimation { duration: Pace.fade } }
          RoundImage { anchors.fill: parent; anchors.margins: 1.5; radius: 5.5; pixels: 420; melts: true; source: page.wall ? Commons.Util.fileUrl(page.wall) : "" }
          // The light that goes over it while it is being read.
          Rectangle {
            id: sweep
            visible: one.going && !Commons.Style.reduceMotion
            width: glass.width * 0.4; height: glass.height
            gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: "transparent" } GradientStop { position: 0.5; color: Qt.alpha("#ffffff", 0.42) } GradientStop { position: 1; color: "transparent" } }
            NumberAnimation on x { running: sweep.visible; from: -sweep.width; to: glass.width; duration: 900; loops: Animation.Infinite; easing.type: Easing.InOutSine }
          }
        }
      }

      Column {
        id: side
        x: panel.x + panel.width + 20; y: 14; width: parent.width - x - 16
        Label { width: parent.width; text: one.s.inside && !(one.s.name && one.s.name !== one.s.port) ? page.t("own") : one.s.name || ""; font.weight: Font.DemiBold }
        Pieces.Plain { width: parent.width; wrapMode: Text.Wrap; text: page.t(one.s.said ? "is" : "is.about").arg(one.s.inches).arg(page.near(one.s.peak)).arg(one.s.covers) }
        Item { width: 1; height: 8 }
        Repeater {
          model: one.s.hears ? ["colour", "light", "white", "contrast"] : ["colour"]
          Item {
            id: fact
            required property string modelData
            readonly property var now: one.step[modelData] || null
            readonly property string value: {
              if (modelData === "colour") return page.t(Look.level === "low" ? "c.low" : "c." + page.mode)
              if (modelData === "light") return page.near(now && page.busy ? now.to : one.s.light) + " cd/m²"
              if (modelData === "contrast") return (now && page.busy ? now.to : one.s.contrast) + "%"
              return page.t(one.s.preset === 5 || now && !now.fixed && now.ok ? "w.six" : "w.own")
            }
            // Something that was asked of it and did not stay.
            readonly property bool bad: !!now && now.ok === false
            width: side.width; height: 24
            Label { height: parent.height; text: page.t("r." + fact.modelData); font.pixelSize: 12; color: Look.dim }
            Row {
              anchors.right: parent.right; height: parent.height; spacing: 8
              Pieces.Plain { visible: !!fact.now && fact.now.from !== undefined && fact.now.from !== fact.now.to && fact.modelData !== "white"; height: parent.height; verticalAlignment: Text.AlignVCenter; text: visible ? page.t("was").arg(fact.modelData === "light" ? page.near(fact.now.from) : fact.now.from + "%") : "" }
              Roll { anchors.verticalCenter: parent.verticalCenter; weight: Font.Normal; text: fact.value }
              // Each one is ticked when its turn comes.
              Item {
                width: page.busy && !page.back || fact.now ? 14 : 0; height: parent.height
                Glyph { anchors.centerIn: parent; text: fact.bad ? "󰅖" : "󰄬"; font.pixelSize: 13; color: fact.bad ? Look.warn : Look.accent; scale: tick.value; opacity: Math.min(1, tick.value) }
                Spring { id: tick; target: fact.now ? 1 : 0; kind: Pace.pop }
              }
            }
          }
        }
        Pieces.Plain { visible: text !== ""; width: parent.width; topPadding: 4; wrapMode: Text.Wrap; text: one.s.inside ? page.t("inside") : one.s.hears === false ? page.t("deaf") : one.s.lit ? "" : page.t("off") }
      }

      // Only an eye can tell the white of one from the white of the other.
      Item {
        id: eye
        visible: one.s.white !== null && one.s.white !== undefined
        x: 16; y: Math.max(panel.height, side.height) + 26; width: parent.width - 32; height: Math.max(44, hint.height + 14)
        Rectangle { width: parent.width; height: 1; color: Look.line }
        Column {
          id: hint
          y: 8; width: parent.width - 262
          Label { text: page.t("eye"); font.pixelSize: 12 }
          Pieces.Plain { width: parent.width; wrapMode: Text.Wrap; text: page.t(page.able.length > 1 ? "eye.two" : "eye.one") }
        }
        Row {
          anchors.right: parent.right; y: 10; spacing: 8
          Pieces.Plain { height: 30; verticalAlignment: Text.AlignVCenter; text: page.t("warm") }
          Slide {
            width: 150; height: 30; live: false; wheels: false; value: ((one.s.white || 0) + 20) / 40; mark: 0.5
            onMoved: function(to) { page.tell(["white", one.s.id, String(Math.round(to * 40 - 20))]) }
          }
          Pieces.Plain { height: 30; verticalAlignment: Text.AlignVCenter; text: page.t("cold") }
        }
      }
    }
  }
  // The screen of another computer, which shows this one: its colours are not decided here.
  Board { visible: !!page.facts && page.facts.far > 0 && page.screens.length > 0; Entry { first: true; title: page.t("far"); note: page.t("far.note") } }
}
