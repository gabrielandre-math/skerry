import QtQuick
import Quickshell
import qs.Ui
import "."

// What the bar shows when the plugin came by itself, without the installer: a button that opens it in a terminal.
// The installer writes the layout of the bar with the real pieces, and this one goes away.
WidgetButton {
  id: root
  property var host: null
  readonly property string program: decodeURIComponent(String(Qt.resolvedUrl("../install")).replace(/^file:\/\//, ""))
  bar: host ? host.bar : null
  text: host && host.vertical ? "\uf013" : Store.t("setup")
  tooltipText: Store.t("setup.note")
  onPressed: Quickshell.execDetached(["omarchy-launch-floating-terminal-with-presentation", "'" + program.replace(/'/g, "'\\''") + "'"])
}
