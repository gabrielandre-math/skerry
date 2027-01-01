import QtQuick
import Quickshell.Hyprland
import "."
import "Parse.js" as Parse

// Time and date, and what matters now below them: a timer, an open
// microphone, the music or the next event. Click for the home panel.
SideIsland {
  id: root
  property bool panelOpen: false
  // Each gadget of the desktop opens only what is its own.
  property string single: ""
  readonly property var singles: ({ music: "MusicPanel.qml", calendar: "CalendarPanel.qml", clock: "ClockPanel.qml" })
  readonly property string mode: Store.timer ? "timer" : Store.listener ? "mic" : Store.player ? "music" : Store.nextEvent && soon ? "event" : ""
  readonly property bool soon: {
    if (!Store.nextEvent) return false
    var p = Store.nextEvent.time.split(":")
    return (p[0] - Store.now.getHours()) * 60 + (p[1] - Store.now.getMinutes()) <= 60
  }
  pad: 14
  lit: panelOpen || single !== ""
  peek: Component { PeekDay {} }
  spacing: flat ? 8 : 4
  onClicked: function(mouse) {
    if (mouse.button === Qt.MiddleButton && Store.player) Store.player.togglePlaying()
    else if (mouse.button === Qt.RightButton && Store.timer) Store.stopTimer()
    else panelOpen = !panelOpen
  }
  onWheel: function(event) { if (Store.player && !hold.running) { hold.restart(); if (event.angleDelta.y > 0) Store.player.previous(); else Store.player.next() } }
  // One turn of the wheel is one track, however many notches it has.
  Timer { id: hold; interval: 260 }
  Connections {
    target: Store
    function onCaught() { root.gulp() }
    function onNearing(what) {
      if (!Hyprland.focusedMonitor || Hyprland.focusedMonitor.name !== root.host.screenName) return
      if (what === "home") panel.warm()
      else for (var i = 0; i < alone.count; i++) if (alone.objectAt(i).modelData === what) alone.objectAt(i).warm()
    }
    function onPanelRequested(which, screen) {
      if (screen !== root.host.screenName) return
      if (which === "home") root.panelOpen = !root.panelOpen
      else if (root.singles[which]) root.single = root.single === which ? "" : which
    }
  }

  component Big: Roll { size: 20 }
  Big { visible: !root.flat; text: Store.locale.toString(Store.now, "HH") }
  Big { visible: !root.flat; text: Store.locale.toString(Store.now, "mm") }
  Shift { text: Store.locale.toString(Store.now, root.bare ? "ddd d MMM" : "ddd d"); font.pixelSize: root.flat ? 13 : 11; font.weight: root.bare ? Font.Medium : Font.Normal; color: root.inkDim }
  Roll { visible: root.flat; text: Store.locale.toString(Store.now, "HH:mm"); size: root.bare ? 13 : 14; weight: root.bare ? Font.Medium : Font.DemiBold; color: root.ink }

  Item {
    visible: root.mode !== ""
    width: root.bare ? 20 : root.flat ? 28 : 34; height: root.bare ? 22 : root.flat ? 26 : 34
    Ring {
      visible: root.mode === "timer"
      anchors.centerIn: parent; width: root.bare ? 17 : root.flat ? 24 : 30; height: width
      value: Store.timer ? Store.left / Store.timer.total : 0
      Label { visible: !root.flat; anchors.centerIn: parent; text: Math.max(1, Math.ceil(Store.left / 60)); font.pixelSize: 11; font.weight: Font.DemiBold; font.features: ({ tnum: 1 }) }
    }
    Symbol { visible: root.mode === "mic"; anchors.centerIn: parent; name: "mic"; color: Look.warn }
    Symbol { visible: root.mode === "event"; anchors.centerIn: parent; name: "event"; color: root.bare ? root.ink : Look.accent }
    Rectangle {
      visible: root.mode === "music"
      anchors.centerIn: parent; width: root.bare ? 18 : root.flat ? 24 : 28; height: width; radius: root.bare ? 5 : 8; color: Look.fill
      Symbol { anchors.centerIn: parent; name: "music"; size: 15; color: Look.dim }
      RoundImage { anchors.fill: parent; radius: parent.radius; source: Store.player ? Store.player.trackArtUrl || "" : "" }
    }
  }
  Roll { visible: root.mode === "timer"; text: Parse.clock(Math.ceil(Store.left)); color: root.ink; size: root.bare ? 13 : root.flat ? 14 : 11; weight: root.bare ? Font.Medium : Font.DemiBold }
  // Lying down there is room for the words as well.
  Shift {
    visible: root.flat && (root.mode === "music" || root.mode === "event")
    width: Math.min(implicitWidth, 180)
    text: root.mode === "music" ? Store.player.trackTitle : root.mode === "event" ? Store.nextEvent.time + "  " + Store.nextEvent.title : ""
    font.weight: Font.Medium; color: root.ink
  }
  SoundBars { visible: root.mode === "music"; host: root.host; tint: root.bare ? root.ink : Store.playing ? Look.accent : Look.faint }

  LazyPanel { id: panel; host: root.host; anchorItem: root.glass; open: root.panelOpen; source: "HomePanel.qml"; onDismissed: root.panelOpen = false }
  Instantiator {
    id: alone
    model: Object.keys(root.singles)
    delegate: LazyPanel {
      required property string modelData
      host: root.host; anchorItem: root.glass; open: root.single === modelData; source: root.singles[modelData]; onDismissed: if (root.single === modelData) root.single = ""
    }
  }
}
