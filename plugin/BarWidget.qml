import QtQuick
import Quickshell
import qs.Ui
import "."

BarWidget {
  id: root
  moduleName: "io.github.gabrielandre-math.skerry"

  readonly property string kind: String(setting("kind", "")) || "setup"
  readonly property var screen: QsWindow.window ? QsWindow.window.screen : null
  readonly property string screenName: screen ? screen.name : ""
  readonly property var files: ({ setup: "Setup.qml", apps: "AppsIsland.qml", side: "SideColumn.qml", dots: "Dots.qml", glass: "SectionGlass.qml", pad: "Pad.qml" })

  readonly property bool moved: kind === "dots" && Store.bare
  readonly property real reach: loader.item && !moved ? Math.round(vertical ? loader.item.implicitHeight : loader.item.implicitWidth) : 0
  visible: reach > 0.5
  implicitWidth: vertical ? barSize : reach
  implicitHeight: vertical ? reach : barSize

  function fill() { if (files[kind]) loader.setSource(files[kind], { host: root }) }
  onKindChanged: fill()
  Component.onCompleted: if (kind === "setup") fill()
  Loader { id: loader; anchors.fill: parent; onLoaded: Store.stand(root.kind) }
}
