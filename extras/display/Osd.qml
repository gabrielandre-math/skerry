import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import "../io.github.gabrielandre-math.skerry/plugin"

// Volume, brightness and short messages: a pill that comes out of the edge
// where the information group sits. Same calls as Omarchy's own display.
Item {
  id: root
  property bool opened: false
  property string key: ""
  property string message: ""
  property string icon: ""
  property real value: 0
  property real most: 100
  property bool level: true
  property int duration: 1200
  readonly property string edge: Store.edge === "top" ? "top" : "bottom"
  readonly property var icons: ({
    "volume-muted": "󰝟", "volume-mute": "󰝟", "muted": "󰝟", "mute": "󰝟",
    "microphone-muted": "󰍭", "microphone-off": "󰍭", "mic-muted": "󰍭", "mic-off": "󰍭", "microphone": "󰍬", "mic": "󰍬",
    "keyboard": "󰌌", "brightness": "󰃠", "display": "󰃠", "touchpad": "󰟸", "touch": "󰝁", "touchscreen": "󰝁",
    "reboot": "󰜉", "restart": "󰜉", "shutdown": "󰐥", "power": "󰐥", "poweroff": "󰐥", "logout": "󰍃", "sign-out": "󰍃", "leave": "󰍃",
    "media": "󰝚", "player": "󰝚", "media-source": "󰝚", "player-source": "󰝚", "media-play": "󰐊", "player-play": "󰐊",
    "media-pause": "󰏤", "player-pause": "󰏤", "media-next": "󰒭", "player-next": "󰒭", "media-previous": "󰒮", "player-previous": "󰒮"
  })
  function iconFor(name, share) {
    if (icons[name]) return icons[name]
    if (name && !/^volume/.test(name)) return name
    return share <= 0 ? "󰝟" : share <= 0.33 ? "󰕿" : share <= 0.66 ? "󰖀" : "󰕾"
  }

  // Where each of them was left, by the kind of it: a key that finds it at the end is pushing against the end, even the first time.
  property var rested: ({})
  function kind(name) { return /^(volume|mute)/.test(name) ? "volume" : name }
  Process {
    running: true
    command: ["sh", "-c", "LC_ALL=C pactl get-sink-volume \"$(omarchy-audio-output-sink)\" | grep -o '[0-9]*%' | sort -n | tail -n 1"]
    stdout: StdioCollector { onStreamFinished: { var n = parseInt(text, 10); if (!isNaN(n) && root.rested.volume === undefined) root.rested.volume = n / 100 } }
  }

  function open(payload) {
    try {
      var p = JSON.parse(payload || "{}"), n = parseInt(p.value, 10)
      key = String(p.icon || "").toLowerCase()
      most = Math.max(1, parseInt(p.max || "100", 10) || 100)
      level = !isNaN(n) && !p.message
      value = level ? Math.max(0, Math.min(most, n)) : 0
      message = String(p.message || (level ? p.progressText || Math.round(value * 100 / most) + "%" : ""))
      icon = iconFor(/^(volume.*|muted?|micro.*|mic.*|bright.*|display|media.*|player.*)$/.test(key) || icons[key] ? key : String(p.icon || ""), value / most)
      // Silenced and heard again at the same place is not a push.
      var at = value / most, silent = at > 0 && /mute/.test(key), ended = level && !silent && (at === 0 || at === 1) && rested[kind(key)] === at
      if (level) rested[kind(key)] = silent ? -1 : at
      var ms = parseInt(p.duration === undefined ? "1200" : p.duration, 10)
      duration = isNaN(ms) ? 1200 : Math.max(0, ms)
      if (!opened) { filled.jump(level ? value / most : 0); wide.jump(goal) }
      // Pushed against the end, it gives a little, and is heard.
      if (ended) { push.velocity = value ? 260 : -260; push.running = true; Knock.end() }
      opened = true
      if (duration > 0) hiding.restart(); else hiding.stop()
      return true
    } catch (e) { return false }
  }
  function close() { opened = false }
  Timer { id: hiding; interval: root.duration; onTriggered: root.opened = false }

  ShellIpc {
    target: "osd"
    function show(payloadJson: string): string { return root.open(payloadJson) ? "ok" : "invalid payload: " + payloadJson }
    function close(): string { root.close(); return "ok" }
    function state(): string { return root.opened ? "open" : "closed" }
    function ping(): string { return "ok" }
  }

  readonly property real goal: level ? 316 : Math.min(460, 62 + words.implicitWidth + (message ? 14 : 0))
  Spring { id: grow; target: root.opened ? 1 : 0; kind: root.opened ? Pace.open : Pace.close }
  Spring { id: wide; target: root.goal; kind: Pace.move; rest: 0.1 }
  Spring { id: filled; target: root.level ? root.value / root.most : 0; kind: Pace.move }
  Spring { id: push; target: 0; kind: Pace.hop; rest: 0.05 }

  PanelWindow {
    id: win
    readonly property var here: Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
    property var where: null
    screen: where || Quickshell.screens[0] || null
    visible: root.opened || grow.value > 0.01
    color: "transparent"
    anchors { top: root.edge === "top"; bottom: root.edge === "bottom" }
    implicitWidth: 520; implicitHeight: 140
    exclusionMode: ExclusionMode.Normal
    WlrLayershell.namespace: "omarchy-osd"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {}
    Connections { target: root; function onOpenedChanged() { if (root.opened) win.where = Quickshell.screens.filter(function(s) { return s.name === win.here })[0] || null } }

    Item {
      width: wide.value; height: 52
      x: (parent.width - width) / 2 + push.value
      y: root.edge === "top" ? 10 - (1 - grow.value) * 70 : parent.height - height - 14 + (1 - grow.value) * 80
      scale: 0.8 + 0.2 * grow.value
      opacity: Math.min(1, Math.max(0, grow.value * 1.8))
      Glass { anchors.fill: parent; tint: Look.panel; deep: true }
      Pop { greets: true; x: 18; width: 26; height: parent.height; text: root.icon; font.pixelSize: 21 }
      Item {
        id: track
        visible: root.level
        x: 58; y: (parent.height - height) / 2; width: parent.width - 58 - 74; height: 6
        Rectangle { anchors.fill: parent; radius: 3; color: Qt.alpha(Look.text, 0.2) }
        Rectangle { width: Math.max(filled.value > 0.004 ? 6 : 0, Math.min(1.02, filled.value) * parent.width); height: 6; radius: 3; color: /mute|off/.test(root.key) ? Look.faint : Look.lit }
      }
      Roll { visible: root.level; anchors.right: parent.right; anchors.rightMargin: 20; anchors.verticalCenter: parent.verticalCenter; text: root.level ? root.message : ""; size: 15 }
      Label { id: words; visible: !root.level && text !== ""; x: 56; height: parent.height; width: parent.width - x - 20; text: root.level ? "" : root.message; font.pixelSize: 15; font.weight: Font.DemiBold }
    }
  }
}
