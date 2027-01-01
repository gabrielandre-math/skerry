import QtQuick
import Quickshell
import Quickshell.Io
import "Kit"
import "caps.js" as Caps

// The lights the computer can reach: one switch for all of them, the light of the assistant on them, what each device can
// do, and the keyboard with everything it lets be changed.
Column {
  id: page
  spacing: 6
  Words { id: words; directory: Qt.resolvedUrl("i18n") }
  function t(k) { return words.t("s.li." + k) }
  readonly property string helper: Quickshell.env("HOME") + "/.local/share/skerry/skerry-core"
  readonly property var conf: Object.assign({ follow: false, out: [], also: [] }, Look.prefs.lights)
  function set(key, value) { var c = Object.assign({}, conf); c[key] = value; Look.choose("lights", c) }

  // ---- what there is. Something may be plugged in while this is open.
  readonly property var facts: Lights.facts
  readonly property var devices: Lights.devices
  readonly property bool lit: Lights.lit
  readonly property var able: Lights.able
  readonly property var boards: devices.filter(function(d) { return d.kind === "keyboard" })
  property string wanted: ""
  // The one with the most to change is the one that is shown first.
  function depth(d) { return d.api || d.layers ? 3 : d.light ? 2 : d.does !== "nothing" ? 1 : 0 }
  readonly property var board: boards.find(function(d) { return d.id === wanted }) || boards.reduce(function(m, d) { return !m || page.depth(d) > page.depth(m) ? d : m }, null)

  // ---- how each keyboard looks, asked once for each
  property var shapes: ({})
  property var asked: []
  readonly property string known: boards.map(function(d) { return d.id + (d.why === "access" ? "!" : "") }).join(" ")
  onKnownChanged: boards.forEach(function(d) { page.draw(d.id) })
  function draw(id) { var s = (conf.shapes || {})[id] || []; asked = asked.concat([[id].concat(s)]); next() }
  function next() { if (drawing.running || !asked.length) return; drawing.id = asked[0][0]; drawing.command = [helper, "lights", "drawing"].concat(asked[0]); asked = asked.slice(1); drawing.running = true }
  Process {
    id: drawing
    property string id: ""
    stdout: StdioCollector { onStreamFinished: { try { var d = JSON.parse(text); if (d.keys) { var all = Object.assign({}, page.shapes); all[drawing.id] = d; page.shapes = all } } catch (e) {} } }
    onExited: Qt.callLater(page.next)
  }
  function reshape(id, size, kind) { var s = Object.assign({}, conf.shapes); s[id] = [size, kind]; set("shapes", s); Qt.callLater(function() { page.draw(id) }) }
  // While this is open, what is plugged in or taken out shows up by itself, and so does what is on the network.
  Component.onCompleted: { Lights.far = true; Lights.eyes++ }
  Component.onDestruction: Lights.eyes--

  function follows(d) { return d.usual ? conf.out.indexOf(d.id) < 0 : conf.also.indexOf(d.id) >= 0 }
  function choose(d, yes) { var k = d.usual ? "out" : "also", l = conf[k].filter(function(i) { return i !== d.id }); set(k, yes === d.usual ? l : l.concat([d.id])) }
  readonly property var quiet: devices.filter(function(d) { return d.does === "nothing" && d.why !== "access" })
  readonly property var shown: devices.filter(function(d) { return d.does !== "nothing" || d.why === "access" })
  function called(d) { return d.own ? t(d.kind === "keyboard" ? "own" : "own.light") : d.name || t("is." + d.kind) }
  // What it is, how finely it can be lit, and what stands in the way.
  function about(d) {
    var is = t("is." + d.kind), can = t(d.why ? "why." + d.why : d.does === "effect" ? "can.effect" : "can." + d.reach) + (d.led ? "; " + t("can.shut") : "")
    return (d.own || called(d) === is ? can.charAt(0).toUpperCase() + can.slice(1) : is + ", " + can) + (d.wears ? ". " + t("wears") : "")
  }
  // The person reads it and types the password there. Both names come from the helper with nothing but letters, numbers and dots.
  function allow(d) {
    var hid = !d.led, file = (hid ? d.vendor.toLowerCase() : d.led.replace(/[^a-z0-9]+/gi, "-"))
    var rule = hid ? 'KERNEL=="hidraw*", KERNELS=="*:' + d.vendor + ':*", TAG+="uaccess"' : 'SUBSYSTEM=="leds", KERNEL=="' + d.led + '", RUN+="/usr/bin/chmod a+w /sys%p/multi_intensity /sys%p/brightness"'
    Quickshell.execDetached(["omarchy-launch-floating-terminal-with-presentation", "echo '" + rule + "' | sudo tee /etc/udev/rules.d/70-skerry-lights-" + file + ".rules && sudo udevadm control --reload && sudo udevadm trigger --subsystem-match=" + (hid ? "hidraw" : "leds") + " --action=add"])
  }

  component Board: Rectangle {
    default property alias body: inside.data
    width: parent ? parent.width : 0; height: inside.height + 8; radius: 12; color: Look.fill
    Column { id: inside; x: 16; y: 4; width: parent.width - 32 }
  }

  Board {
    visible: page.facts !== null
    Entry {
      first: true; title: page.t("all"); note: page.t(!page.able.length ? "all.none" : "all.note")
      Pieces.Toggle { enabled: page.able.length > 0 && !Lights.turning; opacity: page.able.length ? 1 : 0.4; on: page.lit; onClicked: Lights.turn(!page.lit) }
    }
    Entry {
      title: page.t("follow"); note: page.t(page.lit || !page.able.length ? "follow.note" : "follow.unlit")
      Pieces.Toggle { on: page.conf.follow; onClicked: page.set("follow", !page.conf.follow) }
    }
    // What the edge does, the lamps do: the same three colours at the same pace, as far as this device can go.
    Item {
      id: scene
      readonly property bool on: page.conf.follow && (page.lit || !page.able.length)
      readonly property bool slim: width < 560
      readonly property var led: page.able.filter(function(d) { return d.does !== "switch" && page.follows(d) })
      readonly property var star: led.find(function(d) { return d.kind === "keyboard" }) || led[0] || null
      // A keyboard that keeps its own light is not drawn lit.
      readonly property bool keyed: star ? star.kind === "keyboard" : !page.able.length
      width: parent.width; height: !keyed ? 104 : slim ? drawn.height + 104 : drawn.height + 40
      Rectangle { width: parent.width; height: 1; color: Look.line }
      Item {
        id: talk
        x: scene.slim || !scene.keyed ? (parent.width - width) / 2 : Math.max(0, (parent.width - width - 30 - drawn.width) / 2); y: scene.slim && scene.keyed ? 20 : (parent.height - height) / 2
        width: scene.slim ? drawn.width : 236; height: 56
        Rectangle { anchors.fill: parent; radius: 20; color: Look.solid }
        Aura { id: edge; radius: 20; busy: scene.on; opacity: scene.on ? 1 : 0.3; Behavior on opacity { NumberAnimation { duration: Pace.turn } } }
        Sigil { id: mark; x: 16; anchors.verticalCenter: parent.verticalCenter; size: 24; busy: scene.on }
        Label { x: 52; height: parent.height; width: parent.width - x - 50; text: page.t("scene"); opacity: scene.on ? 1 : 0.5 }
        Beat { anchors.right: parent.right; anchors.rightMargin: 18; anchors.verticalCenter: parent.verticalCenter; on: scene.on }
      }
      Keyboard {
        id: drawn
        visible: scene.keyed
        readonly property string does: scene.star ? scene.star.does : "frames"
        x: scene.slim ? (parent.width - width) / 2 : talk.x + talk.width + 30; y: scene.slim ? 90 : 20
        width: Math.min(340, parent.width - (scene.slim ? 0 : 280)); letters: false
        readonly property var like: page.shapes[scene.star && scene.star.kind === "keyboard" ? scene.star.id : page.board ? page.board.id : ""]
        keys: like ? like.keys : Caps.drawing(false)
        clock: edge.time * 5.2; pace: does === "effect" ? 1.1 : 1
        one: edge.one; two: edge.two; three: edge.three
        shape: Look.prefs.calm ? 1 : does === "effect" ? 5 : does === "level" ? 15 : scene.star && scene.star.reach === "one" ? 14 : 13
        turn: 1; strength: scene.on ? 1 : 0
      }
    }
  }

  // ---- each device
  Pieces.Head { visible: page.devices.length > 0; text: page.t("devices") }
  Board {
    visible: page.shown.length > 0
    Repeater {
      model: page.shown.length
      Entry {
        id: one
        required property int index
        readonly property var what: page.shown[index] || ({ id: "", name: "", kind: "other", does: "nothing", reach: "", why: "mute", usual: true })
        first: index === 0; warns: what.why === "access"
        title: page.called(what); note: page.about(what)
        Row {
          spacing: 10
          Pieces.Button { anchors.verticalCenter: parent.verticalCenter; visible: one.what.why === "access" && !!one.what.vendor || !!one.what.led; text: page.t("allow"); onClicked: page.allow(one.what) }
          Pieces.Toggle { anchors.verticalCenter: parent.verticalCenter; visible: one.what.does !== "nothing" && one.what.does !== "switch"; opacity: page.conf.follow ? 1 : 0.4; enabled: page.conf.follow; on: page.follows(one.what); onClicked: page.choose(one.what, !on) }
        }
      }
    }
  }
  Pieces.Plain { visible: page.facts !== null; width: parent.width; leftPadding: 4; topPadding: 2; wrapMode: Text.Wrap; text: page.t(page.able.length ? "devices.note" : "devices.none") + (page.facts && !page.facts.server ? ". " + page.t("devices.more") : "") }
  // What is there and cannot be reached, without taking the place of what can.
  Repeater {
    model: page.quiet.length
    Pieces.Plain { required property int index; readonly property var what: page.quiet[index] || ({ kind: "other", why: "mute" }); width: page.width; leftPadding: 4; wrapMode: Text.Wrap; color: Look.faint; text: page.called(what) + ": " + page.t("why." + what.why) }
  }

  // ---- the keyboard
  Flow {
    visible: page.boards.length > 1; width: parent.width; topPadding: 12; spacing: 6
    Repeater {
      model: page.boards.length > 1 ? page.boards.length : 0
      Press {
        id: pick
        required property int index
        readonly property var what: page.boards[index] || ({ id: "", name: "" })
        readonly property bool on: !!page.board && page.board.id === what.id
        width: Math.min(page.width, title.implicitWidth + 26); height: 32; radius: 10; base: on ? Look.accent : Look.fill; hover: on ? Look.accent : Look.fillHover; onClicked: page.wanted = what.id
        Label { id: title; anchors.centerIn: parent; width: Math.min(implicitWidth, parent.width - 20); font.pixelSize: 12; color: pick.on ? Look.accentText : Look.text; text: page.called(pick.what) }
      }
    }
  }
  Repeater {
    model: page.board ? [page.board.id + (page.board.why === "access" ? "!" : "")] : []
    Column {
      id: place
      readonly property var what: page.board || ({ id: "", name: "" })
      width: page.width; topPadding: page.boards.length > 1 ? 4 : 14
      KeyboardPanel { width: parent.width; t: page.t; lit: page.lit; device: place.what; shape: page.shapes[place.what.id] || null; onTouched: Lights.refresh(); onReshaped: function(size, kind) { page.reshape(place.what.id, size, kind) } }
      Row {
        visible: place.what.light === true && !place.what.layers; topPadding: 6; spacing: 10
        Pieces.Plain { width: place.width - folder.width - 14; leftPadding: 4; height: 34; wrapMode: Text.Wrap; text: page.t("definition") }
        Pieces.Button { id: folder; text: page.t("definition.open"); onClicked: Quickshell.execDetached(["bash", "-c", "d=~/.config/omarchy/skerry/keyboards; mkdir -p \"$d\"; xdg-open \"$d\""]) }
      }
    }
  }
}
