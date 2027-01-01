pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "."

// The lamps of the computer follow the edge of the assistant while it works. The helper does it for as long as it runs,
// and gives every device back what it had when it is told to stop, whoever tells it and however it ends.
QtObject {
  id: lights
  readonly property var conf: Object.assign({ follow: false, out: [], also: [] }, Look.prefs.lights)
  // Only the bar does this: a window of ours that looks in here does not.
  property bool hosted: false
  // The overview of the day, while the assistant goes through it.
  property bool talking: false
  readonly property bool wanted: hosted && conf.follow === true && (Services.busy > 0 || talking)
  readonly property bool on: follower.running
  readonly property string helper: Quickshell.env("HOME") + "/.local/share/skerry/skerry-core"
  // The same three colours as the edge.
  function near(by) { var t = Look.accent; return String(Qt.hsva((Math.max(0, t.hsvHue) + by + 1) % 1, t.hsvSaturation, Math.max(0.85, t.hsvValue), 1)) }

  // A quick answer does not make them blink, and neither does the pause between two.
  onWantedChanged: {
    if (wanted) { late.stop(); if (!follower.running || leaving) early.restart() }
    else { early.stop(); if (!follower.running) return; if (conf.follow) late.restart(); else leave() }
  }
  property bool leaving: false
  function leave() { leaving = true; follower.running = false }
  readonly property Timer early: Timer { interval: 1500; onTriggered: lights.go() }
  readonly property Timer late: Timer { interval: 3000; onTriggered: lights.leave() }
  function go() {
    // The one before is still giving things back; its end calls again.
    if (follower.running) return
    leaving = false
    follower.command = [helper, "lights", "follow", near(0), near(0.13), near(-0.13)].concat(Look.prefs.calm ? ["--still"] : []).concat(conf.out.length ? ["--without", conf.out.join(",")] : []).concat(conf.also.length ? ["--with", conf.also.join(",")] : [])
    follower.running = true
  }
  readonly property Process follower: Process {
    onExited: function(code) { var had = lights.leaving; lights.leaving = false; if (code === 4) lights.owed.restart(); if (had && lights.wanted) lights.early.restart() }
  }
  // What did not take its light back when it ended is tried again, and so is what a crash left behind.
  readonly property Timer owed: Timer { interval: 15000; onTriggered: if (!lights.follower.running) lights.returning.running = true }
  readonly property Process returning: Process { command: [lights.helper, "lights", "return"]; onExited: function(code) { if (code === 4) lights.owed.restart() } }
  onHostedChanged: if (hosted) { returning.running = true; refresh() }

  // ---- what there is, for whoever shows it: the panel of the bar and the page in Settings say the same.
  property var facts: null
  readonly property var devices: facts ? facts.devices : []
  readonly property var able: devices.filter(function(d) { return d.does !== "nothing" })
  readonly property bool lit: !!facts && facts.on === true && able.length > 0
  readonly property bool turning: turner.running
  property string raw: ""
  function refresh() { if (!turner.running) reader.running = true }
  function take(text) { if (text === raw) return; try { facts = JSON.parse(text); raw = text } catch (e) {} }
  // While somebody is looking, the helper tells it again at every change; looking far is for who chooses, and asks the network too.
  property int eyes: 0
  property bool far: false
  onEyesChanged: watcher.running = eyes > 0
  readonly property Process watcher: Process {
    command: [lights.helper, "lights", "watch"].concat(lights.far ? ["--net"] : [])
    stdout: SplitParser { onRead: function(line) { if (!lights.turner.running) lights.take(line) } }
    onExited: if (lights.eyes > 0) lights.again.restart()
  }
  readonly property Timer again: Timer { interval: 5000; onTriggered: lights.watcher.running = lights.eyes > 0 }
  function turn(to) { if (turner.running) return; facts = Object.assign({}, facts, { on: to }); turner.command = [helper, "lights", to ? "on" : "off"]; turner.running = true }
  readonly property Process reader: Process { command: [lights.helper, "lights", "list"]; stdout: StdioCollector { onStreamFinished: lights.take(text) } }
  readonly property Process turner: Process { onExited: { lights.raw = ""; lights.refresh() } }
}
