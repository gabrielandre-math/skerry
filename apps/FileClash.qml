import QtQuick
import "Kit"

// Two of one name, asked over the window.
FileSheet {
  id: clash
  required property var app
  required property var works
  readonly property var ask: works.asks.length ? works.asks[0] : null
  open: ask !== null
  wide: 460; tall: twins.height
  first: twins.first
  onDismissed: works.answer("stop", false)
  Twins { id: twins; width: parent.width; says: clash.app; ask: clash.ask; onSaid: function(word, all) { clash.works.answer(word, all) } }
}
