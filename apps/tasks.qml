//@ pragma AppId skerry-tasks
//@ pragma UseQApplication
import QtQuick
import QtQuick.Controls.Basic as C
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import qs.Commons as Commons
import "Kit"

ShellRoot {
  id: app
  readonly property string home: Quickshell.env("HOME")
  readonly property string bin: home + "/.local/share/skerry"
  Follow {}
  Words { id: strings; directory: Qt.resolvedUrl("i18n") }
  function t(k) { return strings.t("t." + k) }
  function says(k) { return strings.t(k) }

  Renew { keep: ({ page: app.page }); busy: killer.running; onRestored: function(k) { app.page = k.page } }
  property string page: "overview"
  // "agents:text" opens a page with something for it to start with.
  property string extra: ""
  function go(where) { var w = where.split(":"); if (!pages.some(function(p) { return p[0] === w[0] })) return; page = w[0]; extra = ""; extra = w.slice(1).join(":") }
  Component.onCompleted: go(Quickshell.env("SKERRY_PAGE") || "overview")
  readonly property var pages: [["overview", "󰕮"], ["processes", "󰕲"], ["performance", "󰄪"], ["cooling", "󰈐"], ["health", "󰗶"], ["crashes", "󰀦"], ["agents", "󰚩"]]
  readonly property int at: pages.findIndex(function(p) { return p[0] === page })
  IpcHandler { target: "tasks"; function go(name: string): void { app.go(name) } }
  property var now: null
  property var past: ({})
  readonly property int span: 41

  Process {
    running: true
    command: [app.bin + "/skerry-core", "load"]
    stdout: SplitParser { onRead: function(line) { try { app.take(JSON.parse(line)) } catch (e) { console.warn(e) } } }
  }
  function take(d) {
    var h = {}
    function put(id, v) { h[id] = (past[id] || []).concat([v]).slice(-span) }
    put("cpu", d.cpu.use)
    put("mem", 100 * (1 - d.mem.free / d.mem.total))
    d.disks.forEach(function(x) { put("disk:" + x.id, x.use) })
    d.nets.forEach(function(x) { put("down:" + x.id, x.down); put("up:" + x.id, x.up) })
    if (d.gpu) put("gpu", d.gpu.use || 0)
    past = h
    now = d
    build()
  }

  // ---- processes: one row per app or program, opened into its processes
  property var rows: ({})
  property var order: []
  property var open: ({})
  property string sort: "cpu"
  property bool rising: false
  property string query: ""
  property string chosen: ""
  readonly property var pickedRow: rows[chosen] || null
  onQueryChanged: build()
  onSortChanged: build()
  onRisingChanged: build()
  onOpenChanged: build()

  property var drawn: ({})
  Process { running: true; command: ["ls", Quickshell.env("HOME") + "/.local/state/omarchy/current/icons"]; stdout: StdioCollector { onStreamFinished: { var d = {}; text.split("\n").forEach(function(f) { d[f.replace(/\.svg$/, "")] = true }); app.drawn = d } } }
  property var known: ({})
  Connections { target: DesktopEntries.applications; function onValuesChanged() { app.known = ({}); app.build() } }
  onDrawnChanged: { known = ({}); build() }
  function face(id) {
    if (known[id]) return known[id]
    var e = DesktopEntries.byId(id) || DesktopEntries.heuristicLookup(id), n = e ? e.icon : ""
    return known[id] = { id: e ? e.id : "", name: e ? e.name : id, icon: !n ? "" : n.charAt(0) === "/" ? "file://" + n : drawn[n] ? "file://" + Quickshell.env("HOME") + "/.local/state/omarchy/current/icons/" + n + ".svg" : Quickshell.iconPath(n, true) }
  }
  function build() {
    if (!now) return
    var groups = {}, all = {}, q = query.toLowerCase()
    now.list.forEach(function(p) {
      // Only what has a desktop entry counts as an app; other launched scopes are background work.
      var f = p.app ? face(p.app) : null, kind = p.kind === "app" && !(f && f.id) ? "background" : p.kind
      if (!f || !f.id) f = { id: p.name, name: p.name, icon: "" }
      var id = kind + ":" + f.id, g = groups[id]
      if (!g) {
        g = groups[id] = { id: id, kind: kind, name: f.name, icon: f.icon, cpu: 0, mem: 0, disk: 0, mine: true, list: [], depth: 0 }
      }
      g.cpu += p.cpu; g.mem += p.mem; g.disk += p.disk; g.mine = g.mine && p.mine
      g.list.push(p)
    })
    function by(a, b) {
      var d = sort === "name" ? a.name.toLowerCase().localeCompare(b.name.toLowerCase()) : b[sort] - a[sort]
      return (d || a.name.localeCompare(b.name) || (a.id < b.id ? -1 : 1)) * (rising ? -1 : 1)
    }
    var out = []
    ;["app", "background", "system"].forEach(function(kind) {
      var l = Object.keys(groups).map(function(k) { return groups[k] }).filter(function(g) {
        return g.kind === kind && (!q || g.name.toLowerCase().indexOf(q) >= 0 || g.list.some(function(p) { return p.name.toLowerCase().indexOf(q) >= 0 || String(p.pid) === q }))
      }).sort(by)
      if (!l.length) return
      all["#" + kind] = { id: "#" + kind, title: kind, count: l.length }
      out.push("#" + kind)
      l.forEach(function(g) {
        all[g.id] = g; out.push(g.id)
        if (open[g.id] && g.list.length > 1) g.list.map(function(p) {
          return { id: g.id + "/" + p.pid, kind: kind, name: p.name, hint: p.cmd, icon: "", cpu: p.cpu, mem: p.mem, disk: p.disk, mine: p.mine, list: [p], depth: 1 }
        }).sort(by).forEach(function(r) { all[r.id] = r; out.push(r.id) })
      })
    })
    rows = all
    if (JSON.stringify(out) !== JSON.stringify(order)) order = out
    if (chosen && !all[chosen]) chosen = ""
    if (watched) {
      var left = now.list.filter(function(p) { return watched.keys[p.pid + ":" + p.key] })
      if (!left.length) watched = null
      else if (++watched.age === 3) { stuck = watched; say(t("still").arg(watched.name), true) }
    }
  }

  // ---- ending
  readonly property var vital: /^(Hyprland|quickshell|uwsm.*|systemd.*|dbus.*|pipewire.*|wireplumber|Xwayland|xdg-desktop-por.*|xdg-document-po.*|init|\(sd-pam\))$/
  property var watched: null
  property var stuck: null
  property var asking: null
  property string word: ""
  property bool bad: false
  function say(w, wrong) { word = w; bad = !!wrong; hush.restart() }
  Timer { id: hush; interval: 7000; onTriggered: { app.word = ""; app.stuck = null } }
  function askEnd(row) {
    if (!row || !row.mine || row.title) return
    if (row.list.some(function(p) { return vital.test(p.name) })) asking = row
    else end(row, false)
  }
  function end(row, force) {
    asking = null
    var keys = {}
    row.list.forEach(function(p) { keys[p.pid + ":" + p.key] = true })
    if (!force) { watched = { name: row.name, keys: keys, age: 0, list: row.list }; say(t("ending").arg(row.name)) }
    else { stuck = null; word = "" }
    killer.command = [bin + "/skerry-core", "end"].concat(force ? ["--force"] : []).concat(Object.keys(keys)); killer.running = true
  }
  Process { id: killer; stdout: StdioCollector { onStreamFinished: { try { if (JSON.parse(text).failed.length) app.say(app.t("couldNot"), true) } catch (e) { app.say(app.t("couldNot"), true) } } } }

  // ---- words
  readonly property var loc: Qt.locale(strings.formats)
  function num(v, d) { return Number(v).toLocaleString(loc, "f", d === undefined ? 0 : d) }
  // A disk is counted as in Files and on the bar, by the thousand; memory by 1024.
  function room(n) { return Store.bytes(n) }
  function bytes(n) { var u = ["B", "KB", "MB", "GB", "TB"], i = 0; while (n >= 1000 && i < 4) { n /= 1024; i++ } return num(n, i > 1 && n < 100 ? 1 : 0) + " " + u[i] }
  function rate(n) { return bytes(n) + "/s" }
  function pct(v) { return num(v, v < 10 && v >= 0.05 ? 1 : 0) + "%" }
  function lasted(s) { var d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60); return (d ? d + " d " : "") + h + " h " + (m < 10 ? "0" : "") + m + " min" }

  // ---- cooling, as the sensors of the computer tell it
  readonly property var cooling: now && now.cool || ({ temps: {}, fans: [] })
  function fan(f) { return /^\d+$/.test(f[0]) ? t("fan").arg(f[0]) : f[0] }

  // ---- performance
  property string gauge: "cpu"
  readonly property var gauges: {
    if (!now) return []
    var d = now, out = [
      { id: "cpu", name: t("cpu"), sub: pct(d.cpu.use) + "  " + num(d.cpu.freq, 2) + " GHz", color: "#3f97ff", lines: ["cpu"], max: 100, about: d.cpu.name },
      { id: "mem", name: t("memory"), sub: bytes(d.mem.total * 1024 - d.mem.free * 1024) + " / " + bytes(d.mem.total * 1024), color: "#8f74f2", lines: ["mem"], max: 100, about: bytes(d.mem.total * 1024) }]
    d.disks.forEach(function(x) { out.push({ id: "disk:" + x.id, name: t("diskUse"), sub: pct(x.use) + "  " + x.name, color: "#38c872", lines: ["disk:" + x.id], max: 100, about: x.name, raw: x }) })
    d.nets.filter(function(x) { return x.live }).forEach(function(x) {
      var top = Math.max.apply(null, [102400].concat(past["down:" + x.id] || [], past["up:" + x.id] || []))
      out.push({ id: "net:" + x.id, name: x.id, sub: "↓ " + rate(x.down) + "  ↑ " + rate(x.up), color: "#f2a33a", lines: ["down:" + x.id, "up:" + x.id], max: top * 1.1, about: rate(top * 1.1), raw: x })
    })
    if (d.gpu && d.gpu.name) out.push({ id: "gpu", name: t("gpu"), sub: pct(d.gpu.use) + "  " + num(d.gpu.temp) + " °C", color: "#c95bea", lines: ["gpu"], max: 100, about: d.gpu.name })
    return out
  }
  readonly property var shown: gauges.filter(function(g) { return g.id === gauge })[0] || gauges[0] || null
  readonly property var facts: {
    var g = shown, d = now
    if (!g) return []
    if (g.id === "cpu") return [["use", pct(d.cpu.use)], ["speed", num(d.cpu.freq, 2) + " GHz"], ["temp", num(d.cpu.temp) + " °C"], ["processes", num(d.list.length)], ["threads", num(d.cpu.threads)], ["uptime", lasted(d.cpu.up)]]
    if (g.id === "mem") return [["inUse", bytes((d.mem.total - d.mem.free) * 1024)], ["available", bytes(d.mem.free * 1024)], ["cached", bytes(d.mem.cached * 1024)], ["swap", bytes((d.mem.swapTotal - d.mem.swapFree) * 1024) + " / " + bytes(d.mem.swapTotal * 1024)]]
    if (g.id === "gpu") return [["use", pct(d.gpu.use)], ["vram", num(d.gpu.used / 1024, 1) + " / " + num(d.gpu.total / 1024, 1) + " GB"], ["temp", num(d.gpu.temp) + " °C"], ["power", num(d.gpu.power) + " W"], ["clock", num(d.gpu.clock) + " MHz"]]
    if (g.id.indexOf("disk") === 0) return [["active", pct(g.raw.use)], ["reading", rate(g.raw.read)], ["writing", rate(g.raw.write)], ["capacity", room(d.root.total)], ["freeSpace", room(d.root.free)]]
    return [["down", rate(g.raw.down)], ["up", rate(g.raw.up)], ["totalNet", bytes(g.raw.total)]]
  }

  FloatingWindow {
    id: win
    title: app.t("tasks")
    implicitWidth: 980; implicitHeight: 700
    minimumSize: Qt.size(640, 420)
    color: Look.body
    onClosed: Qt.quit()

    // The last minute, drawn from the right edge.
    component Graph: Rectangle {
      id: graph
      property var ids: []
      property color ink: Look.accent
      property real ceiling: 100
      property bool lined: false
      property bool bare: false
      // The line walks to the left between two readings instead of jumping.
      property real slip: 0
      Connections { target: app; function onNowChanged() { if (!Commons.Style.reduceMotion && !Look.prefs.calm && graph.visible) walk.restart() } }
      NumberAnimation { id: walk; target: graph; property: "slip"; from: 1; to: 0; duration: 1500 }
      color: "transparent"; border.width: bare ? 0 : 1; border.color: Qt.alpha(ink, 0.65); radius: lined ? 6 : 4; clip: true
      Repeater { model: graph.lined ? 9 : 0; Rectangle { required property int index; x: 1; width: graph.width - 2; height: 1; y: Math.round(graph.height * (index + 1) / 10); color: Look.line; opacity: 0.55 } }
      Repeater { model: graph.lined ? 11 : 0; Rectangle { required property int index; y: 1; height: graph.height - 2; width: 1; x: Math.round(graph.width * (index + 1) / 12); color: Look.line; opacity: 0.55 } }
      Repeater {
        model: graph.ids
        Shape {
          id: plot
          required property string modelData
          required property int index
          x: 1 + graph.slip * width / (app.span - 1); y: 1; width: graph.width - 2; height: graph.height - 2
          preferredRendererType: Shape.CurveRenderer
          readonly property var line: {
            var v = app.past[modelData] || [], n = app.span - 1, w = width, h = height, out = []
            for (var i = 0; i < v.length; i++) out.push(Qt.point(w * (n - (v.length - 1 - i)) / n, h - 1 - (h - 2) * Math.max(0, Math.min(1, v[i] / graph.ceiling))))
            if (out.length === 1) out.unshift(Qt.point(out[0].x - 1, out[0].y))
            return out
          }
          ShapePath {
            strokeColor: "transparent"
            fillGradient: LinearGradient { x1: 0; y1: 0; x2: 0; y2: plot.height; GradientStop { position: 0; color: Qt.alpha(graph.ink, plot.index ? 0.16 : 0.42) } GradientStop { position: 1; color: Qt.alpha(graph.ink, 0.04) } }
            PathPolyline { path: plot.line.length ? [Qt.point(plot.line[0].x, plot.height)].concat(plot.line, [Qt.point(plot.line[plot.line.length - 1].x, plot.height), Qt.point(plot.line[0].x, plot.height)]) : [] }
          }
          ShapePath {
            strokeColor: plot.index ? Qt.lighter(graph.ink, 1.35) : graph.ink; strokeWidth: graph.lined ? 1.8 : 1.3; fillColor: "transparent"; joinStyle: ShapePath.RoundJoin
            strokeStyle: plot.index ? ShapePath.DashLine : ShapePath.SolidLine; dashPattern: [3, 2]
            PathPolyline { path: plot.line }
          }
        }
      }
    }

    Item {
      id: root
      Tips {}
      anchors.fill: parent
      focus: true
      // The pages that are only read scroll by the keys of any page.
      readonly property var read: ({ overview: overview, cooling: chill, health: health, crashes: falls })[app.page] || null
      Keys.onPressed: function(e) {
        if (read && !app.asking && read.reel.key(e)) return
        e.accepted = true
        var sel = app.order.filter(function(i) { return i.charAt(0) !== "#" }), at = sel.indexOf(app.chosen)
        if (e.key === Qt.Key_Escape) { if (app.asking) app.asking = null; else if (app.query) { search.text = ""; app.query = "" } else if (app.page === "processes" && app.chosen) app.chosen = ""; else Qt.quit() }
        else if (e.modifiers & Qt.ControlModifier && e.key === Qt.Key_F) { app.page = "processes"; search.input.forceActiveFocus() }
        else if (e.modifiers & Qt.ControlModifier && (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab)) app.page = app.pages[(app.at + (e.key === Qt.Key_Tab ? 1 : app.pages.length - 1)) % app.pages.length][0]
        else if (app.page === "performance" && (e.key === Qt.Key_Down || e.key === Qt.Key_Up)) { var g = app.gauges.map(function(x) { return x.id }); app.gauge = g[Math.max(0, Math.min(g.length - 1, g.indexOf(app.shown.id) + (e.key === Qt.Key_Down ? 1 : -1)))] }
        else if (e.key === Qt.Key_Down || e.key === Qt.Key_Up) { app.chosen = sel[Math.max(0, Math.min(sel.length - 1, at + (e.key === Qt.Key_Down ? 1 : -1)))] || ""; list.positionViewAtIndex(app.order.indexOf(app.chosen), ListView.Contain) }
        else if (e.key === Qt.Key_Right || e.key === Qt.Key_Left) root.unfold(app.chosen, e.key === Qt.Key_Right)
        else if (e.key === Qt.Key_Delete) app.askEnd(app.pickedRow)
        else e.accepted = false
      }
      function unfold(id, on) { var o = Object.assign({}, app.open); if (on === undefined ? !o[id] : on) o[id] = true; else delete o[id]; app.open = o }

      TopBar { window: win; middle: 33 }

      // rail
      Rectangle { x: 16; y: 76 + railAt.value * 46; width: 44; height: 42; radius: 12; color: Look.fillHover; Rectangle { x: 0; anchors.verticalCenter: parent.verticalCenter; width: 3; height: 18; radius: 1.5; color: Look.accent } }
      Spring { id: railAt; target: Math.max(0, app.at); kind: Pace.move }
      Column {
        x: 16; y: 76; width: 44; spacing: 4
        Repeater {
          model: app.pages
          Press {
            id: tab
            required property var modelData
            width: 44; height: 42; radius: 12
            act: function() { app.page = modelData[0] }
            onClicked: { app.page = modelData[0]; root.forceActiveFocus() }
            Glyph { anchors.fill: parent; text: tab.modelData[1]; font.pixelSize: 20; color: app.page === tab.modelData[0] ? Look.accent : Look.dim }
            Tip { visible: tab.hovered; x: tab.width + 8; y: (tab.height - height) / 2; text: app.t(tab.modelData[0]) }
          }
        }
      }
      Rectangle { x: 76; width: 1; height: parent.height; color: Look.line }
      Label { x: 96; y: 12; height: 42; text: app.t(app.page); font.family: Look.display; font.pixelSize: 20 }
      Rectangle { x: 77; y: 66; width: parent.width - 77; height: 1; color: Look.line }

      Component { id: plain; Graph {} }
      Turn {
        on: app.page === "overview"
        x: 77; y: 67; width: parent.width - 77; height: parent.height - y
        Overview {
          id: overview
          anchors.fill: parent; app: app; graph: plain; on: parent.on
          onWanted: function(id) { if (id === "cooling") app.page = id; else { app.gauge = id; app.page = "performance" } root.forceActiveFocus() }
          onPicked: function(id) { app.chosen = id; app.page = "processes"; root.forceActiveFocus(); list.positionViewAtIndex(app.order.indexOf(id), ListView.Center) }
        }
      }

      Turn {
        on: app.page === "cooling"
        x: 77; y: 67; width: parent.width - 77; height: parent.height - y
        Cooling { id: chill; anchors.fill: parent; app: app; on: parent.on }
      }

      Turn {
        on: app.page === "health"
        x: 77; y: 67; width: parent.width - 77; height: parent.height - y
        Health { id: health; anchors.fill: parent; app: app; on: parent.on }
      }

      Turn {
        on: app.page === "crashes"
        x: 77; y: 67; width: parent.width - 77; height: parent.height - y
        Crashes { id: falls; anchors.fill: parent; app: app; on: parent.on }
      }

      Turn {
        on: app.page === "agents"
        x: 77; y: 67; width: parent.width - 77; height: parent.height - y
        Team {
          id: crew
          anchors.fill: parent; app: app; on: parent.on
          readonly property string extra: app.extra
          onExtraChanged: if (extra) start(extra)
          Component.onCompleted: if (extra) start(extra)
        }
      }

      // ---- processes
      Turn {
        on: app.page === "processes"
        x: 77; width: parent.width - 77; height: parent.height
        Row {
          anchors.right: parent.right; anchors.rightMargin: 14; y: 15; spacing: 8
          Field { id: search; width: Math.min(280, root.width - 460); height: 36; icon: "󰍉"; hint: app.t("findTask"); size: 13; input.onTextEdited: app.query = text.trim(); input.Keys.onEscapePressed: { text = ""; app.query = ""; root.forceActiveFocus() } onAccepted: { root.forceActiveFocus(); app.chosen = app.order.filter(function(i) { return i.charAt(0) !== "#" })[0] || "" } }
          Press {
            id: endButton
            readonly property bool can: !!app.pickedRow && app.pickedRow.mine === true
            width: endWord.implicitWidth + 28; height: 36; radius: 10; enabled: can; opacity: can ? 1 : 0.4; base: Look.fill
            onClicked: app.askEnd(app.pickedRow)
            Label { id: endWord; anchors.centerIn: parent; text: app.pickedRow && !app.pickedRow.mine ? app.t("notYours") : app.t("end") }
          }
        }
        Item {
          id: head
          x: 12; y: 72; width: parent.width - 24; height: 40
          readonly property var wide: [96, 104, 104, 84]
          Repeater {
            model: [["name", "", 0], ["cpu", app.now ? app.num(app.now.cpu.use) + "%" : "", 1], ["mem", app.now ? app.num(100 * (1 - app.now.mem.free / app.now.mem.total)) + "%" : "", 2], ["disk", app.now && app.now.disks[0] ? app.num(app.now.disks[0].use) + "%" : "", 3], ["pid", "", 4]]
            Press {
              id: col
              required property var modelData
              readonly property int at: modelData[2]
              x: at === 0 ? 0 : head.width - (at === 1 ? 388 : at === 2 ? 292 : at === 3 ? 188 : 84)
              width: at === 0 ? head.width - 392 : head.wide[at - 1] - 4; height: 38; radius: 8; enabled: at !== 4
              onClicked: { if (app.sort === modelData[0]) app.rising = !app.rising; else { app.rising = false; app.sort = modelData[0] } }
              Label { x: col.at ? 0 : 10; width: parent.width - 10 - x; height: parent.height; horizontalAlignment: col.at ? Text.AlignRight : Text.AlignLeft; font.pixelSize: 12; color: app.sort === col.modelData[0] ? Look.text : Look.dim
                text: (app.sort === col.modelData[0] ? (app.rising === (col.at !== 0) ? "↑ " : "↓ ") : "") + (["", app.t("cpu"), app.t("memory"), app.t("diskUse"), "PID"][col.at] || app.t("name")) + (col.modelData[1] ? " " + col.modelData[1] : "") }
            }
          }
        }
        ListView {
          id: list
          Reel { flick: list }
          x: 12; y: 114; width: parent.width - 24; height: parent.height - y - foot.height
          clip: true; boundsBehavior: Flickable.StopAtBounds; reuseItems: false
          // Rows are places, not processes: a new order only changes what each place shows.
          model: ListModel { id: places }
          Connections { target: app; function onOrderChanged() { list.fit() } }
          Component.onCompleted: fit()
          function fit() { var d = app.order.length - places.count; if (d < 0) places.remove(app.order.length, -d); else for (; d > 0; d--) places.append({}) }
          C.ScrollBar.vertical: Rail {}
          delegate: Item {
            id: line
            required property int index
            readonly property string modelData: app.order[index] || ""
            property var row: app.rows[modelData] || row
            readonly property bool head: !row || !row.list
            readonly property bool on: app.chosen === modelData
            width: ListView.view.width; height: head ? 38 : 34
            Label { visible: line.head; x: 10; height: parent.height; font.pixelSize: 13; font.weight: Font.DemiBold; text: line.head && line.row ? app.t(line.row.title === "app" ? "apps" : line.row.title) + " (" + line.row.count + ")" : "" }
            Rectangle { visible: !line.head; anchors.fill: parent; anchors.topMargin: 1; radius: 8; color: line.on ? Qt.alpha(Look.accent, 0.3) : over.containsMouse ? Look.fill : "transparent" }
            MouseArea {
              id: over
              anchors.fill: parent; enabled: !line.head; hoverEnabled: true
              onPressed: { root.forceActiveFocus(); app.chosen = line.modelData }
              onDoubleClicked: if (line.row.list.length > 1) root.unfold(line.modelData)
            }
            Item {
              visible: !line.head && !!line.row
              anchors.fill: parent
              Press { tip: app.open[line.modelData] ? "fold" : "unfold"; visible: !!line.row && !line.head && line.row.depth === 0 && line.row.list.length > 1; x: 4; anchors.verticalCenter: parent.verticalCenter; width: 22; height: 22; radius: 8; activeFocusOnTab: false; onClicked: root.unfold(line.modelData); Glyph { anchors.fill: parent; text: "󰅂"; font.pixelSize: 14; color: Look.dim; rotation: app.open[line.modelData] ? 90 : 0; Behavior on rotation { NumberAnimation { duration: Pace.still(130) } } } }
              Crisp { id: pic; x: 30; anchors.verticalCenter: parent.verticalCenter; width: 20; height: 20; visible: status === Image.Ready; source: line.row && line.row.icon ? line.row.icon : "" }
              Glyph { visible: !pic.visible && !!line.row && !line.head && line.row.depth === 0; x: 30; width: 20; height: parent.height; text: "󰒓"; font.pixelSize: 15; color: Look.faint }
              Label { x: line.row && line.row.depth ? 58 : 60; width: parent.width - 392 - x; height: parent.height; color: line.row && line.row.depth ? Look.dim : Look.text; text: !line.row || line.head ? "" : line.row.depth ? line.row.name + (line.row.hint ? "   " + line.row.hint.replace(/^\S+\s*/, "") : "") : line.row.name + (line.row.list.length > 1 ? " (" + line.row.list.length + ")" : "") }
              Repeater {
                model: line.head || !line.row ? [] : [[388, 92, app.pct(line.row.cpu), Math.min(1, line.row.cpu / 25)], [292, 100, app.bytes(line.row.mem), Math.min(1, line.row.mem / 3e9)], [188, 100, line.row.disk < 1024 ? "0" : app.rate(line.row.disk), Math.min(1, line.row.disk / 5e7)], [84, 80, line.row.list.length === 1 ? String(line.row.list[0].pid) : "", -1]]
                Item {
                  id: cell
                  required property var modelData
                  x: line.width - modelData[0]; width: modelData[1]; height: line.height
                  Rectangle { visible: cell.modelData[3] >= 0; anchors.fill: parent; anchors.margins: 1; anchors.bottomMargin: 0; radius: 5; color: Look.accent; opacity: 0.05 + 0.4 * Math.max(0, cell.modelData[3]) }
                  Label { width: parent.width - 10; height: parent.height; horizontalAlignment: Text.AlignRight; font.pixelSize: 12; color: cell.modelData[3] < 0 ? Look.dim : Look.text; text: cell.modelData[2] }
                }
              }
            }
          }
        }
        Item {
          id: foot
          y: parent.height - height; width: parent.width; height: app.word ? 38 : 8
          Behavior on height { NumberAnimation { duration: Pace.still(140) } }
          Rectangle { visible: app.word !== ""; width: parent.width; height: 1; color: Look.line }
          Label { x: 20; height: parent.height; text: app.word; font.pixelSize: 12; color: app.bad ? Look.warn : Look.dim }
          Act { visible: !!app.stuck && app.word !== ""; anchors.right: parent.right; anchors.rightMargin: 14; y: 5; pad: 24; height: 28; radius: 10; base: Look.fill; size: 12; text: app.t("force"); onClicked: app.end(app.stuck, true) }
        }
      }

      // ---- performance
      Turn {
        on: app.page === "performance" && !!app.shown
        x: 77; y: 67; width: parent.width - 77; height: parent.height - y
        ListView {
          id: gaugeList
          Reel { flick: gaugeList }
          x: 8; y: 8; width: 236; height: parent.height - 16; clip: true; spacing: 4; boundsBehavior: Flickable.StopAtBounds
          model: Steady { list: app.gauges.map(function(g) { return g.id }) }
          delegate: Press {
            id: item
            required property string modelData
            property var g: app.gauges.filter(function(x) { return x.id === modelData })[0] || g
            width: gaugeList.width; height: 68; radius: 12
            base: app.shown && app.shown.id === modelData ? Look.fillHover : "transparent"
            act: function() { app.gauge = modelData }
            onClicked: { app.gauge = modelData; root.forceActiveFocus() }
            Graph { x: 8; y: 8; width: 76; height: 52; ids: item.g ? item.g.lines : []; ink: item.g ? item.g.color : Look.accent; ceiling: item.g ? item.g.max : 100 }
            Label { x: 94; y: 15; width: parent.width - 102; text: item.g ? item.g.name : "" }
            Label { x: 94; y: 35; width: parent.width - 102; font.pixelSize: 11; color: Look.dim; text: item.g ? item.g.sub : "" }
          }
        }
        Rectangle { x: 252; width: 1; height: parent.height; color: Look.line }
        Flickable {
          id: sheet_
          Reel { flick: sheet_ }
          x: 253; width: parent.width - x; height: parent.height; clip: true; contentHeight: body.height + 36; boundsBehavior: Flickable.StopAtBounds
          Column {
            id: body
            x: 22; y: 18; width: parent.width - 44; spacing: 6
            Item { width: parent.width; height: 36; Label { id: big; height: parent.height; font.family: Look.display; font.pixelSize: 24; text: app.shown ? app.shown.name : "" } Label { anchors.right: parent.right; width: parent.width - big.implicitWidth - 20; height: parent.height; horizontalAlignment: Text.AlignRight; color: Look.dim; text: app.shown ? app.shown.about : "" } }
            Graph { width: parent.width; height: Math.max(170, Math.min(300, root.height - 350)); lined: true; ids: app.shown ? app.shown.lines : []; ink: app.shown ? app.shown.color : Look.accent; ceiling: app.shown ? app.shown.max : 100 }
            Item { width: parent.width; height: 18; Label { font.pixelSize: 11; color: Look.dim; text: app.t("seconds") } Label { anchors.right: parent.right; font.pixelSize: 11; color: Look.dim; text: "0" } }
            Flow {
              width: parent.width; spacing: 14
              Repeater {
                model: app.facts.length
                Column { id: fact; required property int index; width: Math.max(128, (body.width - 28) / 3); spacing: 1; Label { font.pixelSize: 12; color: Look.dim; text: app.facts[fact.index] ? app.t(app.facts[fact.index][0]) : "" } Label { font.family: Look.display; font.pixelSize: 19; text: app.facts[fact.index] ? app.facts[fact.index][1] : "" } }
              }
            }
            Label { visible: cores.visible; topPadding: 10; height: 30; font.pixelSize: 12; color: Look.dim; text: app.t("colors") }
            Row {
              id: cores
              visible: !!app.shown && app.shown.id === "cpu"
              width: parent.width; height: 46; spacing: 4
              Repeater {
                model: app.now ? app.now.cpu.cores.length : 0
                Rectangle { id: core; required property int index; readonly property real v: app.now.cpu.cores[index] || 0; width: (cores.width - 4 * (app.now.cpu.cores.length - 1)) / app.now.cpu.cores.length; height: 46; radius: 5; color: Look.fill; Rectangle { anchors.bottom: parent.bottom; width: parent.width; radius: 5; height: Math.max(2, parent.height * core.v / 100); color: "#3f97ff"; Behavior on height { NumberAnimation { duration: Pace.slow; easing.type: Easing.OutCubic } } } }
              }
            }
          }
        }
      }
      Label { anchors.centerIn: parent; visible: !app.now; color: Look.dim; text: app.t("startingUp") }

      // ---- are you sure
      Rectangle {
        anchors.fill: parent; visible: !!app.asking; color: Qt.rgba(0, 0, 0, 0.5)
        MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: app.asking = null }
        Glass {
          anchors.centerIn: parent; width: 380; height: 176; radius: 20; tint: Qt.alpha(Qt.lighter(Commons.Color.background, 1.35), 0.98)
          MouseArea { anchors.fill: parent }
          Label { x: 22; y: 20; width: parent.width - 44; font.pixelSize: 16; font.weight: Font.DemiBold; text: app.asking ? app.t("sure").arg(app.asking.name) : "" }
          Label { x: 22; y: 50; width: parent.width - 44; wrapMode: Text.Wrap; color: Look.dim; text: app.t("risky") }
          Row {
            anchors.right: parent.right; anchors.rightMargin: 18; y: 122; spacing: 8
            Act { pad: 32; height: 36; radius: 10; base: Look.fill; size: 13; text: app.t("cancel"); onClicked: app.asking = null }
            Act { pad: 32; height: 36; radius: 10; base: Look.crit; size: 13; ink: "#1a0808"; text: app.t("end"); onClicked: app.end(app.asking, false) }
          }
        }
      }
    }
  }
}
