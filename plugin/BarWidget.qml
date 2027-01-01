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

  // Over each widget Omarchy has an area that throws it away when it is pulled far from the bar. Ours are the bar itself,
  // with Start in one of them: there that area steps aside, and the clicks come straight in.
  readonly property Item berth: { var p = root.parent; while (p && !("removalPending" in p)) p = p.parent; return p }
  readonly property Item puller: { var c = berth ? berth.children : []; for (var i = 0; i < c.length; i++) if (c[i] && "canReorder" in c[i]) return c[i]; return null }
  Binding { target: root.puller; property: "enabled"; value: false; when: root.puller !== null }
  // Between our pieces a press goes nowhere, or it would pull the whole bar to another edge.
  MouseArea { anchors.fill: parent }

  function fill() { if (files[kind]) loader.setSource(files[kind], { host: root }) }
  onKindChanged: fill()
  Loader { id: loader; anchors.fill: parent; onLoaded: Store.stand(root.kind) }
  Component.onCompleted: { Lights.hosted = true; if (kind === "setup") fill() }
}
