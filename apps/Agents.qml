import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "Kit"

// The coding agents Omarchy knows: which are signed in and how much is left, what each one is for, and how to
// bring in another. Everything here goes through Omarchy's own commands and its own terminal.
Column {
  id: page
  spacing: 6

  Words { id: words; directory: Qt.resolvedUrl("i18n") }
  function t(k) { return words.t("s.ag." + k) }
  readonly property var place: Qt.locale(words.formats.replace("-", "_"))
  readonly property string home: Quickshell.env("HOME")
  readonly property string kept: Quickshell.env("XDG_STATE_HOME") || home + "/.local/state"

  // ---- every agent: what Omarchy calls it, its mark, and how it signs in
  // A mark is one of the agents panel's drawings, or a letter of the Omarchy font where the panel has none.
  // The list is data, in agents.json.
  readonly property var book: { try { return JSON.parse(bookFile.text()) } catch (e) { return { agents: [], repair: {} } } }
  FileView { id: bookFile; path: Qt.resolvedUrl("agents.json").toString().replace("file://", ""); blockLoading: true; printErrors: false }
  readonly property var known: book.agents
  readonly property var local: ({ id: "local", name: t("local"), art: "local", installed: true, state: "on" })
  function named(id) { return id === "local" ? local : all.find(function(a) { return a.id === id }) || null }

  property var facts: null
  property string raw: ""
  property string main: ""
  readonly property var all: known.map(function(k) {
    var f = facts || { have: [], art: {}, accounts: [], usage: [] }, a = Object.assign({ plan: "", limits: [], note: "", stale: 0 }, k)
    a.installed = f.have.indexOf(k.id) >= 0
    a.logo = f.art[k.id] || ""
    var u = f.usage.find(function(r) { return r.id === (k.login || k.art || k.id) }) || { status: "" }
    var lapsed = u.status === "Sign-in expired", waiting = u.status === "Waiting for auth"
    var own = f.accounts.find(function(p) { return p.provider === k.id })
    var signed = own ? own.accounts.filter(function(x) { return x.signedIn }) : []
    var on = own ? signed.length > 0 : a.installed && !lapsed && !waiting && (u.ready === true || u.signed === true)
    a.state = !a.installed ? "away" : on ? lapsed ? "lapsed" : "on" : lapsed ? "lapsed" : k.login ? "out" : "inside"
    if (on) {
      var used = signed.find(function(x) { return x.active }) || signed[0]
      a.again = used && !used.primary ? used.id : ":primary"
      a.plan = used ? used.plan : u.plan || ""
      if (a.plan === "Prepaid") a.plan = t("prepaid")
      a.limits = page.windows(used ? used.limits : u.limits)
      a.stale = u.stale && a.limits.length && Date.now() - u.seen > 1800000 ? u.seen : 0
      if (signed.length > 1) a.note = t("accounts").replace("%1", signed.length)
    }
    return a
  })
  readonly property var linked: all.filter(function(a) { return a.installed && (a.state === "on" || a.state === "lapsed") })
  readonly property var ready: linked.concat(all.filter(function(a) { return a.installed && linked.indexOf(a) < 0 }))
  readonly property var others: ready.slice(linked.length).concat(all.filter(function(a) { return !a.installed }))

  // ---- reading
  function look() { settle.restart() }
  Timer { id: settle; interval: 350; onTriggered: if (reading.running) restart(); else reading.running = true }
  Process {
    id: reading
    running: true
    // No address or name of anyone leaves this command.
    command: ["bash", "-c", `
      d=$1/omarchy/agents/usage; shift
      { for p; do ( a=\${p%%:*}; omarchy-default-agent --installed "$a" >/dev/null 2>&1 && echo "have $a"
          [ -n "\${p#*:}" ] && echo "art $a $(omarchy-agent-logo "\${p#*:}")" ) & done; wait; } |
      jq -Rn --arg main "$(omarchy-default-agent)" --argjson accounts "$(omarchy-agent-account-list --json 2>/dev/null || echo '[]')" \\
        --argjson usage "$(cat "$d"/*.json 2>/dev/null | jq -sc '[.[] | {id, ready, plan: .tierLabel, status: (.usageStatusText // ""), limits: (.limits // []), stale: .limitsStale, seen: (.limitsFetchedAt // 0), signed: ((.accountName // "") != "")}]')" '
        [inputs | split(" ")] as $l | {
          main: $main, usage: $usage,
          have: [$l[] | select(.[0] == "have") | .[1]],
          art: ([$l[] | select(.[0] == "art") | {(.[1]): .[2]}] | add // {}),
          accounts: [$accounts[] | {provider, accounts: [.accounts[] | {id, plan, primary, active, signedIn, limits}]}]
        }'`, "bash", page.kept].concat(page.known.map(function(k) { return k.id + ":" + (k.art || "") }))
    stdout: StdioCollector { onStreamFinished: { if (text === page.raw) return; try { var f = JSON.parse(text); page.raw = text; page.facts = f; page.main = f.main } catch (e) {} } }
  }
  // The numbers and the sign-ins live in this folder, which every update rewrites. The main agent is a file written in place, in a folder that says when it is born.
  FileView { path: page.kept + "/omarchy/agents/usage"; watchChanges: true; printErrors: false; preload: false; onFileChanged: page.look() }
  FileView { path: page.home + "/.config/omarchy/defaults"; watchChanges: true; printErrors: false; preload: false; onFileChanged: page.look() }
  FileView { path: page.home + "/.config/omarchy/defaults/agent"; watchChanges: true; printErrors: false; onFileChanged: { reload(); page.look() } }
  Follow { onChanged: page.look() }
  Component.onCompleted: Quickshell.execDetached(["omarchy-agent-usage-update", "--limits-only"])

  // ---- limits, in the words of the page. A window that has already renewed is empty again.
  function windows(list) {
    return (list || []).filter(function(l) { return Number(l.percent) >= 0 }).map(function(l) {
      var says = String(l.title || l.label || ""), low = says.toLowerCase(), hours = low.match(/(\d+)\s*-?\s*h(our)?s?\b/), at = new Date(String(l.resetsAt || "")).getTime()
      var kind = low.indexOf("month") >= 0 ? "month" : low.indexOf("week") >= 0 || low.indexOf("7-day") >= 0 ? "week" : ""
      var model = says.match(/^(.+) (Session|Weekly|Monthly)$/)
      var name = kind ? page.t(kind) : hours ? page.t("hours").replace("%1", hours[1]) : low.indexOf("session") >= 0 ? page.t("session") : says.replace(/\s*\(.*\)\s*/, "") || page.t("limit")
      var over = isFinite(at) && at <= Date.now()
      return { name: model ? page.t("model").replace("%1", model[1]).replace("%2", name.toLowerCase()) : name, used: over ? 0 : Math.min(1, Number(l.percent)), until: isFinite(at) && !over ? at : 0 }
    })
  }
  function moment(at) {
    var d = new Date(at), now = new Date(), hour = Qt.formatTime(d, "HH:mm"), days = Math.round((new Date(d.getFullYear(), d.getMonth(), d.getDate()) - new Date(now.getFullYear(), now.getMonth(), now.getDate())) / 86400000)
    var day = days === 0 ? page.t("today") : days === 1 ? page.t("tomorrow") : days === -1 ? page.t("yesterday") : days > 1 && days < 7 ? d.toLocaleDateString(place, "dddd").replace("-feira", "") : d.toLocaleDateString(place, page.t("date"))
    return page.t("at").replace("%1", day).replace("%2", hour)
  }

  // ---- doing. The command runs in the terminal of Omarchy's menu, and says here when it is over.
  property string busy: ""
  readonly property string told: kept + "/skerry/agents"
  function terminal(id, command) {
    busy = id; before = terminals; patience.restart()
    Quickshell.execDetached(["omarchy-launch-floating-terminal-with-presentation", "{ " + command + "; }; code=$?; mkdir -p " + kept + "/skerry; date +%s%N > " + told + "; ( exit $code )"])
  }
  function over() { if (busy === "") return; busy = ""; page.look() }
  FileView { path: page.told; watchChanges: true; printErrors: false; onFileChanged: { reload(); page.over() } }
  readonly property int terminals: ToplevelManager.toplevels.values.filter(function(w) { return w.appId === "org.omarchy.terminal" }).length
  // Others of the same kind may be open already: ours is the one that came after.
  property int before: 0
  onTerminalsChanged: if (terminals > before) patience.stop(); else over()
  // A terminal that never came.
  Timer { id: patience; interval: 12000; onTriggered: page.over() }

  // A first sign-in also brings the program when it is missing. The one with accounts of their own renews the one in use.
  function join(a) {
    if (a.join) return terminal(a.id, a.join)
    terminal(a.id, "omarchy-agent-account-add " + (a.several && a.again ? "--reauth " + a.again + " " : "") + a.login)
  }
  function install(a) { terminal(a.id, a.install || "omarchy-install-ai-cli " + a.id) }
  function open(a) { Quickshell.execDetached(["omarchy-agent", "--agent", a.id, "--app-id=org.omarchy." + a.id]) }
  function lead(id) { if (id === main) return; main = id; Quickshell.execDetached(["omarchy-default-agent", "--select", id]) }

  // ---- repairing
  readonly property var able: Object.keys(book.repair)
  readonly property var unable: ready.filter(function(a) { return able.indexOf(a.id) < 0 })
  readonly property string chosen: String(Look.prefs.repairAgent || "off")
  readonly property var fixer: chosen === "off" ? null : named(chosen === "main" ? main : chosen)
  readonly property string trouble: {
    if (!facts || chosen === "off") return ""
    if (!fixer) return t("repair.nobody")
    if (able.indexOf(fixer.id) < 0) return t("repair.cannot").replace("%1", fixer.name)
    return fixer.installed && fixer.state === "on" ? "" : t("repair.out").replace("%1", fixer.name)
  }
  property var last: null
  FileView {
    path: page.kept + "/skerry/crashes.json"
    watchChanges: true; printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try {
        var over = JSON.parse(text()).filter(function(c) { return c.fix && c.fix.state !== "queued" })
        page.last = over.sort(function(a, b) { return b.fix.at - a.fix.at })[0] || null
      } catch (e) {}
    }
  }

  component Head: Label { height: 34; leftPadding: 4; font.pixelSize: 12; color: Look.dim; verticalAlignment: Text.AlignBottom; bottomPadding: 6 }
  component Plain: Label { font.pixelSize: 11; color: Look.dim }
  component Button: Press {
    id: button
    property string text: ""
    width: word.implicitWidth + 28; height: 34; radius: 10; base: Look.fillHover; hover: Qt.lighter(Look.fillHover, 1.2)
    Label { id: word; anchors.centerIn: parent; text: button.text; font.pixelSize: 12 }
  }
  component Logo: Item {
    id: logo
    property var agent: null
    width: 26; height: 26
    Image { visible: !letter.visible; anchors.fill: parent; source: logo.agent && logo.agent.logo ? "file://" + logo.agent.logo : ""; sourceSize: Qt.size(96, 96); fillMode: Image.PreserveAspectFit; smooth: true; mipmap: true }
    Glyph { id: letter; visible: !!logo.agent && !!logo.agent.mark; anchors.centerIn: parent; text: logo.agent && logo.agent.mark || ""; font.family: "omarchy"; font.pixelSize: logo.height * 0.92 }
  }
  // One agent among several for the same job.
  component Pick: Press {
    id: pick
    property var agent: null
    property string text: agent ? agent.name : ""
    property bool on: false
    property bool able: true
    width: line.width + 24; height: 36; radius: 10; opacity: able ? 1 : 0.4; enabled: able
    base: on ? Look.fillHover : "transparent"; hover: on ? Look.fillHover : Look.fill
    Rectangle { anchors.fill: parent; radius: 10; color: "transparent"; border.width: pick.on ? 1.5 : 1; border.color: pick.on ? Look.accent : Look.line; Behavior on border.color { ColorAnimation { duration: 140 } } }
    Row {
      id: line
      anchors.centerIn: parent; spacing: 8
      Logo { visible: !!pick.agent; width: 17; height: 17; anchors.verticalCenter: parent.verticalCenter; agent: pick.agent }
      Label { text: pick.text; color: pick.on ? Look.text : Look.dim; anchors.verticalCenter: parent.verticalCenter }
    }
  }
  component Board: Rectangle {
    default property alias body: inside.data
    width: parent ? parent.width : 0; height: inside.height + 28; radius: 12; color: Look.fill
    Column { id: inside; x: 16; y: 14; width: parent.width - 32; spacing: 12 }
  }

  // ---- signed in
  Head { text: page.t("on") }
  Rectangle {
    visible: page.facts !== null && !page.linked.length
    width: parent.width; height: 74; radius: 12; color: Look.fill
    Column {
      x: 16; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 32; spacing: 4
      Label { text: page.t("none"); font.weight: Font.DemiBold }
      Plain { width: parent.width; text: page.t("none.note") }
    }
  }
  Repeater {
    model: page.linked.length
    Rectangle {
      id: card
      required property int index
      readonly property var agent: page.linked[index] || page.known[0]
      readonly property bool waiting: page.busy === agent.id
      width: page.width; height: body.height + 28; radius: 12; color: Look.fill
      Logo { x: 16; y: 16; agent: card.agent }
      Button {
        id: again
        anchors.right: parent.right; anchors.rightMargin: 12; y: 12
        visible: !!card.agent.login && !card.waiting; text: page.t("again")
        base: card.agent.state === "lapsed" ? Look.fillHover : "transparent"
        onClicked: page.join(card.agent)
      }
      Plain { visible: card.waiting; anchors.right: parent.right; anchors.rightMargin: 16; y: 12; height: 34; font.pixelSize: 12; text: page.t("waiting") }
      Column {
        id: body
        x: 58; y: 14; width: parent.width - 58 - 16; spacing: 12
        Column {
          spacing: 2; width: parent.width - 150
          Row {
            spacing: 9
            Label { id: name; text: card.agent.name; font.pixelSize: 14; font.weight: Font.DemiBold }
            Label { height: name.height; font.pixelSize: 12; color: Look.dim; text: card.agent.plan || "" }
          }
          Plain {
            width: parent.width; color: card.agent.state === "lapsed" ? Look.warn : Look.dim
            text: {
              if (card.agent.state === "lapsed") return page.t("lapsed")
              var does = [], fixes = page.fixer && page.fixer.id === card.agent.id && page.able.indexOf(card.agent.id) >= 0
              if (page.main === card.agent.id) does.push(page.t(fixes ? "does.both" : "does.main")); else if (fixes) does.push(page.t("does.repair")); else does.push(page.t("does.none"))
              if (card.agent.note) does.push(card.agent.note)
              return does.join(", ")
            }
          }
        }
        Column {
          visible: card.agent.limits.length > 0
          width: parent.width; spacing: 8
          Repeater {
            model: card.agent.limits.length
            Item {
              id: limit
              required property int index
              readonly property var says: card.agent.limits[index] || ({ name: "", used: 0, until: 0 })
              // In a narrow window the date goes under the bar.
              readonly property bool slim: width < 520
              readonly property int edge: slim ? 100 : 136
              width: parent.width; height: slim ? 32 : 16
              Label { width: limit.edge - 8; height: 16; font.pixelSize: 12; color: Look.dim; text: limit.says.name }
              Rectangle {
                id: track
                x: limit.edge; width: parent.width - x - (limit.slim ? 50 : 230); y: 5; height: 6; radius: 3; color: Look.fillHover
                Rectangle { visible: limit.says.used > 0; height: 6; radius: 3; width: Math.max(6, parent.width * grow.value); color: limit.says.used >= 0.9 ? Look.crit : limit.says.used >= 0.75 ? Look.warn : Look.accent }
                Spring { id: grow; target: limit.says.used; frequency: 18; damping: 0.9; rest: 0.002 }
              }
              Label { x: track.x + track.width + 10; width: 40; height: 16; horizontalAlignment: Text.AlignRight; font.pixelSize: 12; font.features: ({ tnum: 1 }); text: Math.round(limit.says.used * 100) + "%" }
              Plain { x: limit.slim ? limit.edge : parent.width - width; y: limit.slim ? 16 : 0; width: limit.slim ? parent.width - x : 166; height: 16; horizontalAlignment: limit.slim ? Text.AlignLeft : Text.AlignRight; text: limit.says.until ? page.t("renews").replace("%1", page.moment(limit.says.until)) : "" }
            }
          }
          Plain { visible: card.agent.stale > 0; text: page.t("stale").replace("%1", page.moment(card.agent.stale)) }
        }
      }
    }
  }

  // ---- what each one is for
  Head { visible: page.facts !== null; text: page.t("roles") }
  Board {
    visible: page.facts !== null
    Column {
      width: parent.width; spacing: 3
      Label { text: page.t("main") }
      Plain { width: parent.width; text: page.t("main.note") }
    }
    Flow {
      width: parent.width; spacing: 8; visible: page.ready.length > 0
      Pick { visible: page.main === "local"; agent: page.local; on: true }
      Repeater { model: page.ready.length; Pick { required property int index; agent: page.ready[index] || null; on: !!agent && page.main === agent.id; onClicked: page.lead(agent.id) } }
    }
    Plain { visible: !page.ready.length; text: page.t("main.nobody") }
  }
  Board {
    visible: page.facts !== null
    Column {
      width: parent.width; spacing: 3
      Label { text: page.t("repair") }
      Plain { width: parent.width; wrapMode: Text.Wrap; text: page.t("repair.note") }
    }
    Flow {
      width: parent.width; spacing: 8
      Pick { text: page.t("repair.off"); on: page.chosen === "off"; onClicked: Look.choose("repairAgent", "off") }
      Pick { text: page.t("repair.main"); on: page.chosen === "main"; onClicked: Look.choose("repairAgent", "main") }
      Repeater { model: page.able; Pick { required property string modelData; agent: page.named(modelData); able: !!agent && agent.installed; on: page.chosen === modelData; onClicked: Look.choose("repairAgent", modelData) } }
      Repeater { model: page.unable.length; Pick { required property int index; agent: page.unable[index] || null; able: false } }
    }
    Plain { width: parent.width; wrapMode: Text.Wrap; color: page.trouble ? Look.warn : Look.dim; text: page.trouble || page.t("repair.only") }
    Plain { width: parent.width; wrapMode: Text.Wrap; text: page.t("repair.sent") }
    Rectangle { width: parent.width; height: 1; color: Look.line }
    Item {
      width: parent.width; height: Math.max(34, story.height)
      Column {
        id: story
        anchors.verticalCenter: parent.verticalCenter; width: parent.width - history.width - 16; spacing: 3
        Label { width: parent.width; text: page.last ? page.t(page.last.fix.state === "working" ? "last.now" : "last").replace("%1", page.last.title).replace("%2", page.moment(page.last.fix.at * 1000)) : page.t("last.none") }
        Plain {
          visible: !!page.last; width: parent.width
          text: {
            if (!page.last) return ""
            var f = page.last.fix, how = words.t("t.cr.fix." + f.state)
            return f.state === "failed" || f.state === "working" || !f.cause ? how : how + ". " + f.cause
          }
        }
      }
      Button { id: history; anchors.right: parent.right; anchors.rightMargin: -4; anchors.verticalCenter: parent.verticalCenter; text: page.t("history"); onClicked: Quickshell.execDetached([page.home + "/.local/bin/skerry-tasks", "crashes"]) }
    }
  }

  // ---- the rest
  property bool unfolded: false
  readonly property bool wide: unfolded || (facts !== null && !linked.length)
  Press {
    visible: page.facts !== null; width: parent.width; height: 40; radius: 12; hover: Look.fill
    onClicked: page.unfolded = !page.wide
    enabled: page.linked.length > 0
    Label { x: 4; height: parent.height; font.pixelSize: 12; color: Look.dim; text: page.t("others").replace("%1", page.others.length) }
    Glyph { visible: page.linked.length > 0; anchors.right: parent.right; anchors.rightMargin: 14; height: parent.height; text: "󰅀"; font.pixelSize: 16; color: Look.dim; rotation: fold.value; Spring { id: fold; target: page.wide ? 180 : 0; frequency: 24; damping: 0.8; rest: 0.5 } }
  }
  Rectangle {
    id: rest
    visible: height > 1
    width: parent.width; radius: 12; color: Look.fill; clip: true
    height: opening.value * shelf.height
    Spring { id: opening; target: page.facts !== null && page.wide ? 1 : 0; frequency: 22; damping: 0.9; rest: 0.002 }
    Column {
      id: shelf
      width: parent.width
      Repeater {
        model: page.others.length
        Item {
          id: spare
          required property int index
          readonly property var agent: page.others[index] || page.known[0]
          readonly property bool waiting: page.busy === agent.id
          width: shelf.width; height: 56
          Rectangle { visible: spare.index > 0; x: 58; width: parent.width - x; height: 1; color: Look.line }
          Logo { x: 17; width: 24; height: 24; anchors.verticalCenter: parent.verticalCenter; agent: spare.agent; opacity: spare.agent.installed ? 1 : 0.62 }
          Column {
            x: 58; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 58 - 150; spacing: 2
            Label { text: spare.agent.name }
            Plain { width: parent.width; text: spare.waiting ? page.t("waiting") : page.t("is." + spare.agent.state + (spare.agent.state === "away" && spare.agent.login ? ".login" : "")) }
          }
          Button {
            visible: !spare.waiting
            anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
            readonly property string does: spare.agent.login ? "connect" : spare.agent.installed ? "open" : "install"
            text: page.t(does)
            onClicked: does === "connect" ? page.join(spare.agent) : does === "open" ? page.open(spare.agent) : page.install(spare.agent)
          }
        }
      }
    }
  }
}
