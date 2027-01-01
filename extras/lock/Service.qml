import QtQuick
import Quickshell
import "file:///usr/share/omarchy/shell/plugins/lock" as Omarchy
import "."

// Omarchy's lock as it is, from its own folder: it alone takes the password, checks it and unlocks. Only what is drawn
// around it is ours, and only after it was made once without a fault. Otherwise the screen stays the one of Omarchy.
Omarchy.Service {
  id: root
  property bool dressed: false
  property var unveil: null
  Component.onCompleted: Qt.callLater(dress)
  // The helper reads the settings by itself and stays quiet unless the sounds are on.
  onLockedChanged: Quickshell.execDetached([Quickshell.env("HOME") + "/.local/share/skerry/skerry-core", "sound", locked ? "lock" : "unlock", Qt.resolvedUrl("../io.github.gabrielandre-math.skerry/plugin/sounds").toString().replace("file://", "")])

  function part(url) {
    var c = Qt.createComponent(Qt.resolvedUrl(url), Component.PreferSynchronous)
    if (c.status === Component.Ready) return c
    console.warn("lock: " + url + " is not used: " + c.errorString())
    return null
  }
  function dress() {
    Keeper.service = root
    var lock = null, shown = null
    for (var i = 0; i < data.length; i++) {
      var d = data[i]
      if (d && "surface" in d && "secure" in d) lock = d
      else if (d && "contentItem" in d && "exclusionMode" in d) shown = d
    }
    var view = part("View.qml"), surface = part("Surface.qml"), trial = view && surface ? view.createObject(null, { width: 640, height: 480 }) : null
    if (!lock || lock.locked || !trial || !trial.whole) { console.warn("lock: the screen of Omarchy stays"); if (trial) trial.destroy(); return }
    trial.destroy()
    lock.surface = surface
    dressed = true
    var out = part("Unveil.qml"); if (out) unveil = out.createObject(root)
    // The preview shows the same.
    var front = part("Front.qml")
    for (var k = 0; shown && front && k < shown.contentItem.children.length; k++) { var v = shown.contentItem.children[k]; if ("passwordTextEdited" in v) front.createObject(v, { view: v, live: false, screen: shown.screen }) }
  }
}
