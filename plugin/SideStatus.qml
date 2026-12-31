import QtQuick
import Quickshell.Services.UPower
import "."

// Weather, network and sound. Click for the quick settings, wheel for the volume.
SideIsland {
  id: root
  property bool panelOpen: false
  spacing: bare ? 15 : 10
  lit: panelOpen
  peek: Component { PeekStatus {} }
  onClicked: function(mouse) {
    if (mouse.button === Qt.RightButton) Store.toggleMute()
    else if (mouse.button === Qt.MiddleButton) Store.run("omarchy-shell shell toggle omarchy.weather")
    else panelOpen = !panelOpen
  }
  onWheel: function(event) { Store.setVolume(Store.volume + (event.angleDelta.y > 0 ? 0.05 : -0.05)) }
  Connections {
    target: Store
    function onPanelRequested(panel, screen) { if (panel === "quick" && screen === root.host.screenName) root.panelOpen = !root.panelOpen }
  }

  Line {
    flat: root.flat
    visible: Store.weatherTemp !== ""
    spacing: root.flat ? 5 : 1
    Symbol { name: Store.weatherName; size: root.bare ? 17 : 20; lively: true; color: root.bare ? root.ink : Look.warn }
    Roll { text: Store.weatherTemp; size: root.flat ? 13 : 12; weight: root.bare ? Font.Medium : Font.DemiBold; color: root.ink }
  }
  Symbol { name: Store.netSymbol; lively: true; size: root.bare ? 17 : 18; color: Store.netActive ? root.ink : Look.crit }
  Symbol { name: Store.volumeSymbol; lively: true; size: root.bare ? 18 : 18; color: root.ink; opacity: Store.muted ? 0.55 : 1 }
  Symbol { visible: Store.dnd; name: "moon"; size: root.bare ? 16 : 17; lively: true; color: root.inkDim }
  Label { visible: UPower.displayDevice && UPower.displayDevice.isLaptopBattery; text: UPower.displayDevice ? Math.round(UPower.displayDevice.percentage * 100) + "%" : ""; font.pixelSize: root.bare ? 13 : 11; color: root.inkDim }

  LazyPanel { host: root.host; anchorItem: root.glass; open: root.panelOpen; source: "QuickPanel.qml"; onDismissed: root.panelOpen = false }
}
