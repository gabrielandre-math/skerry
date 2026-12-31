import QtQuick
import "."

// One line in the middle of the screen; the answers unroll below it.
Stage {
  id: quick
  cardWidth: 640; level: 0.36
  cardHeight: 64 + (finder.searching ? hits.implicitHeight + 24 : 0)
  focusItem: line.input
  readonly property alias results: finder.results
  readonly property alias text: line.text
  onOpenChanged: if (open) line.text = ""
  Finder { id: finder; query: line.text.trim(); onDone: quick.dismissed() }
  Field {
    id: line
    bare: true; size: 19; icon: "󰍉"; hint: Store.t("search.hint")
    x: 10; y: 8; width: parent.width - 20; height: 48
    onAccepted: if (finder.searching) finder.choose(finder.cursor)
    input.Keys.onPressed: function(e) {
      e.accepted = true
      if (e.key === Qt.Key_Escape) { if (finder.searching) line.text = ""; else quick.dismissed() }
      else if (e.key === Qt.Key_Down || e.key === Qt.Key_Tab) finder.step(1)
      else if (e.key === Qt.Key_Up || e.key === Qt.Key_Backtab) finder.step(-1)
      else e.accepted = false
    }
  }
  Rectangle { visible: finder.searching; x: 22; y: 63; width: parent.width - 44; height: 1; color: Look.line }
  Hits { id: hits; visible: finder.searching; finder: finder; x: 12; y: 72; width: parent.width - 24 }
}
