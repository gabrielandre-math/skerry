import QtQuick
import Quickshell
import Quickshell.Io
import "."

// A connector of this computer on the wallpaper: what waits for the person there, and what came, one by one, as it comes.
Item {
  id: gadget
  property string link: ""
  property bool preview: false
  property bool seen: true
  signal wanted()
  readonly property var about: Services.of(link)
  readonly property bool signed: data_.state !== "login"
  property var data_: ({ state: "", counts: [], items: [], waiting: [] })
  property bool everything: false
  // What arrived after the last time the person was over this card.
  property real until: 0
  FileView {
    id: kept
    path: gadget.link ? Services.state + "connectors/" + gadget.link + ".json" : ""; watchChanges: true; printErrors: false; onFileChanged: reload()
    onLoaded: { try { var v = JSON.parse(text()); if (v && v.items) { gadget.arrive(v); gadget.data_ = v } } catch (e) {} }
  }
  // A folder that was not there yet is not watched.
  Timer { interval: 5000; repeat: true; running: gadget.link !== "" && !kept.loaded && gadget.visible; onTriggered: kept.reload() }
  FileView { id: mark; path: gadget.link ? Services.state + "connectors/" + gadget.link + ".seen" : ""; printErrors: false; atomicWrites: true; onLoaded: gadget.until = parseInt(text()) || 0 }
  property var born: ({})
  function arrive(v) {
    if (!data_.at) return
    var had = {}, now = Date.now(), b = {}; data_.items.forEach(function(i) { had[i.id] = true })
    v.items.forEach(function(i) { if (!had[i.id]) b[i.id] = now }); born = b
  }
  function look() { var n = Math.floor(Date.now() / 1000); if (preview || n - until < 20) return; until = n; mark.setText(String(n)) }
  HoverHandler { id: over; onHoveredChanged: if (!hovered && stayed.done) gadget.look(); else if (hovered) { stayed.done = false; stayed.restart() } }
  Timer { id: stayed; property bool done: false; interval: 700; onTriggered: done = true }

  readonly property var rows: {
    var own = data_.items.filter(function(i) { return gadget.everything || i.mine }), ids = {}
    own.forEach(function(i) { ids[i.url] = true })
    // What waits fills the room that the news leave.
    return own.slice(0, 3).concat(gadget.everything ? [] : (data_.waiting || []).filter(function(i) { return !ids[i.url] })).slice(0, 3)
  }
  readonly property int fresh: data_.items.filter(function(i) { return i.mine && i.at > gadget.until }).length
  function ago(at) {
    if (!at) return ""
    var s = Math.max(0, Store.now.getTime() / 1000 - at)
    return s < 90 ? Store.t("g.link.now") : s < 3600 ? Math.round(s / 60) + " min" : s < 86400 ? Math.round(s / 3600) + " h" : s < 86400 * 7 ? Math.round(s / 86400) + " d" : Qt.formatDate(new Date(at * 1000), Look.shortDay)
  }
  function go(url) { if (/^https:\/\//.test(url || "")) Quickshell.execDetached(["xdg-open", url]) }
  function pressed() { look(); go(data_.url) }
  function renew() { if (beat.running || preview) return; beat.running = true }
  Process { id: beat; command: [Quickshell.env("HOME") + "/.local/share/skerry/skerry-core", "team", "assistant", "beat", gadget.link] }
  readonly property var offers: [["󰑐", Store.t("g.link.renew"), renew], ["󰏌", Store.t("g.link.open").replace("%1", about.name || ""), pressed]]
  implicitHeight: signed ? 118 + (rows.length ? rows.length * 48 : 44) + 12 : 136

  // ---- whose it is, and of when
  ServiceMark { x: 17; y: 14; size: 22; service: gadget.link }
  Label { x: 48; y: 15; height: 20; text: gadget.about.name || ""; font.pixelSize: 14; font.weight: Font.DemiBold }
  Rectangle {
    id: bubble
    x: 56 + title.width; y: 15; height: 20; width: Math.max(20, n.implicitWidth + 12); radius: 10; color: Look.accent
    TextMetrics { id: title; text: gadget.about.name || ""; font.family: Look.font; font.pixelSize: 14; font.weight: Font.DemiBold }
    visible: scale > 0.02; scale: pop.value
    Spring { id: pop; target: gadget.fresh > 0 && gadget.signed ? 1 : 0; kind: Pace.pop; rest: 0.005 }
    Label { id: n; anchors.centerIn: parent; text: gadget.fresh > 9 ? "9+" : gadget.fresh || ""; font.pixelSize: 11; font.weight: Font.Bold; color: Look.accentText; font.features: ({ tnum: 1 }) }
  }
  Beat { visible: beat.running; anchors.right: parent.right; anchors.rightMargin: 20; y: 22 }
  Press {
    visible: !beat.running && gadget.signed; anchors.right: parent.right; anchors.rightMargin: 10; y: 11; width: when.implicitWidth + 18; height: 28; radius: 9; activeFocusOnTab: !gadget.preview; onClicked: gadget.renew()
    Label { id: when; anchors.centerIn: parent; font.pixelSize: 11; color: gadget.data_.state === "silent" ? Look.warn : Look.dim; text: gadget.data_.state === "silent" ? Store.t("g.link.silent") : gadget.ago(gadget.data_.at) }
  }

  // ---- not signed in
  Label { visible: !gadget.signed; x: 18; y: 48; width: parent.width - 36; wrapMode: Text.Wrap; elide: Text.ElideNone; font.pixelSize: 13; color: Look.dim; text: Store.t("g.link.login").replace("%1", gadget.about.name || "") }
  Press {
    visible: !gadget.signed; x: 18; y: parent.height - 50; width: enter.implicitWidth + 30; height: 34; radius: 11; activeFocusOnTab: !gadget.preview; base: Look.accent; hover: Qt.lighter(Look.accent, 1.08); onClicked: Services.enter(gadget.link)
    Label { id: enter; anchors.centerIn: parent; text: Store.t("g.link.enter"); font.weight: Font.Medium; color: Look.accentText }
  }

  // ---- how many of each
  Row {
    visible: gadget.signed
    x: 10; y: 46; width: parent.width - 20
    Repeater {
      model: gadget.data_.counts
      Press {
        id: tile
        required property var modelData
        width: parent.width / Math.max(1, gadget.data_.counts.length); height: 58; radius: 14; activeFocusOnTab: !gadget.preview; onClicked: { gadget.look(); gadget.go(modelData.url) }
        // The number runs to where it goes.
        Spring { id: run; target: tile.modelData.n; kind: Pace.fill; rest: 0.4 }
        Label { x: 8; y: 5; height: 28; text: Math.round(run.value); font.family: Look.display; font.pixelSize: 24; font.weight: Font.DemiBold; color: tile.modelData.n && !tile.modelData.all ? Look.text : Look.dim; font.features: ({ tnum: 1 }) }
        Label { x: 8; y: 34; width: parent.width - 12; height: 16; text: tile.modelData.name; font.pixelSize: 11; color: Look.dim }
      }
    }
  }

  // ---- what came, the newest first
  Label { visible: gadget.signed && !gadget.rows.length; x: 18; y: 112; height: 40; width: parent.width - 36; color: Look.dim; text: Store.t(gadget.data_.state ? "g.link.none" : "g.link.first") }
  Column {
    visible: gadget.signed
    x: 10; y: 110; width: parent.width - 20
    Repeater {
      model: ScriptModel { values: gadget.rows; objectProp: "id" }
      Press {
        id: row
        required property var modelData
        readonly property bool isNew: modelData.mine === true && modelData.at > gadget.until
        readonly property string who: modelData.who || ""
        width: parent.width; height: 48; radius: 13; activeFocusOnTab: !gadget.preview
        onClicked: { gadget.look(); gadget.go(modelData.url) }
        // One that has just come slides in, with a light that goes out.
        property bool came: !!gadget.born[modelData.id]
        opacity: Math.min(1, slip.value * 1.4); transform: Translate { y: (1 - slip.value) * -22 }
        Spring { id: slip; target: 1; kind: Pace.arrive; rest: 0.004; Component.onCompleted: if (row.came) { jump(0); running = true } else jump(1) }
        Rectangle { id: glow; anchors.fill: parent; radius: 13; color: Look.accent; opacity: 0; NumberAnimation on opacity { running: row.came; from: 0.3; to: 0; duration: 2600; easing.type: Easing.OutCubic } }
        Rectangle {
          x: 8; anchors.verticalCenter: parent.verticalCenter; width: 28; height: 28; radius: 14; color: Look.fill
          Label { anchors.centerIn: parent; text: row.who ? row.who.split(" ").map(function(w) { return w.charAt(0) }).join("").slice(0, 2).toUpperCase() : (gadget.about.name || "").charAt(0); font.pixelSize: 11; font.weight: Font.DemiBold; color: Look.dim }
          Rectangle { visible: row.isNew; anchors { right: parent.right; top: parent.top; margins: -1 } width: 9; height: 9; radius: 4.5; color: Look.accent }
        }
        Label { x: 46; y: 6; height: 18; width: (ask.visible ? ask.x : time.x) - x - 8; text: row.modelData.title; font.pixelSize: 13; font.weight: row.isNew ? Font.DemiBold : Font.Medium }
        Label { x: 46; y: 24; height: 17; width: parent.width - x - 12 - (ask.visible ? 34 : 0); text: row.modelData.line || ""; font.pixelSize: 12; color: Look.dim }
        Label { id: time; visible: !ask.visible; anchors.right: parent.right; anchors.rightMargin: 10; y: 7; height: 16; text: gadget.ago(row.modelData.at); font.pixelSize: 11; color: Look.faint; font.features: ({ tnum: 1 }) }
        Press {
          id: ask
          visible: (row.hovered || hovered) && Services.on && !gadget.preview
          anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter; width: 32; height: 32; radius: 10; activeFocusOnTab: !gadget.preview; base: Look.fill
          onClicked: { gadget.look(); Services.chosen = Object.assign({ service: gadget.link, ask: "" }, row.modelData); gadget.wanted() }
          Sigil { anchors.centerIn: parent; size: 17 }
        }
      }
    }
  }
}
