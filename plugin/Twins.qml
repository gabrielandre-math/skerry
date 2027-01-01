import QtQuick
import "."

// Two of one name: both are shown, with what tells them apart, and the answer can be for all the others.
// Asked in the window of the files and on the desktop.
Item {
  id: twins
  // Who knows the words: t(key), bytes(n), when(ms) and count(n).
  required property var says
  property var ask: null
  // What is shown stays until the card has left.
  property var page: ({ name: "", from: {}, to: {}, left: 0 })
  property bool all: false
  readonly property alias first: both
  signal said(string word, bool all)
  onAskChanged: if (ask) { if (page.job !== ask.job) all = false; page = ask }
  height: words.height + 92
  function say(w) { said(w, all) }

  component Side: Press {
    id: half
    property var it: ({})
    property var other: ({})
    property string title: ""
    property string answer: "both"
    width: (words.width - 10) / 2; height: 148; radius: 14; base: Look.fill
    onClicked: twins.say(answer)
    Label { x: 12; y: 9; width: parent.width - 24; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 11; color: Look.dim; text: half.title }
    FileFace { anchors.horizontalCenter: parent.horizontalCenter; y: 31; width: 68; height: 64; pixels: 96; entry: half.it.path ? { path: half.it.path, name: half.it.path.split("/").pop(), dir: half.it.dir === true } : null }
    Label { y: 102; width: parent.width; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 12; font.weight: !half.it.dir && half.it.size > half.other.size ? Font.DemiBold : Font.Normal; text: half.it.dir ? twins.says.t("folder") : twins.says.bytes(half.it.size || 0) }
    Label { y: 121; width: parent.width; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 11; font.weight: half.it.time > half.other.time ? Font.DemiBold : Font.Normal; color: half.it.time > half.other.time ? Look.text : Look.dim; text: half.it.time ? twins.says.when(half.it.time) + (half.it.time > half.other.time ? ", " + twins.says.t("fm.newer") : "") : "" }
  }
  Column {
    id: words
    x: 22; y: 22; width: parent.width - 44; spacing: 12
    Label { width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 3; font.pixelSize: 15; font.weight: Font.DemiBold; text: twins.says.t(twins.page.merge ? "fm.clash.folder" : "fm.clash").arg(twins.page.name) }
    Row {
      spacing: 10
      Side { title: twins.says.t("fm.clash.here"); it: twins.page.to || {}; other: twins.page.from || {}; answer: "skip" }
      Side { title: twins.says.t(twins.page.moves ? "fm.clash.moved" : "fm.clash.copied"); it: twins.page.from || {}; other: twins.page.to || {}; answer: twins.page.replace === false ? "both" : "replace" }
    }
    Tickbox { visible: twins.page.left > 0; width: parent.width; on: twins.all; text: twins.page.left === 1 ? twins.says.t("fm.clash.all.one") : twins.says.t("fm.clash.all").arg(twins.says.count(twins.page.left)); onClicked: twins.all = !twins.all }
  }
  Row {
    anchors.right: parent.right; anchors.rightMargin: 20; anchors.bottom: parent.bottom; anchors.bottomMargin: 18; spacing: 8
    Answer { id: skip; text: twins.says.t("fm.skip"); onClicked: twins.say("skip"); KeyNavigation.right: both; KeyNavigation.tab: both }
    Answer { id: both; text: twins.says.t("fm.both"); onClicked: twins.say("both"); KeyNavigation.left: skip; KeyNavigation.right: over; KeyNavigation.tab: over }
    Answer { id: over; text: twins.says.t(twins.page.merge ? "fm.merge" : "fm.replace"); main: true; can: twins.page.replace !== false; onClicked: twins.say("replace"); KeyNavigation.left: both; KeyNavigation.tab: skip }
  }
}
