import QtQuick
import "Kit"

// Two of one name: both are shown, with what tells them apart, and the answer can be for all the others.
FileSheet {
  id: clash
  required property var app
  required property var works
  readonly property var ask: works.asks.length ? works.asks[0] : null
  property var page: ({ name: "", from: {}, to: {}, left: 0 })
  property bool all: false
  property int turn: 0
  onAskChanged: if (ask) { if (page.job !== ask.job) all = false; page = ask; turn++ }
  open: ask !== null
  wide: 460; tall: words.height + 92
  first: both
  onDismissed: works.answer("stop", false)
  function say(w) { works.answer(w, all) }
  component Side: Press {
    id: half
    property var it: ({})
    property var other: ({})
    property string title: ""
    property string answer: "both"
    width: (words.width - 10) / 2; height: 148; radius: 14; base: Look.fill
    onClicked: clash.say(answer)
    Label { x: 12; y: 9; width: parent.width - 24; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 11; color: Look.dim; text: half.title }
    FileFace { anchors.horizontalCenter: parent.horizontalCenter; y: 31; width: 68; height: 64; pixels: 96; home: clash.app.home; entry: half.it.path ? { path: half.it.path, name: half.it.path.split("/").pop(), dir: half.it.dir === true } : null }
    Label { y: 102; width: parent.width; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 12; font.weight: !half.it.dir && half.it.size > half.other.size ? Font.DemiBold : Font.Normal; text: half.it.dir ? clash.app.t("folder") : clash.app.bytes(half.it.size || 0) }
    Label { y: 121; width: parent.width; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 11; font.weight: half.it.time > half.other.time ? Font.DemiBold : Font.Normal; color: half.it.time > half.other.time ? Look.text : Look.dim; text: half.it.time ? clash.app.when(half.it.time) + (half.it.time > half.other.time ? ", " + clash.app.t("fm.newer") : "") : "" }
  }
  Column {
    id: words
    x: 22; y: 22; width: parent.width - 44; spacing: 12
    Label { width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 3; font.pixelSize: 15; font.weight: Font.DemiBold; text: clash.app.t(clash.page.merge ? "fm.clash.folder" : "fm.clash").arg(clash.page.name) }
    Row {
      spacing: 10
      Side { title: clash.app.t("fm.clash.here"); it: clash.page.to || {}; other: clash.page.from || {}; answer: "skip" }
      Side { title: clash.app.t(clash.page.moves ? "fm.clash.moved" : "fm.clash.copied"); it: clash.page.from || {}; other: clash.page.to || {}; answer: clash.page.replace === false ? "both" : "replace" }
    }
    Pieces.Tick { visible: clash.page.left > 0; width: parent.width; on: clash.all; text: clash.page.left === 1 ? clash.app.t("fm.clash.all.one") : clash.app.t("fm.clash.all").arg(clash.app.count(clash.page.left)); onClicked: clash.all = !clash.all }
  }
  Row {
    anchors.right: parent.right; anchors.rightMargin: 20; anchors.bottom: parent.bottom; anchors.bottomMargin: 18; spacing: 8
    FileSheet.Key { id: skip; text: clash.app.t("fm.skip"); onClicked: clash.say("skip"); KeyNavigation.right: both; KeyNavigation.tab: both }
    FileSheet.Key { id: both; text: clash.app.t("fm.both"); onClicked: clash.say("both"); KeyNavigation.left: skip; KeyNavigation.right: over; KeyNavigation.tab: over }
    FileSheet.Key { id: over; text: clash.app.t(clash.page.merge ? "fm.merge" : "fm.replace"); main: true; can: clash.page.replace !== false; onClicked: clash.say("replace"); KeyNavigation.left: both; KeyNavigation.tab: skip }
  }
}
