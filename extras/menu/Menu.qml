import QtQuick
import "file:///usr/share/omarchy/shell/plugins/menu" as Omarchy

// Omarchy's menu as it is, from its own folder. What the pointer does to a line
// is in Lines.qml: if that one does not fit a later version, the menu stays as Omarchy makes it.
Omarchy.Menu {
  id: menu
  Loader { Component.onCompleted: setSource("Lines.qml", { menu: menu }) }
}
