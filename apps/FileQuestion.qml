import QtQuick
import Quickshell.Io
import "Kit"

// The question before what has no way back. For the trash it counts, while one reads, how much there is in it.
FileSheet {
  id: asks
  required property var app
  // { title, note, yes, crit, run, count: arguments of a count } or null
  property var what: null
  property var page: ({ title: "", note: "", yes: "" })
  property string counted: ""
  onWhatChanged: if (what) { page = what; counted = ""; counter.running = false; if (what.count) { counter.command = [app.tool, "folders"].concat(what.count); counter.running = true } }
  open: what !== null
  wide: 400; tall: words.height + 100
  first: no
  onDismissed: app.question = null
  Process {
    id: counter
    stdout: SplitParser { onRead: function(l) { try { var d = JSON.parse(l); var n = d.items !== undefined ? d.items : d.files + d.folders; asks.counted = (n === 1 ? asks.app.t("item") : asks.app.t("items").arg(asks.app.count(n))) + ", " + asks.app.bytes(d.size) } catch (e) {} } }
  }
  Column {
    id: words
    x: 24; y: 24; width: parent.width - 48; spacing: 8
    Label { width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 4; font.pixelSize: 16; font.weight: Font.DemiBold; text: asks.page.title }
    Label { visible: !!asks.page.count; width: parent.width; font.pixelSize: 13; font.features: ({ tnum: 1 }); text: asks.counted || asks.app.t("p.counting") }
    Label { width: parent.width; wrapMode: Text.WordWrap; elide: Text.ElideNone; color: Look.dim; text: asks.page.note }
  }
  Row {
    anchors.right: parent.right; anchors.rightMargin: 20; anchors.bottom: parent.bottom; anchors.bottomMargin: 20; spacing: 8
    FileSheet.Key { id: no; text: asks.app.t("cancel"); onClicked: asks.app.question = null; KeyNavigation.right: yes; KeyNavigation.tab: yes }
    FileSheet.Key { id: yes; text: asks.page.yes; crit: asks.page.crit !== false; main: !crit; onClicked: { var w = asks.what; asks.app.question = null; if (w) w.run() } KeyNavigation.left: no; KeyNavigation.tab: no }
  }
}
