import QtQuick
import qs.Commons
import "../io.github.gabrielandre-math.skerry/plugin"

// The hour over the password, and what waits below it. The screen is locked: unless the person chose otherwise there are
// hours and numbers here, and no names, titles or messages.
Item {
  id: front
  property var view: null
  property var screen: null
  // Straight on the wallpaper it is black or white, whichever reads there.
  readonly property color ink: Look.inkOn(screen, 3)
  // In the preview nothing is written, only shown.
  property bool live: true
  anchors.fill: parent
  readonly property string shows: Look.prefs.lockShows || "counts"
  readonly property real grown: Math.max(0.72, Math.min(1.3, height / 1080))
  readonly property bool whole: field !== null
  function t(k) { return Store.t("lock." + k) }

  // ---- the field of Omarchy, in glass and lower
  property Item field: null
  Spring { id: held; target: front.view && front.view.authenticatingPassword ? 1 : 0; kind: Pace.pop }
  function find(item, name) {
    for (var i = 0; i < item.children.length; i++) { var one = item.children[i], deeper = name in one ? one : find(one, name); if (deeper) return deeper }
    return null
  }
  Component.onCompleted: {
    var f = view ? find(view, "borderSpec") : null
    if (!f || !("radius" in f) || !("color" in f)) return
    f.anchors.centerIn = undefined
    f.width = Qt.binding(function() { return Math.round(336 * Math.max(0.9, front.grown)) })
    f.height = Qt.binding(function() { return Math.round(52 * Math.max(0.9, front.grown)) })
    f.x = Qt.binding(function() { return Math.round((front.width - f.width) / 2) })
    f.y = Qt.binding(function() { return Math.round(front.height * 0.585) })
    f.radius = Qt.binding(function() { return f.height / 2 })
    f.color = Qt.binding(function() { return Look.block })
    f.borderSpec = Qt.binding(function() { var bad = front.view.errorState === true; return { color: bad ? Look.crit : Qt.alpha(Look.text, 0.28), widths: { top: 1, right: 1, bottom: 1, left: 1 }, gradient: null } })
    f.opacity = Qt.binding(function() { return front.due(3) })
    // It breathes in when the password is taken.
    f.scale = Qt.binding(function() { return 0.94 + 0.06 * front.due(3) - 0.025 * held.value })
    field = f
  }

  // Each part comes in its turn: the hour, the field, and the cards one after the other.
  property real wave: 0
  NumberAnimation on wave { from: 0; to: 1; duration: Style.reduceMotion ? 0 : 1000 }
  function due(n) { if (Style.reduceMotion) return 1; var x = Math.max(0, Math.min(1, (wave * 1000 - 40 - n * 65) / 460)); return 1 - Math.pow(1 - x, 3) }

  Hour { id: hourNow; anchors.horizontalCenter: parent.horizontalCenter; y: Math.round(front.height * 0.13); grown: front.grown; ink: front.ink; opacity: front.due(0); scale: 1.06 - 0.06 * front.due(0) }
  Label {
    anchors.horizontalCenter: parent.horizontalCenter
    y: (front.field ? front.field.y - height - 16 : 0) + (1 - front.due(2)) * 14
    text: Store.firstName; font.pixelSize: Math.round(18 * front.grown); font.weight: Font.DemiBold; color: Look.inkOn(front.screen, 4); opacity: front.due(2)
  }

  // ---- the mark: it stirs with what is typed and runs while the password is checked
  Mark {
    id: mark
    width: Math.round(76 * front.grown)
    anchors.horizontalCenter: parent.horizontalCenter
    y: (front.field ? front.field.y - 16 - Math.round(24 * front.grown) - 22 - height : 0) + (1 - front.due(1)) * 14
    opacity: front.due(1); scale: 0.9 + 0.1 * front.due(1)
    hot: front.view !== null && front.view.authenticatingPassword === true
  }
  Connections { target: front.view; ignoreUnknownSignals: true; function onPasswordTextEdited() { mark.stir() } function onErrorStateChanged() { if (front.view.errorState === true) mark.sweep() } }

  // ---- Caps Lock, said before the password is refused for it
  readonly property alias caps: caps
  Caps {
    id: caps
    watched: front.live && front.view !== null && front.view.inputEnabled === true
    size: Math.round(18 * front.grown); ink: Look.text
    x: front.field ? Math.round(front.field.x + front.field.width - width - 18 - (front.view.fingerprintReserve || 0)) : 0
    y: front.field ? Math.round(front.field.y + (front.field.height - height) / 2) : 0
  }
  Label {
    visible: front.field !== null && caps.visible; opacity: caps.opacity
    anchors.horizontalCenter: parent.horizontalCenter; y: front.field ? front.field.y + front.field.height + 12 : 0
    text: front.t("caps"); font.pixelSize: Math.round(13 * front.grown); font.weight: Font.Medium; color: front.ink
  }

  // ---- what waits
  readonly property var next: { var e = Store.nextEvent; return e ? { time: e.time, title: e.title } : null }
  readonly property var kinds: { var out = []; Services.matters.forEach(function(i) { var k = out.find(function(o) { return o.id === (i.service || "") }); if (k) k.n++; else out.push({ id: i.service || "", n: 1 }) }); return out.slice(0, 5) }
  readonly property int tasks: Store.todos.filter(function(o) { return !o.done }).length
  Row {
    visible: front.shows !== "off"
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom; anchors.bottomMargin: Math.round(64 * front.grown)
    spacing: 14
    LockTile {
      rise: front.due(5)
      width: front.shows === "titles" && front.next ? 264 : 176
      head: front.t("next")
      Label { id: hour; height: 34; text: front.next ? front.next.time : front.t("next.none"); font.family: front.next ? Look.display : Look.font; font.pixelSize: front.next ? 27 : 14; font.weight: Font.DemiBold; font.features: ({ tnum: 1 }) }
      Label { visible: front.shows === "titles" && front.next !== null; x: hour.width + 14; height: 36; width: parent.width - x; text: front.next ? front.next.title : ""; wrapMode: Text.Wrap; maximumLineCount: 2; font.pixelSize: 13 }
    }
    LockTile {
      rise: front.due(6)
      visible: Services.on
      width: front.shows === "titles" && Services.matters.length ? 360 : Math.max(196, 36 + marks.width)
      head: front.t(Services.matters.length ? "waits" : "clear")
      Row {
        id: marks
        visible: front.shows !== "titles"; height: 34; spacing: 18
        Label { visible: !front.kinds.length; height: 34; text: front.t("clear.line"); font.pixelSize: 14; font.weight: Font.DemiBold }
        Repeater { model: front.kinds; Row { required property var modelData; height: 34; spacing: 8; ServiceMark { anchors.verticalCenter: parent.verticalCenter; service: modelData.id; size: 22 } Label { height: 34; text: modelData.n; font.family: Look.display; font.pixelSize: 24; font.weight: Font.DemiBold; font.features: ({ tnum: 1 }) } } }
      }
      Column {
        visible: front.shows === "titles"; width: parent.width; spacing: 3
        Repeater { model: front.shows === "titles" ? Services.matters.slice(0, 2) : []; Row { required property var modelData; spacing: 9; ServiceMark { anchors.verticalCenter: parent.verticalCenter; service: modelData.service || ""; size: 16 } Label { height: 22; width: 296; text: modelData.title; font.pixelSize: 13; font.weight: Font.Medium } } }
      }
    }
    LockTile {
      rise: front.due(7)
      visible: front.tasks > 0; width: 132; head: front.t("tasks")
      Label { height: 34; text: front.tasks; font.family: Look.display; font.pixelSize: 27; font.weight: Font.DemiBold; font.features: ({ tnum: 1 }) }
    }
    LockTile {
      rise: front.due(8)
      visible: Store.weatherTemp !== ""; width: 148; head: front.t("weather")
      Roll { y: (34 - height) / 2; text: Store.weatherTemp; family: Look.display; size: 27 }
      Symbol { anchors.right: parent.right; y: 5; name: Store.weatherName; size: 26; color: Look.warn }
    }
    LockTile {
      rise: front.due(9)
      id: music
      visible: Store.player !== null && Store.playing; width: 250; head: front.t("music")
      Shift { id: song; height: 20; width: parent.width - 44; text: Store.player ? Store.player.trackTitle || "" : ""; font.weight: Font.DemiBold }
      Shift { y: 20; height: 18; width: parent.width - 44; text: Store.player ? Store.player.trackArtist || "" : ""; font.pixelSize: 12; color: Look.dim }
      Press { anchors.right: parent.right; y: 0; width: 36; height: 36; radius: 18; enabled: front.live; base: Look.fill; onClicked: if (Store.player) Store.player.togglePlaying(); Pop { anchors.centerIn: parent; text: Store.playing ? "󰏤" : "󰐊"; font.pixelSize: 18 } }
    }
  }
}
