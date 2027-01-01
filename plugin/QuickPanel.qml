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
  readonly property bool eyes: open
  onEyesChanged: Lights.eyes += eyes ? 1 : -1
  Component.onDestruction: if (eyes) Lights.eyes--
  Connections { target: Store; enabled: root.open; function onParting() { root.dismissed() } }
  function details(id) { dismissed(); Store.run("omarchy-shell shell toggle " + id) }
  function act(command) { dismissed(); Store.run("sleep 0.35; " + command) }

  Process { id: nightProc; command: ["timeout", "3", "omarchy-toggle-nightlight", "--status"]; stdout: StdioCollector { onStreamFinished: { try { root.night = JSON.parse(text).enabled === true } catch (e) {} } } }
  Process { id: awakeProc; command: ["timeout", "3", "omarchy-toggle-idle", "--status"]; stdout: StdioCollector { onStreamFinished: { try { root.awake = JSON.parse(text).enabled === true } catch (e) {} } } }
  // Omarchy finds the way to each screen: the panel of a laptop, or a monitor that takes orders over its cable.
  Process { id: glowProc; command: ["timeout", "4", "omarchy-brightness-display", "--no-osd"]; stdout: StdioCollector { onStreamFinished: { var n = parseInt(text); root.glow = n > 0 && n <= 100 ? n : 0 } } }
  Process { id: glowSet; property int want: 0; command: ["omarchy-brightness-display", "--no-osd", want + "%"] }

  component Small: Press {
    id: small
    property string glyph: ""
    property string name: ""
    property bool on: false
    // What is asked of another program takes a moment: until it answers, the button is how the finger left it.
    property bool flips: false
    property var wish: null
    readonly property bool lit: wish === null ? on : wish
    onOnChanged: wish = null
    Timer { running: small.wish !== null; interval: 6000; onTriggered: small.wish = null }
    Connections { target: small; enabled: small.flips; function onClicked() { small.wish = !small.lit } }
    width: (column.width - 30) / 4; height: 66; radius: 20; glassy: true; base: lit ? Look.lit : "transparent"; hover: lit ? Look.lit : Look.fill
    Pop { y: 10; width: parent.width; text: small.glyph; font.pixelSize: 19; color: small.lit ? Look.litText : Look.text; pressed: small.down }
    Label { y: 39; x: 3; width: parent.width - 6; horizontalAlignment: Text.AlignHCenter; text: small.name; font.pixelSize: 11; color: small.lit ? Look.pale ? "#ffffff" : "#3a3a40" : Look.dim }
  }

  Item { id: keys; focus: true; Keys.onEscapePressed: root.dismissed() }

  Column {
    id: column
    x: 4; y: 4; width: root.panelWidth - 8
    spacing: 10

    Grid {
      columns: 2; spacing: 10
      Tile { width: (column.width - 10) / 2; glassy: true; hover: Look.fill; flips: false; glyph: Store.netIcon; name: Store.wired || !Store.netActive ? Store.t("net") : "Wi-Fi"; detail: Store.netName; on: Store.netActive !== null; onClicked: root.details("omarchy.network"); onToggled: root.details("omarchy.network") }
      Tile { width: (column.width - 10) / 2; glassy: true; hover: Look.fill;
        glyph: root.adapter && root.adapter.enabled ? "󰂯" : "󰂲"; name: "Bluetooth"
        detail: !root.adapter ? Store.t("bt.none") : !root.adapter.enabled ? Store.t("off") : root.bluetoothNames.length ? root.bluetoothNames.join(", ") : Store.t("on")
        on: root.adapter !== null && root.adapter.enabled
        onClicked: root.details("omarchy.bluetooth"); onToggled: if (root.adapter) root.adapter.enabled = !root.adapter.enabled
      }
      Tile { width: (column.width - 10) / 2; glassy: true; hover: Look.fill; glyph: Store.volumeIcon; name: Store.t("sound"); detail: Store.sinkName; on: !Store.muted; onClicked: root.details("omarchy.audio"); onToggled: Store.toggleMute() }
      Tile { width: (column.width - 10) / 2; glassy: true; hover: Look.fill;
        flips: false
        glyph: root.profile === PowerProfile.PowerSaver ? "󰌪" : root.profile === PowerProfile.Performance ? "󰓅" : "󰾅"; name: Store.t("power")
        detail: Store.t(root.profile === PowerProfile.PowerSaver ? "power.saver" : root.profile === PowerProfile.Performance ? "power.performance" : "power.balanced")
        on: root.profile === PowerProfile.Performance
        onClicked: root.details("omarchy.power")
        onToggled: PowerProfiles.profile = root.profile === PowerProfile.Balanced && PowerProfiles.hasPerformanceProfile ? PowerProfile.Performance : root.profile === PowerProfile.Performance ? PowerProfile.PowerSaver : PowerProfile.Balanced
      }
    }
    LightsTile { visible: Lights.able.length > 0; width: parent.width; glassy: true; hover: Look.fill }

    Block { width: parent.width; height: sound.implicitHeight; SoundCard { id: sound; width: parent.width } }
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
          Crisp { x: 9; anchors.verticalCenter: parent.verticalCenter; width: 22; height: 22; visible: voice.entry !== null; source: voice.entry ? Store.iconOf(voice.entry) : "" }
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
      Small { flips: true; glyph: lit ? "󰂛" : "󰂚"; name: Store.t("quiet"); on: Store.dnd; onClicked: Store.run("omarchy-toggle-notification-silencing") }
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
            model: [["󰌾", "omarchy-system-lock", "lock"], ["󰒓", "uwsm-app -- $HOME/.local/bin/skerry-settings", "settings"], ["󰐥", "omarchy-menu toggle system", "power"]]
            Press { id: foot; tip: modelData[2]; required property var modelData; width: 32; height: 32; radius: 10; onClicked: root.act(modelData[1]); Glyph { anchors.fill: parent; text: foot.modelData[0]; font.pixelSize: 17; color: Look.dim } }
          }
        }
      }
    }
  }
}
