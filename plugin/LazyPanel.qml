import QtQuick
import "."

// Builds a panel when the pointer comes near or the first time it opens, and keeps it a minute after closing.
Item {
  id: root
  required property var host
  required property Item anchorItem
  property bool open: false
  property string source: ""
  property bool alive: false
  property Item seed: null
  signal dismissed()
  visible: false
  readonly property alias item: panel.item

  function close() { dismissed() }
  function warm() { if (open) return; if (!alive) { panel.asynchronous = true; alive = true } keep.restart() }
  onOpenChanged: {
    if (open) {
      // Still being built when it is asked for: start again and finish at once.
      if (alive && panel.status === Loader.Loading) { panel.source = ""; panel.asynchronous = false; build() }
      else { if (!alive) panel.asynchronous = false; alive = true }
      keep.stop()
      if (host.bar) { if (!host.edge) host.bar.hideTooltip(host); host.bar.requestPopout(root) }
    } else {
      keep.restart()
      if (host.bar && host.bar.activePopout === root) host.bar.releasePopout(root)
    }
  }
  Timer { id: keep; interval: 60000; onTriggered: root.alive = false }
  // A panel that could not be made, or that went away with its screen, does not leave the island lit: it lets go, and the next click starts over.
  function giveUp() { if (panel.item) return; root.alive = false; if (root.open) root.dismissed() }
  Timer { interval: 1500; running: root.open && !panel.item; onTriggered: root.giveUp() }
  function build() { panel.setSource(source, seed ? { anchorItem: anchorItem, bar: host.bar, seed: seed } : { anchorItem: anchorItem, bar: host.bar }) }
  onAliveChanged: if (alive) build(); else panel.source = ""
  Loader { id: panel; onStatusChanged: if (status === Loader.Error) Qt.callLater(root.giveUp); onLoaded: { if (root.host.edge !== undefined) item.edge = Qt.binding(function() { return root.host.edge }); Qt.callLater(function() { if (panel.item) panel.item.open = Qt.binding(function() { return root.open }) }) } }
  Connections { target: panel.item; ignoreUnknownSignals: true; function onDismissed() { root.dismissed() } }
}
