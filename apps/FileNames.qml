import QtQuick
import QtQuick.Controls.Basic as C
import "Kit"

// Many names at once: a part changed for another, something added, or one name with numbers. What each becomes is shown before.
FileSheet {
  id: many
  required property var app
  property var list: []
  property int way: 0
  open: list.length > 0
  wide: 520; tall: 418
  first: way === 0 ? find.input : way === 1 ? add.input : base.input
  onDismissed: app.naming = []
  onOpenChanged: if (open) { find.text = ""; put.text = ""; add.text = ""; base.text = shared(); base.input.selectAll(); from.text = "1" }
  // What the names begin with, when they have something in common; the name of the folder otherwise.
  function shared() { var l = list.map(function(e) { return parts(e)[0] }), s = l[0] || ""; l.forEach(function(n) { while (n.indexOf(s) !== 0) s = s.slice(0, -1) }); s = s.replace(/[\s\d_(.-]+$/, ""); return s.length > 2 ? s : app.title(app.path) }
  function parts(e) { var n = e.name, d = e.dir ? -1 : /\.tar\.\w+$/.test(n) ? n.lastIndexOf(".tar.") : n.lastIndexOf("."); return d > 0 ? [n.slice(0, d), n.slice(d)] : [n, ""] }
  property var kept: []
  onListChanged: if (list.length) kept = list
  readonly property var now: {
    var start = Math.max(0, parseInt(from.text) || 0), width = Math.max(2, String(start + kept.length - 1).length), f = find.text
    return kept.map(function(e, i) {
      var p = parts(e), n = String(start + i)
      while (n.length < width) n = "0" + n
      if (way === 0) return f ? p[0].split(f).join(put.text) + p[1] : e.name
      if (way === 1) return add.text ? (after.at ? p[0] + add.text : add.text + p[0]) + p[1] : e.name
      return base.text ? base.text + " " + n + p[1] : e.name
    })
  }
  // Empty, with a bar, repeated among them, or taken by one that stays.
  readonly property var bad: {
    var seen = {}, here = {}, own = {}, out = {}
    now.forEach(function(n) { seen[n] = (seen[n] || 0) + 1 })
    kept.forEach(function(e) { own[e.name] = true })
    app.entries.forEach(function(e) { if (!own[e.name]) here[e.name] = true })
    now.forEach(function(n, i) { if (n.trim() === "" || n === "." || n === ".." || n.indexOf("/") >= 0 || seen[n] > 1 || here[n]) out[i] = true })
    return out
  }
  readonly property int wrong: Object.keys(bad).length
  readonly property int changed: now.filter(function(n, i) { return kept[i] && n !== kept[i].name }).length
  function go() { if (!changed || wrong) return; var args = ["names"]; kept.forEach(function(e, i) { if (now[i] !== e.name) args.push(e.path, now[i]) }); app.naming = []; app.renameMany(args, changed) }
  Label { x: 24; y: 22; width: parent.width - 48; font.pixelSize: 16; font.weight: Font.DemiBold; text: many.app.t("fm.names").arg(many.app.count(many.kept.length)) }
  FileSheet.Ways { x: 24; y: 56; width: parent.width - 48; names: [many.app.t("fm.names.swap"), many.app.t("fm.names.add"), many.app.t("fm.names.count")]; at: many.way; onChosen: function(i) { many.way = i; Qt.callLater(function() { many.first.forceActiveFocus() }) } }
  Item {
    x: 24; y: 100; width: parent.width - 48; height: 36
    Row { visible: many.way === 0; spacing: 8; Field { id: find; width: 232; height: 36; size: 13; hint: many.app.t("fm.names.find"); onAccepted: many.go(); input.KeyNavigation.tab: put.input } Field { id: put; width: 232; height: 36; size: 13; hint: many.app.t("fm.names.put"); onAccepted: many.go(); input.KeyNavigation.tab: find.input } }
    Row { visible: many.way === 1; spacing: 8; Field { id: add; width: 232; height: 36; size: 13; hint: many.app.t("fm.names.text"); onAccepted: many.go() } FileSheet.Ways { id: after; width: 232; height: 36; names: [many.app.t("fm.names.before"), many.app.t("fm.names.after")]; at: 1; onChosen: function(i) { at = i } } }
    Row { visible: many.way === 2; spacing: 8; Field { id: base; width: 332; height: 36; size: 13; hint: many.app.t("fm.names.base"); onAccepted: many.go(); input.KeyNavigation.tab: from.input } Field { id: from; width: 132; height: 36; size: 13; hint: many.app.t("fm.names.from"); input.validator: IntValidator { bottom: 0; top: 999999 } onAccepted: many.go(); input.KeyNavigation.tab: base.input } }
  }
  Rectangle {
    x: 24; y: 148; width: parent.width - 48; height: 198; radius: 12; color: Look.fill
    ListView {
      id: roll
      anchors.fill: parent; anchors.margins: 6; clip: true; model: many.kept.length; interactive: false
      Reel { flick: roll }
      C.ScrollBar.vertical: Rail {}
      delegate: Item {
        id: pair
        required property int index
        readonly property string was: many.kept[index] ? many.kept[index].name : ""
        readonly property string will: many.now[index] || ""
        readonly property bool wrong: many.bad[index] === true
        width: roll.width; height: 27
        Label { x: 8; width: parent.width / 2 - 26; height: parent.height; font.pixelSize: 12; color: Look.dim; elide: Text.ElideMiddle; text: pair.was }
        Glyph { x: parent.width / 2 - 12; width: 14; height: parent.height; text: "󰁔"; font.pixelSize: 11; color: Look.faint; opacity: pair.will !== pair.was ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Pace.tint } } }
        Label { x: parent.width / 2 + 10; width: parent.width / 2 - 20; height: parent.height; font.pixelSize: 12; elide: Text.ElideMiddle; color: pair.wrong ? Look.crit : pair.will !== pair.was ? Look.text : Look.faint; text: pair.will || "?"; Behavior on color { ColorAnimation { duration: Pace.tint } } }
      }
    }
  }
  Label { x: 24; anchors.bottom: parent.bottom; anchors.bottomMargin: 20; height: 34; width: parent.width - 260; font.pixelSize: 12; color: Look.crit; text: many.wrong ? many.app.t("fm.names.bad") : "" }
  Row {
    anchors.right: parent.right; anchors.rightMargin: 20; anchors.bottom: parent.bottom; anchors.bottomMargin: 20; spacing: 8
    FileSheet.Key { text: many.app.t("cancel"); onClicked: many.app.naming = [] }
    FileSheet.Key { text: many.app.t("rename"); main: true; can: many.changed > 0 && !many.wrong; onClicked: many.go() }
  }
}
