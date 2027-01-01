import QtQuick
import "file:///usr/share/omarchy/shell/plugins/lock" as Omarchy
import "../io.github.gabrielandre-math.skerry/plugin"
import "."

// The view of Omarchy, bound to its service in the way its own surface does it, with ours over it.
Item {
  id: root
  property var screen: null
  readonly property var service: Keeper.service
  readonly property bool whole: service !== null && typeof service.submitPassword === "function" && typeof service.lockWallpaperRequest === "function" && typeof service.runWake === "function" && service.enteredPassword !== undefined && front.status === Loader.Ready && front.item.whole

  Keys.onPressed: function(e) { if (front.item) front.item.caps.key(e) }
  Keys.onReleased: function(e) { if (front.item) front.item.caps.key(e) }

  Omarchy.LockView {
    id: view
    anchors.fill: parent
    readonly property var paper: root.service.lockWallpaperRequest(root.screen, width, height)
    backgroundPath: root.service.backgroundPath
    videoPosterPath: root.service.videoPosterPath
    backgroundVersion: paper.version
    backgroundVersionPrefix: paper.versionPrefix
    wallpaperDecodeSize: Qt.size(paper.width, paper.height)
    fingerprintConfigured: root.service.fingerprintConfigured || root.service.fingerprintUnavailable
    fingerprintUnavailable: root.service.fingerprintUnavailable
    authenticatingPassword: root.service.authenticatingPassword
    failureMessage: root.service.failureMessage
    failedAttempts: root.service.failedAttempts
    inputEnabled: root.service.lockRequested
    loadBackground: root.service.locked
    passwordText: root.service.enteredPassword
    onPasswordTextEdited: function(text) { root.service.enteredPassword = text; if (text.length === 1 && front.item) front.item.caps.look() }
    onSubmitPassword: function(text) { root.service.submitPassword(text) }
    onClearFailureRequested: root.service.failureMessage = ""
    onWakeRequested: { root.service.runWake(); Daily.stir() }
  }
  Loader { id: front; anchors.fill: parent; Component.onCompleted: setSource("Front.qml", { view: view }); onLoaded: item.screen = Qt.binding(function() { return root.screen }) }
}
