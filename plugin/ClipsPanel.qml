import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons
import "."

// What was copied, in the middle of the screen: search, look, paste.
PanelWindow {
  id: panel
  required property Item anchorItem
  property var bar: null
  property bool open: false
  property bool primed: false
  property int filter: 0
  property int at: 0
  signal dismissed()
  readonly property string tools: (Quickshell.env("OMARCHY_PATH") || "/usr/share/omarchy") + "/bin/"
  readonly property var kinds: [Store.t("clips.all"), Store.t("clips.images"), Store.t("clips.texts"), Store.t("clips.links")]
  function link(e) { return e.type === "text" && /^https?:\/\/\S+$/.test(String(e.text).trim()) }
  readonly property var shown: {
    var q = find.text.trim().toLowerCase(), out = [], kept = Store.stays, all = kept.concat(Store.clips)
    for (var n = 0; n < all.length; n++) {
      var e = all[n], image = e.type === "image", i = n - kept.length
      if (i < 0) i = Store.clips.findIndex(function(c) { return c.type === e.type && (image ? c.path === e.from : c.text === e.text) })
      else if (kept.length && Store.stayOf(e) >= 0) continue
      if (filter === 1 && !image || filter === 2 && (image || link(e)) || filter === 3 && !link(e)) continue
      if (q && (image || String(e.text).toLowerCase().indexOf(q) < 0)) continue
      out.push({ index: i, image: image, path: e.path || "", mime: e.mime || "", text: image ? "" : String(e.text || ""), when: n < kept.length ? "" : e.capturedAt || "", link: link(e), stay: n < kept.length ? n : -1 })
    }
    return out
  }
  readonly property var item: shown[Math.min(at, shown.length - 1)] || null
  onShownChanged: at = 0
  onOpenChanged: {
    Store.readClips(String(panel), open)
    if (open) { bundle.gone = false; primed = false; prime.restart(); find.text = ""; filter = 0; at = 0; Qt.callLater(function() { find.input.forceActiveFocus() }) }
  }

  function use(copyOnly) {
    if (!item) return
    var e = item
    dismissed()
    if (e.index < 0 && !e.image) Quickshell.execDetached(["bash", "-c", "jq -rj --argjson i \"$2\" '.[$i].text' \"$1\" | wl-copy; [[ -n $3 ]] || { sleep 0.15; wtype -M shift -k Insert -m shift; }", "_", Store.stayDir + "/list.json", String(e.stay), copyOnly ? "only" : ""])
    else if (e.image) Quickshell.execDetached([tools + "omarchy-clipboard-paste-file"].concat(copyOnly ? ["--copy-only"] : [], [e.mime, e.path]))
    else Quickshell.execDetached([tools + "omarchy-clipboard-paste-text", copyOnly ? "--copy-only" : "--shift-insert", "--history-index", String(e.index)])
  }
  function show() {
    if (!item) return
    var e = item
    dismissed()
    if (e.index >= 0) Quickshell.execDetached([tools + "omarchy-clipboard-open", "--history-index", String(e.index)])
    else if (e.image) Quickshell.execDetached(["omasnap", "--notify", e.path])
    else if (e.link) Quickshell.execDetached([tools + "omarchy-launch-browser", e.text.trim()])
    else Quickshell.execDetached(["bash", "-c", "f=$(mktemp --tmpdir=\"$XDG_RUNTIME_DIR\" XXXXXX.txt) && jq -rj --argjson i \"$2\" '.[$i].text' \"$1\" >\"$f\" && exec omarchy-launch-editor \"$f\"", "_", Store.stayDir + "/list.json", String(e.stay)])
  }
  function keep(e) { if (e) Store.toggleStay(e.image ? { type: "image", path: e.path, mime: e.mime } : { type: "text", text: e.text }) }

  // Pulled out into another program. The panel steps aside at once, so that it can be let go on what is behind.
  property bool away: false
  function pull(row, thumb, e) {
    chip.text = e.image ? "" : e.text.replace(/\s+/g, " ").trim().slice(0, 60)
    var shape = e.image ? thumb : chip
    shape.grabToImage(function(r) {
      if (!row.gripped) return
      bundle.Drag.mimeData = e.image ? { "text/uri-list": Util.fileUrl(e.path).toString() } : e.link ? { "text/uri-list": e.text.trim(), "text/plain": e.text.trim() } : { "text/plain": e.text }
      bundle.Drag.imageSource = r.url; panel.away = bundle.gone = true; bundle.Drag.active = true
    }, e.image ? Qt.size(96, 96) : Qt.size(chip.width, chip.height))
  }
  // What goes along with the pointer; painted out of sight.
  Rectangle {
    id: chip
    property string text: ""
    x: -2000; width: Math.min(280, chipText.implicitWidth + 28); height: 38; radius: 12; color: Look.solid; border.width: 1; border.color: Look.line
    Label { id: chipText; x: 14; width: Math.min(252, implicitWidth); height: parent.height; text: chip.text }
  }
  Item {
    id: bundle
    property bool gone: false
    Drag.dragType: Drag.Automatic; Drag.supportedActions: Qt.CopyAction; Drag.proposedAction: Qt.CopyAction
    // Qt reports no taker here even when there was one, so the panel closes either way.
    // Given up with Esc, the panel is there again.
    property bool fled: false
    property real since: 0
    Connections { target: Store; enabled: panel.away; function onEscaped() { bundle.fled = true; bundle.since = Date.now() } }
    Drag.onDragFinished: { Drag.active = false; ended.restart() }
    // The word about the key may come just after.
    Timer { id: ended; interval: 50; onTriggered: { if (bundle.fled) bundle.gone = false; else panel.dismissed(); panel.away = bundle.fled = false } }
  }
  Region { id: nothing }
  mask: away ? nothing : null
  function step(d) { at = Math.max(0, Math.min(shown.length - 1, at + d)) }

  screen: anchorItem && anchorItem.QsWindow.window ? anchorItem.QsWindow.window.screen : null
  visible: open || grow.value > 0.01
  color: "transparent"
  exclusionMode: ExclusionMode.Ignore
  anchors { top: true; bottom: true; left: true; right: true }
  WlrLayershell.namespace: "skerry"
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: !open ? WlrKeyboardFocus.None : primed ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
  // Exclusive until the keyboard is really here, however long the window takes to come up.
  Timer { id: prime; property int tries: 0; interval: 60; repeat: true; onRunningChanged: tries = 0; onTriggered: if ((++tries > 1 && here.Window.active) || tries > 25) { stop(); panel.primed = true } }
  Item { id: here }
  Spring { id: grow; target: panel.open ? 1 : 0; kind: panel.open ? Pace.move : Pace.close }
  MouseArea { anchors.fill: parent; onPressed: panel.dismissed() }

  Item {
    anchors.centerIn: parent
    width: Math.min(820, panel.width - 40); height: Math.min(560, panel.height - 120)
    scale: 0.94 + 0.06 * grow.value
    opacity: panel.away || !panel.open && bundle.gone ? 0 : Math.min(1, Math.max(0, grow.value * 1.6))
    Tips {}
    Glass { anchors.fill: parent; radius: Look.panelRadius; tint: Look.panel; deep: true }
    MouseArea { anchors.fill: parent }

    Field {
      id: find
      x: 16; y: 16; width: parent.width - 32 - tabs.width - 10; height: 42; icon: "󰍉"; hint: Store.t("clips.find")
      input.Keys.onPressed: function(e) {
        e.accepted = true
        if (e.key === Qt.Key_Escape) { if (!panel.away && Date.now() - bundle.since > 300) panel.dismissed() }
        else if (e.key === Qt.Key_Down) panel.step(1)
        else if (e.key === Qt.Key_Up) panel.step(-1)
        else if (e.key === Qt.Key_PageDown) panel.step(7)
        else if (e.key === Qt.Key_PageUp) panel.step(-7)
        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) panel.use((e.modifiers & Qt.ControlModifier) !== 0)
        else if (e.key === Qt.Key_P && (e.modifiers & Qt.ControlModifier)) panel.keep(panel.item)
        else if (e.key === Qt.Key_Tab) panel.filter = (panel.filter + 1) % 4
        else e.accepted = false
      }
    }
    Segments {
      id: tabs
      anchors.right: parent.right; anchors.rightMargin: 16; y: 16; cell: 36; radius: 12
      options: panel.kinds.map(function(k, i) { return [i, k] }); value: panel.filter; onChosen: function(to) { panel.filter = to }
    }

    ListView {
      id: list
      Reel { flick: list }
      x: 16; y: 70; width: Math.round(parent.width * 0.54) - 16; height: parent.height - y - 48
      clip: true; spacing: 2; boundsBehavior: Flickable.StopAtBounds
      model: panel.shown
      currentIndex: panel.at; highlightMoveDuration: Look.prefs.calm ? 0 : 170; highlightMoveVelocity: -1; highlightResizeDuration: 0
      highlight: Rectangle { z: 2; radius: 12; color: Qt.alpha(Look.accent, 0.12); border.width: 1.5; border.color: Look.accent }
      delegate: Press {
        id: row
        required property var modelData
        required property int index
        width: ListView.view.width; height: 54; radius: 12; activeFocusOnTab: false
        onClicked: function(m) { if (m.x > width - 44) panel.keep(modelData); else panel.at = index }
        pulls: true; onPulled: panel.pull(row, thumb, modelData)
        readonly property real here: index > 9 ? 1 : Math.max(0, Math.min(1, grow.value * 2.4 - 0.5 - index * 0.13))
        opacity: here; transform: Translate { y: (1 - row.here) * 20 }
        RoundImage { id: thumb; visible: row.modelData.image; x: 8; y: 8; width: 38; height: 38; radius: 10; pixels: 80; source: row.modelData.image ? Util.fileUrl(row.modelData.path) : "" }
        Rectangle { visible: swatch.test(row.modelData.text); readonly property var swatch: /^#[0-9a-fA-F]{6}$/; x: 8; y: 8; width: 38; height: 38; radius: 10; color: visible ? row.modelData.text : "transparent" }
        Glyph { visible: !row.modelData.image && !/^#[0-9a-fA-F]{6}$/.test(row.modelData.text); x: 8; width: 38; height: parent.height; text: row.modelData.link ? "󰌹" : "󰈙"; font.pixelSize: 18; color: Look.dim }
        Label { x: 58; y: under.text ? 9 : 18; width: parent.width - 104; text: row.modelData.image ? Store.t("clips.image") : row.modelData.text.replace(/\s+/g, " ").trim().slice(0, 160) }
        Label { id: under; x: 58; y: 29; width: parent.width - 104; font.pixelSize: 11; color: Look.dim; text: row.modelData.when + (row.modelData.image || row.modelData.text.length < 60 ? "" : (row.modelData.when ? "    " : "") + Store.t("clips.chars").arg(row.modelData.text.length)) }
        Pop { anchors.right: parent.right; width: 44; height: parent.height; opacity: row.modelData.stay >= 0 || row.hovered || panel.at === row.index ? 1 : 0; text: row.modelData.stay >= 0 ? "󰐃" : "󰤱"; font.pixelSize: 15; color: row.modelData.stay >= 0 ? Look.accent : Look.dim; Behavior on opacity { NumberAnimation { duration: Pace.tint } } }
      }
    }
    Label { visible: panel.shown.length === 0; x: list.x; y: list.y; width: list.width; height: list.height; horizontalAlignment: Text.AlignHCenter; color: Look.dim; text: Store.t("clips.none") }

    Rectangle {
      x: list.x + list.width + 12; y: 70; width: parent.width - x - 16; height: list.height; radius: 16; color: Look.fill
      Image { visible: !!panel.item && panel.item.image; x: 12; y: 12; width: parent.width - 24; height: parent.height - 78; fillMode: Image.PreserveAspectFit; asynchronous: true; sourceSize.width: 700; source: visible ? Util.fileUrl(panel.item.path) : "" }
      Flickable {
        id: reading
        Reel { flick: reading }
        visible: !!panel.item && !panel.item.image
        x: 16; y: 14; width: parent.width - 32; height: parent.height - 82; clip: true; contentHeight: full.implicitHeight; boundsBehavior: Flickable.StopAtBounds
        Label { id: full; width: parent.width; wrapMode: Text.Wrap; elide: Text.ElideNone; lineHeight: 1.2; color: panel.item && panel.item.link ? Look.accent : Look.text; text: panel.item && !panel.item.image ? panel.item.text.slice(0, 6000) : "" }
      }
      Row {
        visible: !!panel.item
        x: 12; y: parent.height - 52; spacing: 8
        Act { strong: true; width: 118; height: 40; radius: 12; size: 13; weight: Font.DemiBold; text: Store.t("clips.paste"); onClicked: panel.use(false) }
        Act { pad: 28; height: 40; radius: 12; base: Look.fill; size: 13; text: Store.t("clips.copy"); onClicked: panel.use(true) }
        Act { pad: 28; height: 40; radius: 12; base: Look.fill; size: 13; text: Store.t("clips.open"); onClicked: panel.show() }
      }
    }

    Row {
      x: 18; y: parent.height - 40; height: 28; spacing: 7
      Repeater {
        model: [["Enter", "clips.paste"], ["Ctrl + Enter", "clips.copy"], ["Ctrl + P", "clips.keep"], ["Tab", "clips.all"], ["Esc", "clips.close"]].filter(function(k) { return k[0] !== "Tab" })
        Row {
          id: tip
          required property var modelData
          spacing: 7; height: parent.height
          Rectangle { anchors.verticalCenter: parent.verticalCenter; width: key.implicitWidth + 14; height: 22; radius: 8; color: Look.fill; Label { id: key; anchors.centerIn: parent; text: tip.modelData[0]; font.pixelSize: 11 } }
          Label { height: parent.height; text: Store.t(tip.modelData[1]); font.pixelSize: 11; color: Look.dim; rightPadding: 10 }
        }
      }
    }
    Roll { anchors.right: parent.right; anchors.rightMargin: 20; y: parent.height - 40 + (28 - height) / 2; size: 11; weight: Font.Normal; color: Look.dim; text: Store.t("clips.count").arg(panel.shown.length) }
  }
}
