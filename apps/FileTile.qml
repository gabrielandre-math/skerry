import QtQuick
import qs.Commons as Commons
import "Kit"

// One file in the window. The same piece shows one file after another as the folder scrolls, and it is the same in the grid and
// in the list, so that going from one to the other is a movement.
Item {
  id: card
  required property var view
  property var entry: null
  property int at: 0
  // Where it goes, and whether it glides there.
  property real tx: 0
  property real ty: 0
  property bool glide: false
  property bool leaving: false
  readonly property var app: view.app
  readonly property bool grid: view.grid
  readonly property bool on: !!entry && app.chosen[entry.path] === true
  readonly property bool under: !!entry && view.target === entry.path
  readonly property bool dims: !!entry && (app.cutting.indexOf(entry.path) >= 0 || view.carried && on)
  readonly property alias face: pic
  readonly property alias word: name
  readonly property real here: view.due(at)
  readonly property var cols: view.cols

  function take(e, i, x, y, fresh) { leaving = false; glide = false; entry = e; at = i; tx = x; ty = y; if (fresh && !Commons.Style.reduceMotion) { pop.jump(0); pop.running = true } else pop.jump(1); visible = true }
  function go(e, i, x, y, moves) { glide = moves && !Commons.Style.reduceMotion; if (entry !== e) entry = e; at = i; tx = x; ty = y }
  function drop() { entry = null; visible = false; leaving = false }
  function leave() { if (Commons.Style.reduceMotion) { drop(); return } leaving = true; away.restart() }
  Timer { id: away; interval: 170; onTriggered: if (card.leaving) card.drop() }

  x: tx; y: ty; width: view.cw; height: view.ch
  Behavior on x { enabled: card.glide; NumberAnimation { duration: Pace.turn; easing.type: Easing.OutCubic } }
  Behavior on y { enabled: card.glide; NumberAnimation { duration: Pace.turn; easing.type: Easing.OutCubic } }
  enabled: !leaving
  opacity: leaving ? 0 : (dims ? 0.45 : 1) * here * Math.min(1, pop.value * 1.3)
  Behavior on opacity { enabled: card.leaving || view.settled; NumberAnimation { duration: Pace.fade } }
  scale: (leaving ? 0.8 : 1) * (0.75 + 0.25 * pop.value)
  Behavior on scale { enabled: card.leaving; NumberAnimation { duration: Pace.still(160); easing.type: Easing.InCubic } }
  Spring { id: pop; target: 1; value: 1; kind: Pace.move }
  transform: Translate { x: (1 - card.here) * view.side; y: (1 - card.here) * (view.side ? 0 : 18) }

  Rectangle {
    anchors.fill: parent; anchors.margins: card.grid ? 3 : 0; anchors.topMargin: card.grid ? 3 : 1; anchors.bottomMargin: card.grid ? 3 : 1
    radius: card.grid ? 14 : 9
    color: card.under ? Qt.alpha(Look.accent, 0.22) : card.on ? Qt.alpha(Look.accent, over.containsMouse ? 0.36 : 0.3) : over.containsMouse && !view.pulling ? Look.fill : "transparent"
    border.width: card.under ? 2 : app.cursor === card.at && view.byKey && !card.on ? 1 : 0; border.color: Look.accent
    scale: card.under ? 1.03 : 1
    Behavior on color { id: tone; ColorAnimation { duration: tone.targetValue && tone.targetValue.a > 0 ? Pace.lit : Pace.unlit } }
    Behavior on scale { NumberAnimation { duration: Pace.still(140); easing.type: Easing.OutCubic } }
  }
  FileFace {
    id: pic
    entry: card.entry; home: card.app.home
    pixels: !card.grid ? 32 : view.zoom <= 64 ? 64 : view.zoom <= 100 ? 96 : view.zoom <= 160 ? 160 : 256
    x: card.grid ? (card.width - width) / 2 : 10; y: card.grid ? 12 : (card.height - height) / 2
    width: card.grid ? view.zoom * 1.05 : 22; height: card.grid ? view.zoom : 22
    scale: squeeze.value * sink.value
    Spring { id: squeeze; target: card.under ? 1.1 : 1; kind: Pace.press }
    Give { id: sink; touch: over; of: pic; give: 3 }
    // A link says so, and so does what is closed or leads nowhere.
    Rectangle {
      visible: !!card.entry && (card.entry.link || card.entry.shut && !card.entry.dir) && card.grid
      x: 0; y: parent.height - height + 2; width: Math.max(18, view.zoom * 0.24); height: width; radius: width / 2; color: Look.solid; border.width: 1; border.color: Look.line
      Glyph { anchors.centerIn: parent; text: card.entry && card.entry.shut ? "󰌾" : "󰌹"; font.pixelSize: parent.width * 0.6; color: card.entry && card.entry.broken ? Look.warn : Look.dim }
    }
  }
  Label {
    id: name
    readonly property string said: !card.entry ? "" : card.entry.name
    visible: !(card.entry && card.app.renaming === card.entry.path)
    x: card.grid ? 8 : 42; y: card.grid ? view.zoom + 18 : 0
    width: card.grid ? card.width - 16 : card.cols[0].w - 50; height: card.grid ? 34 : card.height
    text: said; font.pixelSize: card.grid ? 12 : 13
    horizontalAlignment: card.grid ? Text.AlignHCenter : Text.AlignLeft; verticalAlignment: card.grid ? Text.AlignTop : Text.AlignVCenter
    wrapMode: card.grid ? Text.Wrap : Text.NoWrap; maximumLineCount: card.grid ? 2 : 1; elide: card.grid ? Text.ElideRight : Text.ElideMiddle
  }
  Loader {
    active: !card.grid; anchors.fill: parent
    sourceComponent: Item {
      Repeater {
        model: card.cols.length - 1
        Label {
          required property int index
          readonly property var col: card.cols[index + 1] || { id: "", x: 0, w: 0 }
          x: col.x; width: col.w - 14; height: card.height; font.pixelSize: 12; color: Look.dim
          font.features: ({ tnum: 1 })
          horizontalAlignment: col.id === "size" ? Text.AlignRight : Text.AlignLeft; elide: col.id === "from" ? Text.ElideMiddle : Text.ElideRight
          text: card.entry ? card.app.cell(card.entry, col.id) : ""
        }
      }
    }
  }
  Tip { visible: over.containsMouse && !over.pressed && name.truncated && !card.app.menuUp; delay: 900; text: name.said; y: card.grid ? card.height - 4 : card.height; x: card.grid ? (card.width - width) / 2 : 42 }

  MouseArea {
    id: over
    property point from
    property bool lifted: false
    // Pressing one of many keeps them, for they may be carried; letting go without carrying chooses only it.
    property bool kept: false
    anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    onPressed: function(m) { view.grab(); lifted = false; from = Qt.point(m.x, m.y); kept = card.on && !m.modifiers; if (!kept && m.button !== Qt.MiddleButton) app.choose(card.at, m.button === Qt.RightButton && card.on ? 0 : m.modifiers); if (m.button === Qt.RightButton && card.entry) { var p = mapToItem(null, m.x, m.y); app.finger = over; view.asked(p.x, p.y, card.at) } }
    onPositionChanged: function(m) { if ((pressedButtons & Qt.LeftButton) && !lifted && card.entry && app.renaming === "" && Math.hypot(m.x - from.x, m.y - from.y) > 9) { lifted = true; if (!card.on) app.choose(card.at, 0); view.lift(over) } }
    onClicked: function(m) {
      if (lifted || !card.entry || m.button === Qt.RightButton) return
      if (m.button === Qt.MiddleButton) { if (card.entry.dir) app.openTab(card.entry.path, true) }
      else if (kept) app.choose(card.at, 0)
    }
    onDoubleClicked: function(m) { if (m.button === Qt.LeftButton && !(m.modifiers & (Qt.ControlModifier | Qt.ShiftModifier))) app.openAt(card.at) }
  }
}
