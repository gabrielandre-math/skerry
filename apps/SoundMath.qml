import QtQuick
import Quickshell.Io

// Asks the engine how something would be, changing nothing. Of many questions in a row only the newest is asked.
Item {
  id: sum
  visible: false
  property string tool: ""
  property var waiting: null
  property var now: null
  function ask(what, profile, then) { waiting = { what: what, body: JSON.stringify(profile), then: then }; if (!asking.running && !now) go() }
  function go() {
    if (!waiting) return
    now = waiting; waiting = null
    asking.stdinEnabled = true
    asking.command = [tool, "audio", now.what, "-"]
    asking.running = true
  }
  Process {
    id: asking
    onStarted: { write(sum.now.body + "\n"); stdinEnabled = false }
    stdout: StdioCollector { id: said }
    onExited: {
      var j = sum.now, r = null
      try { r = JSON.parse(said.text) } catch (e) {}
      if (r && r.ok && j) j.then(r)
      Qt.callLater(function() { sum.now = null; sum.go() })
    }
  }
}
