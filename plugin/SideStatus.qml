import QtQuick
import Quickshell.Hyprland
import Quickshell.Services.UPower
import "."

// Weather, network and sound. Click for the quick settings, wheel for the volume.
SideIsland {
  id: root
  property bool panelOpen: false
  property bool skyOpen: false
  spacing: bare ? 15 : 10
  lit: panelOpen || skyOpen
  peek: Component { PeekStatus {} }
  onClicked: function(mouse) {
    if (mouse.button === Qt.RightButton) Store.toggleMute()
    else if (mouse.button === Qt.MiddleButton) Store.run("omarchy-shell shell toggle omarchy.weather")
    else panelOpen = !panelOpen
  }
  onWheel: function(event) { var up = event.angleDelta.y > 0; if (up && Store.volume > 0.995) Knock.end(); Store.setVolume(Store.volume + (up ? 0.05 : -0.05)) }
  Connections {
    target: Store
    function onNearing(what) { if (Hyprland.focusedMonitor && Hyprland.focusedMonitor.name === root.host.screenName) { if (what === "quick") panel.warm(); else if (what === "weather") sky.warm() } }
    function onPanelRequested(which, screen) { if (screen !== root.host.screenName) return; if (which === "quick") root.panelOpen = !root.panelOpen; else if (which === "weather") root.skyOpen = !root.skyOpen }
  }

  Line {
    flat: root.flat
    visible: Store.weatherTemp !== ""
    spacing: root.flat ? 5 : 1
    Symbol { name: Store.weatherName; size: root.bare ? 17 : 20; lively: true; color: root.bare ? root.ink : Look.warn }
    Roll { text: Store.weatherTemp; size: root.flat ? 13 : 12; weight: root.bare ? Font.Medium : Font.DemiBold; color: root.ink }
  }
  Symbol { name: Store.netSymbol; lively: true; size: root.bare ? 17 : 18; color: Store.netActive ? root.ink : Look.crit }
  Symbol { name: Store.volumeSymbol; lively: true; size: root.bare ? 18 : 18; color: root.ink; opacity: Store.muted ? 0.55 : 1; Behavior on opacity { NumberAnimation { duration: Pace.fade } } }
  Symbol { visible: Store.dnd; name: "moon"; size: root.bare ? 16 : 17; lively: true; color: root.inkDim }
  Roll { visible: UPower.displayDevice && UPower.displayDevice.isLaptopBattery; text: UPower.displayDevice ? Math.round(UPower.displayDevice.percentage * 100) + "%" : ""; weight: Font.Normal; size: root.bare ? 13 : 11; color: root.inkDim }

  LazyPanel { id: panel; host: root.host; anchorItem: root.glass; open: root.panelOpen; source: "QuickPanel.qml"; onDismissed: root.panelOpen = false }
  LazyPanel { id: sky; host: root.host; anchorItem: root.glass; open: root.skyOpen; source: "WeatherPanel.qml"; onDismissed: root.skyOpen = false }
}
