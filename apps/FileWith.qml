import QtQuick
import QtQuick.Controls.Basic as C
import Quickshell
import Quickshell.Io
import "Kit"

// The programs a file can be opened with: those that say they know it first, and the others under them.
FileSheet {
  id: pick
  required property var app
  property var files: []
  property var info: ({ mime: [], usual: "", apps: [] })
  property bool always: false
  property int at: 0
  property var kept: []
  open: files.length > 0
  wide: 440; tall: 480
  first: find.input
  onDismissed: app.choosing = []
  onFilesChanged: if (files.length) { kept = files; find.text = ""; always = false; at = 0; info = { mime: [], usual: "", apps: [] }; who.command = [app.tool, "folders", "programs"].concat(files); who.running = true }
  Process { id: who; stdout: StdioCollector { onStreamFinished: try { pick.info = JSON.parse(text) } catch (e) {} } }
  readonly property var rows: {
    if (!open && !kept.length) return []
    var q = find.text.trim().toLowerCase(), have = {}, out = [], all = DesktopEntries.applications.values
    var fits = function(e) { return !q || e.name.toLowerCase().indexOf(q) >= 0 || (e.genericName || "").toLowerCase().indexOf(q) >= 0 }
    info.apps.forEach(function(id) { var e = app.program(id); if (e && !have[e.id] && fits(e)) { have[e.id] = true; out.push({ e: e, file: id, known: true }) } })
    all.filter(function(e) { return !e.noDisplay && !have[e.id] && fits(e) }).sort(function(a, b) { return a.name.localeCompare(b.name) }).forEach(function(e) { out.push({ e: e, file: e.id + ".desktop", known: false }) })
    return out
  }
  onRowsChanged: at = 0
  function go(i) { var r = rows[i]; if (!r) return; var f = kept, m = info.mime, keep = always; app.choosing = []; app.openWith(r.file, f); if (keep) app.setUsual(r.file, m) }
  Label { x: 22; y: 20; width: parent.width - 44; font.pixelSize: 16; font.weight: Font.DemiBold; elide: Text.ElideMiddle; text: pick.kept.length === 1 ? pick.app.t("fm.with.one").arg(pick.kept[0].split("/").pop()) : pick.app.t("fm.with.many").arg(pick.app.count(pick.kept.length)) }
  Field {
    id: find
    x: 20; y: 54; width: parent.width - 40; height: 36; icon: "󰍉"; size: 13; hint: pick.app.t("fm.with.find")
    onAccepted: pick.go(pick.at)
    input.Keys.onDownPressed: { pick.at = Math.min(pick.rows.length - 1, pick.at + 1); wheel.see(pick.at * 40, 40) }
    input.Keys.onUpPressed: { pick.at = Math.max(0, pick.at - 1); wheel.see(pick.at * 40, 40) }
  }
  ListView {
    id: roll
    x: 14; y: 100; width: parent.width - 28; height: parent.height - 100 - 102; clip: true; interactive: false
    model: pick.rows.length
    Reel { id: wheel; flick: roll }
    C.ScrollBar.vertical: Rail {}
    delegate: Press {
      id: line
      required property int index
      readonly property var r: pick.rows[index] || null
      width: roll.width; height: 40; radius: 10; activeFocusOnTab: false; base: pick.at === index ? Look.fillHover : "transparent"; hover: pick.at === index ? Look.fillHover : Look.fill
      onClicked: if (pick.at === index) pick.go(index); else pick.at = index
      Glyph { visible: face.source == ""; x: 10; y: 8; width: 24; height: 24; text: "󰏗"; font.pixelSize: 18; color: Look.dim }
      Crisp { id: face; x: 10; y: 8; width: 24; height: 24; pixels: 48; source: line.r ? pick.app.iconOf(line.r.e.icon) : "" }
      Label { x: 46; width: parent.width - 56 - (usual.visible ? usual.implicitWidth + 12 : 0); height: parent.height; text: line.r ? line.r.e.name : "" }
      Label { id: usual; visible: !!line.r && line.r.file === pick.info.usual; anchors.right: parent.right; anchors.rightMargin: 14; height: parent.height; font.pixelSize: 11; color: Look.dim; text: pick.app.t("fm.with.usual") }
    }
  }
  Label { visible: !pick.rows.length; x: roll.x; y: roll.y + 40; width: roll.width; horizontalAlignment: Text.AlignHCenter; color: Look.dim; text: pick.app.t("nothing") }
  Rectangle { x: 0; y: parent.height - 101; width: parent.width; height: 1; color: Look.line }
  Pieces.Tick { x: 16; y: parent.height - 94; width: parent.width - 32; on: pick.always; text: pick.app.t("fm.with.always").arg(pick.kept.length ? pick.app.kindOf({ name: pick.kept[0].split("/").pop(), dir: false }) : ""); onClicked: pick.always = !pick.always }
  Row {
    anchors.right: parent.right; anchors.rightMargin: 20; anchors.bottom: parent.bottom; anchors.bottomMargin: 18; spacing: 8
    FileSheet.Key { text: pick.app.t("cancel"); onClicked: pick.app.choosing = [] }
    FileSheet.Key { text: pick.app.t("open"); main: true; can: pick.rows.length > 0; onClicked: pick.go(pick.at) }
  }
}
