import QtQuick
import Quickshell.Io
import "Kit"

// The sound engine, one command at a time and in order. Of a control being dragged only the newest place is sent, five
// times a second at most. What is true is always what the engine answers.
Item {
  id: motor
  visible: false
  property string tool: ""
  property var now: null
  // The code of the last thing that went wrong, and whose it was.
  property string fault: ""
  property string whose: ""
  property var queue: []
  property var doing: null
  property real last: 0
  readonly property bool busy: doing !== null || queue.length > 0
  readonly property bool ready: !!now && now.engine.ready
  readonly property var surround: now ? now.surround : null
  readonly property var warnings: now ? now.warnings : []
  function device(key) { return now ? now.devices.find(function(d) { return d.key === key }) || null : null }

  function read() { if (reading.running) again = true; else reading.running = true }
  property bool again: false
  Process {
    id: reading
    command: [motor.tool, "audio", "status"]
    stdout: StdioCollector { id: told }
    onExited: {
      var v = null
      try { v = JSON.parse(told.text) } catch (e) {}
      // Written anew only when it says something new: whoever looks at it would draw everything again.
      if (v && v.ok) { if (told.text !== motor.text) { motor.text = told.text; motor.now = v } if (motor.fault === "no-pipewire") motor.fault = "" }
      else if (v) motor.fault = v.error
      if (motor.again) { motor.again = false; Qt.callLater(motor.read) }
    }
  }
  property string text: ""
  // Somebody is waiting for an answer with a time on it.
  readonly property bool counting: !!now && now.devices.some(function(d) { return d.trial > 0 })
  property int gone: 0
  onNowChanged: gone = 0
  Timer { interval: 1000; repeat: true; running: motor.counting; onTriggered: { motor.gone++; if (!motor.busy && motor.now.devices.some(function(d) { return d.trial > 0 && d.trial - motor.gone <= 0 })) motor.read() } }

  function push(key, args, body, live, then) {
    var q = queue
    if (live) q = q.filter(function(j) { return !(j.live && j.key === key) })
    queue = q.concat([{ key: key, args: args, body: body || "", live: live === true, then: then || null }])
    next()
  }
  function next() {
    if (doing || !queue.length) return
    var j = queue[0], wait = j.live ? 200 - (Date.now() - last) : 0
    if (wait > 0) { breath.interval = wait; breath.restart(); return }
    queue = queue.slice(1)
    if (j.live) last = Date.now()
    doing = j
    worker.stdinEnabled = j.body !== ""
    worker.command = [tool, "audio"].concat(j.args)
    worker.running = true
  }
  Timer { id: breath; onTriggered: motor.next() }
  Process {
    id: worker
    onStarted: if (motor.doing && motor.doing.body !== "") { write(motor.doing.body + "\n"); stdinEnabled = false }
    stdout: StdioCollector { id: said }
    onExited: {
      var j = motor.doing, r
      try { r = JSON.parse(said.text) } catch (e) { r = { ok: false, error: "any" } }
      motor.fault = r.ok ? "" : r.error; motor.whose = j ? j.key : ""
      Qt.callLater(function() { motor.doing = null; if (j && j.then) j.then(r); motor.next(); if (!motor.busy) motor.read() })
    }
  }

  // ---- what each device can have. It is always the same for the same device.
  property var things: ({})
  property var asking: []
  function learn(key, worn) {
    var id = key + (worn ? "+" : "")
    if (key === "" || things[id] || asking.some(function(a) { return a.id === id })) return
    asking = asking.concat([{ id: id, args: ["controls", key].concat(worn ? ["--headphones"] : []) }])
    ask()
  }
  function ask() { if (!learning.running && asking.length) { learning.command = [tool, "audio"].concat(asking[0].args); learning.running = true } }
  Process {
    id: learning
    stdout: StdioCollector { id: taught }
    onExited: {
      var a = motor.asking[0], v = null
      try { v = JSON.parse(taught.text) } catch (e) {}
      if (v && v.ok) { var all = Object.assign({}, motor.things); all[a.id] = v; motor.things = all }
      motor.asking = motor.asking.slice(1)
      Qt.callLater(motor.ask)
    }
  }
}
