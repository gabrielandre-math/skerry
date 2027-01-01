import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "."

// Two of one name on the desktop: the same question the window of the files asks, in a card over everything. Nothing else waits
// for it, so the rest of the screen stays free.
Scope {
  id: root
  required property var shelf
  readonly property var ask: shelf.asked
  property bool alive: false
  onAskChanged: if (ask) alive = true
  QtObject {
    id: words
    function t(k) { return Store.t(k) }
    function bytes(n) { return Store.bytes(n) }
    function count(n) { return Number(n).toLocaleString(Store.locale, "f", 0) }
    function when(ms) {
      var d = new Date(ms), now = new Date(), day = function(x) { return new Date(x.getFullYear(), x.getMonth(), x.getDate()).getTime() }, n = Math.round((day(now) - day(d)) / 864e5), h = Store.locale.toString(d, Store.locale.timeFormat(Locale.ShortFormat))
      return n === 0 ? t("fm.today").arg(h) : n === 1 ? t("fm.yesterday").arg(h) : Store.locale.toString(d, Store.locale.dateFormat(Locale.ShortFormat)) + " " + h
    }
  }
  LazyLoader {
    active: root.alive
    component: PanelWindow {
      id: win
      readonly property bool open: root.ask !== null
      readonly property real room: 30
      readonly property bool seen: rise.value > 0.01
      onSeenChanged: if (!seen && !open) Qt.callLater(function() { if (!root.ask) root.alive = false })
      screen: root.shelf.screen
      visible: open || seen
      color: "transparent"
      exclusionMode: ExclusionMode.Ignore
      implicitWidth: 460 + room * 2; implicitHeight: 380 + room * 2
      WlrLayershell.namespace: "skerry"
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: !open ? WlrKeyboardFocus.None : primed ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
      mask: Region { item: win.open ? card : null }
      // Exclusive until the keyboard is really here, and then until something else is clicked.
      property bool primed: false
      property bool left: false
      HyprlandFocusGrab { active: win.open && win.primed && !win.left; windows: [win]; onCleared: win.left = true }
      function take() { primed = false; left = false; prime.restart(); Qt.callLater(function() { twins.first.forceActiveFocus() }) }
      onOpenChanged: if (open) take()
      Component.onCompleted: if (open) take()
      Timer { id: prime; property int tries: 0; interval: 60; repeat: true; onRunningChanged: tries = 0; onTriggered: if ((++tries > 1 && card.Window.active) || tries > 25) { stop(); win.primed = true } }
      FocusScope {
        id: card
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round((parent.height - height) / 2 + (1 - rise.value) * 14)
        width: 460; height: grow.value; focus: true
        opacity: Math.max(0, Math.min(1, rise.value * 1.4)); scale: 0.94 + 0.06 * rise.value
        Keys.onPressed: function(e) { if (e.key === Qt.Key_Escape) root.shelf.answer("stop", false); e.accepted = true }
        Spring { id: rise; from: 0; target: win.open ? 1 : 0; kind: win.open ? Pace.open : Pace.close }
        Spring { id: grow; target: twins.height; kind: Pace.unfold; rest: 0.2; Component.onCompleted: jump(twins.height) }
        Glass { anchors.fill: parent; radius: 22; tint: Look.panel; deep: true }
        Item {
          anchors.fill: parent; clip: grow.running
          Twins { id: twins; width: parent.width; says: words; ask: root.ask; onSaid: function(word, all) { root.shelf.answer(word, all) } }
        }
      }
    }
  }
}
