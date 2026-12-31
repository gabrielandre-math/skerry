import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import Quickshell.Services.UPower
import "."

Sheet {
  id: root
  panelWidth: 372
  panelHeight: column.height + 8
  loose: true
  focusItem: keys
  cascades: [column]

  property bool night: false
  property bool awake: false
  // Percent; zero while there is no screen whose light can be set.
  property int glow: 0
  readonly property var adapter: Bluetooth.defaultAdapter
  readonly property var bluetoothNames: (Bluetooth.devices ? Bluetooth.devices.values : []).filter(function(d) { return d.connected }).map(function(d) { return d.name })
  readonly property int profile: PowerProfiles.profile

  onOpenChanged: if (open) { nightProc.running = true; awakeProc.running = true; glowProc.running = true }
  function details(id) { dismissed(); Store.run("omarchy-shell shell toggle " + id) }
  function act(command) { dismissed(); Store.run("sleep 0.35; " + command) }

  Process { id: nightProc; command: ["timeout", "3", "omarchy-toggle-nightlight", "--status"]; stdout: StdioCollector { onStreamFinished: { try { root.night = JSON.parse(text).enabled === true } catch (e) {} } } }
  Process { id: awakeProc; command: ["timeout", "3", "omarchy-toggle-idle", "--status"]; stdout: StdioCollector { onStreamFinished: { try { root.awake = JSON.parse(text).enabled === true } catch (e) {} } } }
  // Omarchy finds the way to each screen: the panel of a laptop, or a monitor that takes orders over its cable.
  Process { id: glowProc; command: ["timeout", "4", "omarchy-brightness-display", "--no-osd"]; stdout: StdioCollector { onStreamFinished: { var n = parseInt(text); root.glow = n > 0 && n <= 100 ? n : 0 } } }
  Process { id: glowSet; property int want: 0; command: ["omarchy-brightness-display", "--no-osd", want + "%"] }

  component Tile: Press {
    id: tile
    property string glyph: ""
    property string name: ""
    property string detail: ""
    property bool on: false
    width: (column.width - 10) / 2; height: 60; radius: 30; glassy: true; hover: Look.fill
    signal toggled()
    Rectangle {
      x: 11; anchors.verticalCenter: parent.verticalCenter; width: 38; height: 38; radius: 19; color: tile.on ? Look.lit : Look.fillHover
      Behavior on color { ColorAnimation { duration: 140 } }
      Glyph { anchors.fill: parent; text: tile.glyph; font.pixelSize: 18; color: tile.on ? Look.litText : Look.text }
      MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: tile.toggled() }
    }
    Label { x: 58; y: 12; width: parent.width - 86; text: tile.name; font.weight: Font.DemiBold }
    Label { x: 58; y: 30; width: parent.width - 86; text: tile.detail; font.pixelSize: 12; color: Look.dim }
    Glyph { anchors.right: parent.right; anchors.rightMargin: 10; width: 14; height: parent.height; text: "󰅂"; font.pixelSize: 15; color: Look.faint }
  }
  component Small: Press {
    id: small
    property string glyph: ""
    property string name: ""
    property bool on: false
    width: (column.width - 30) / 4; height: 66; radius: 20; glassy: true; base: on ? Look.lit : "transparent"; hover: on ? Look.lit : Look.fill
    Glyph { y: 10; width: parent.width; text: small.glyph; font.pixelSize: 19; color: small.on ? Look.litText : Look.text }
    Label { y: 39; x: 3; width: parent.width - 6; horizontalAlignment: Text.AlignHCenter; text: small.name; font.pixelSize: 11; color: small.on ? Look.pale ? "#ffffff" : "#3a3a40" : Look.dim }
  }

  Item { id: keys; focus: true; Keys.onEscapePressed: root.dismissed() }

  Column {
    id: column
    x: 4; y: 4; width: root.panelWidth - 8
    spacing: 10

    Grid {
      columns: 2; spacing: 10
      Tile { glyph: Store.netIcon; name: Store.wired || !Store.netActive ? Store.t("net") : "Wi-Fi"; detail: Store.netName; on: Store.netActive !== null; onClicked: root.details("omarchy.network"); onToggled: root.details("omarchy.network") }
      Tile {
        glyph: root.adapter && root.adapter.enabled ? "󰂯" : "󰂲"; name: "Bluetooth"
        detail: !root.adapter ? Store.t("bt.none") : !root.adapter.enabled ? Store.t("off") : root.bluetoothNames.length ? root.bluetoothNames.join(", ") : Store.t("on")
        on: root.adapter !== null && root.adapter.enabled
        onClicked: root.details("omarchy.bluetooth"); onToggled: if (root.adapter) root.adapter.enabled = !root.adapter.enabled
      }
      Tile { glyph: Store.volumeIcon; name: Store.t("sound"); detail: Store.sinkName; on: !Store.muted; onClicked: root.details("omarchy.audio"); onToggled: Store.toggleMute() }
      Tile {
        glyph: root.profile === PowerProfile.PowerSaver ? "󰌪" : root.profile === PowerProfile.Performance ? "󰓅" : "󰾅"; name: Store.t("power")
        detail: Store.t(root.profile === PowerProfile.PowerSaver ? "power.saver" : root.profile === PowerProfile.Performance ? "power.performance" : "power.balanced")
        on: root.profile === PowerProfile.Performance
        onClicked: root.details("omarchy.power")
        onToggled: PowerProfiles.profile = root.profile === PowerProfile.Balanced && PowerProfiles.hasPerformanceProfile ? PowerProfile.Performance : root.profile === PowerProfile.Performance ? PowerProfile.PowerSaver : PowerProfile.Balanced
      }
    }

    Block {
      width: parent.width; height: 64 + devices.implicitHeight + 10
      Slide { width: parent.width; height: 64; plain: true; glassy: true; title: Store.t("sound"); icon: Store.volumeIcon; more: "󰕾"; value: Store.muted ? 0 : Store.volume; onMoved: function(to) { Store.setVolume(to) } onIconClicked: Store.toggleMute() }
      Devices { id: devices; x: 10; y: 64; width: parent.width - 20 }
    }
    // Each program that is playing has its own.
    Block {
      width: parent.width; height: voices.height + 20; visible: Store.voices.length > 0
    Column {
      id: voices
      x: 12; y: 10; width: parent.width - 24; spacing: 6
      Repeater {
        model: Steady { objectProp: "key"; list: Store.voices }
        Item {
          id: voice
          required property var modelData
          readonly property var first: modelData.nodes[0]
          readonly property bool off: first && first.audio ? first.audio.muted : false
          readonly property var entry: Store.entryFor(modelData.icon) || Store.entryFor(modelData.name)
          width: parent.width; height: 34
          function each(f) { modelData.nodes.forEach(function(n) { if (n.audio) f(n.audio) }) }
          Image { x: 9; anchors.verticalCenter: parent.verticalCenter; width: 22; height: 22; visible: voice.entry !== null; source: voice.entry ? Store.iconOf(voice.entry) : ""; sourceSize.width: 44; sourceSize.height: 44; mipmap: true }
          Glyph { x: 9; width: 22; height: parent.height; visible: voice.entry === null; text: "󰝚"; font.pixelSize: 17; color: Look.dim }
          Marquee { x: 40; width: 92; height: parent.height; text: voice.entry ? voice.entry.name : voice.modelData.name; size: 12; color: Look.dim; walking: root.open }
          Slide { x: 140; width: parent.width - 140; height: 30; anchors.verticalCenter: parent.verticalCenter; icon: voice.off ? "󰝟" : "󰕾"; value: voice.off || !voice.first || !voice.first.audio ? 0 : voice.first.audio.volume; onMoved: function(to) { voice.each(function(a) { if (to > 0) a.muted = false; a.volume = Math.max(0, Math.min(1, to)) }) } onIconClicked: { var m = !voice.off; voice.each(function(a) { a.muted = m }) } }
        }
      }
    }
    }
    Slide {
      visible: root.glow > 0; width: parent.width; glassy: true; title: Store.t("light"); icon: "󰃞"; more: "󰃠"; live: false
      value: root.glow / 100
      onMoved: function(to) { root.glow = Math.max(1, Math.round(to * 100)); glowSet.want = root.glow; glowSet.running = true }
    }

    Grid {
      columns: 4; spacing: 10
      Small { glyph: Store.dnd ? "󰂛" : "󰂚"; name: Store.t("quiet"); on: Store.dnd; onClicked: Store.run("omarchy-toggle-notification-silencing") }
      Small { glyph: "󰓾"; name: Store.t("focus"); on: Store.timer !== null && Store.timer.focus; onClicked: Store.timer && Store.timer.focus ? Store.stopTimer() : Store.startTimer(25, true) }
      Small { glyph: "󰅶"; name: Store.t("awake"); on: root.awake; onClicked: { root.awake = !root.awake; Store.run("omarchy-toggle-idle " + (root.awake ? "stay-awake" : "allow-idle")) } }
      Small { glyph: "󰖔"; name: Store.t("night"); on: root.night; onClicked: { root.night = !root.night; Store.run("omarchy-toggle-nightlight") } }
      Small { glyph: "󰹑"; name: Store.t("shot"); onClicked: root.act("omarchy-capture-screenshot") }
      Small { glyph: "󰻃"; name: Store.t("record"); onClicked: root.act("omarchy-menu toggle trigger.capture.screenrecord") }
      Small { glyph: "󰈊"; name: Store.t("picker"); onClicked: root.act("hyprpicker -a") }
      Small { glyph: "󰏘"; name: Store.t("theme"); onClicked: root.act("omarchy-theme-switcher") }
    }

    Block {
      width: parent.width; height: 94
      EdgePick { x: 12; y: 6; width: parent.width - 22; onPicked: root.dismissed() }
      Item {
        x: 12; y: 52; width: parent.width - 22; height: 34
        Label { x: 4; height: parent.height; color: Look.dim; text: Store.uptime }
        Row {
          anchors.right: parent.right; spacing: 4
          Repeater {
            model: [["󰌾", "omarchy-system-lock"], ["󰒓", "uwsm-app -- $HOME/.local/bin/skerry-settings"], ["󰐥", "omarchy-menu toggle system"]]
            Press { id: foot; required property var modelData; width: 32; height: 32; radius: 10; onClicked: root.act(modelData[1]); Glyph { anchors.fill: parent; text: foot.modelData[0]; font.pixelSize: 17; color: Look.dim } }
          }
        }
      }
    }
  }
}
