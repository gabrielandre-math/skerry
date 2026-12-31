import QtQuick
import Quickshell
import Quickshell.Io

// An open window takes the new files by itself, in place, when `skerry refresh` says that they changed.
Scope {
  id: renew
  // What to find again on the other side, and a reason to wait.
  property var keep: ({})
  property bool busy: false
  property bool due: false
  signal restored(var kept)
  function go() { if (!due || busy) return; due = false; box.text = JSON.stringify(keep); Quickshell.reload(false) }
  onBusyChanged: go()
  Connections { target: Quickshell; function onReloadCompleted() { Quickshell.inhibitReloadPopup() } }
  PersistentProperties { id: box; reloadableId: "renew"; property string text: ""; onReloaded: if (text) renew.restored(JSON.parse(text)) }
  FileView { path: Quickshell.env("HOME") + "/.local/state/skerry/version"; watchChanges: true; printErrors: false; onFileChanged: wait.restart() }
  Timer { id: wait; interval: 150; onTriggered: { renew.due = true; renew.go() } }
}
