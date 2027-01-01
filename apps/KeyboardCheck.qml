import QtQuick
import "Kit"
import "caps.js" as Caps

// Which keyboard this is, from the keyboard itself: five keys that are in other places, or are not there, on each size.
Column {
  id: check
  property var t: function(k) { return k }
  property string size: ""
  property string kind: ""
  property bool own: false
  property var said: ({})
  property bool asking: false
  readonly property string now: asking ? Caps.question(said) : ""
  readonly property int step: Object.keys(said).length
  signal found(string size, string kind)
  spacing: 12
  function begin() { said = ({}); asking = true; ear.forceActiveFocus() }
  function hear(code) {
    var s = Object.assign({}, said); s[now] = code; said = s
    if (Caps.question(s) !== "") return
    asking = false; var v = Caps.verdict(s); found(own ? "lap" : v[0], v[1])
  }
  Item {
    id: ear
    property int last: 0
    Keys.onShortcutOverride: function(e) { if (check.asking) e.accepted = true }
    Keys.onPressed: function(e) { if (!check.asking) return; e.accepted = true; if (!e.isAutoRepeat) last = Caps.typed(e.nativeScanCode) || -1 }
    // On the way up, so that a key that is held does not answer two questions.
    Keys.onReleased: function(e) { if (!check.asking || e.isAutoRepeat || !last) return; e.accepted = true; var c = last; last = 0; check.hear(c) }
    // The window may lose the keyboard for an instant, as when a wireless one comes back: that does not end it.
    onFocusChanged: if (!focus) check.asking = false
  }
  Item {
    width: parent.width; height: Math.max(38, words.height)
    Column {
      id: words
      anchors.verticalCenter: parent.verticalCenter; width: parent.width - act.width - 16; spacing: 2
      Label { width: parent.width; font.weight: Font.DemiBold; text: check.t(check.asking ? "ask." + check.now : "check") }
      Pieces.Plain { width: parent.width; wrapMode: Text.Wrap; text: check.asking ? check.t("ask.step").replace("%1", check.step + 1).replace("%2", check.said.under !== undefined && check.said.under !== 53 ? 4 : 5) : check.t("check.note") }
    }
    Pieces.Button { id: act; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: check.t(check.asking ? "hear.stop" : "check.go"); onClicked: if (check.asking) check.asking = false; else check.begin() }
  }
  Entry { visible: !check.asking && !check.own; title: check.t("size"); Segments { size: 12; pad: check.width < 560 ? 10 : 20; options: ["60", "65", "75", "tkl", "96", "full"].map(function(s) { return [s, check.t("size." + s)] }); value: check.size; onChosen: function(to) { check.found(to, check.kind) } } }
  Entry { visible: !check.asking; title: check.t("kind"); note: check.t("kind.note." + check.kind); Segments { size: 12; pad: check.width < 560 ? 10 : 20; options: [["ansi", "ANSI"], ["iso", "ISO"], ["abnt", "ABNT2"], ["jis", "JIS"]]; value: check.kind; onChosen: function(to) { check.found(check.size, to) } } }
}
