import QtQuick
import QtQuick.Effects
import qs.Commons as Commons
import "file:///usr/share/omarchy/shell/plugins/notifications/Security.js" as Security
import "../io.github.gabrielandre-math.skerry/plugin"

// What a notification looks like: the glass of the panels, the icon the program has in the dock, and buttons that
// give way when they are pressed. The card under it is still Omarchy's, and it knows what was said, for how long,
// and what each button does.
Item {
  id: face
  required property Item card
  required property Item thumb
  required property var service
  // Whether this is the monitor that measures the cards.
  property bool counts: true
  // Whether it joins others that are already there.
  property bool joins: false

  // Empty once the notification is gone and the card is on its way out.
  function of(name) { var r = card ? card.row : null; return r && r[name] !== undefined && r[name] !== null ? String(r[name]) : "" }
  readonly property string key: of("key")
  readonly property bool closed: !!card.place.leaving
  readonly property string words: card.redacted ? Commons.I18n.t("notifications.redactedSummary") : of("summary")
  // Some senders open the headline with a symbol and two spaces.
  readonly property var led: { var m = card.glyphLed ? /^\s*(\S+)\s{2,}([\s\S]*)$/u.exec(words) : null; return m ? { sign: m[1], rest: m[2] } : null }
  readonly property string title: led ? led.rest : words
  readonly property string sign: led ? led.sign : of("glyph")
  readonly property bool worded: card.hasBody
  readonly property var keys: card.allDeeds || []

  // The program, when it is one the dock knows. A site keeps the picture of the site.
  readonly property var entry: {
    var web = of("groupKey").indexOf("web:") === 0
    if (web || thumb.photo || thumb.best === "") return null
    return Store.entryFor(of("appIcon")) || (card.anonymous ? null : Store.entryFor(of("app")))
  }
  readonly property string kind: thumb.best !== "" ? thumb.photo ? "photo" : entry ? "app" : "icon" : sign !== "" ? "sign" : card.anonymous ? "" : "letter"

  readonly property int pad: 14
  readonly property int mark: kind === "" ? 0 : worded ? 40 : kind === "sign" ? 26 : 34
  readonly property real from: mark ? pad + mark + (kind === "sign" && !worded ? 10 : 12) : pad + 4
  readonly property real room: wide - from - pad - 4
  readonly property real stampRoom: stamp.text !== "" ? stamp.implicitWidth + 10 : 0

  // One or two short buttons stand on the line of the headline; anything more goes below, side by side.
  function keyWidth(k) { return Math.max(62, Math.ceil(small.advanceWidth(String(k.label || ""))) + 28) }
  readonly property var sizes: keys.map(keyWidth)
  readonly property real across: sizes.reduce(function(a, b) { return a + b }, 0) + Math.max(0, sizes.length - 1) * 6
  readonly property bool beside: !worded && keys.length > 0 && keys.length < 3 && Math.ceil(large.advanceWidth(title)) + 14 + stampRoom + across <= room + 4
  readonly property int columns: keys.length > 3 ? 2 : Math.max(1, keys.length)
  readonly property int rows: beside ? 0 : Math.ceil(keys.length / columns)
  readonly property bool offered: keys.length > 0 && card.showActions

  readonly property real rested: head.height + (worded ? 2 + Math.min(2, body.lineCount) * lines.height : 0)
  readonly property real drop: Math.max(0, (Math.max(mark, beside ? 30 : 0) - rested) / 2)
  readonly property real block: Math.max(mark, beside ? 30 : 0, drop + head.height + (worded ? 2 + body.height : 0))

  readonly property real wide: Math.min(card.maxWidth, 380)
  readonly property real tall: Math.round(pad * 2 + block + (offered && rows ? 12 + rows * 32 + (rows - 1) * 8 : 0)) - (worded ? 0 : 2)
  // After the deck has settled what it was doing, or the two would wait for each other.
  onTallChanged: Qt.callLater(tell)
  onWideChanged: Qt.callLater(tell)
  function tell() { if (counts && key !== "" && !closed) service.noteSize(key, wide, tall) }

  anchors.fill: card
  z: 1
  scale: 0.93 + 0.07 * born.value - 0.05 * (1 - stay.value) - 0.012 * push.value
  opacity: Math.max(0, 1 - Math.max(0, Math.abs(pull) - 16) / (wide * 0.42))
  transform: Translate { x: face.pull }
  Spring { id: born; property bool set: false; target: set || !face.joins ? 1 : 0; kind: Pace.open; Component.onCompleted: set = true }
  Spring { id: stay; target: face.closed ? 0 : 1; kind: Pace.unfold }
  Spring { id: push; target: hand.pressed && face.pull === 0 ? 1 : 0; kind: Pace.press }
  property real pull: 0
  Spring { id: back; target: 0; kind: Pace.move; rest: 0.2; onValueChanged: if (!hand.pulling) face.pull = value }

  FontMetrics { id: large; font.family: Look.font; font.pixelSize: 14; font.weight: Font.DemiBold }
  FontMetrics { id: small; font.family: Look.font; font.pixelSize: 13; font.weight: Font.Medium }
  FontMetrics { id: lines; font.family: Look.font; font.pixelSize: 13 }

  Glass { anchors.fill: parent; radius: 22; tint: Look.panel; deep: true }

  // A click opens it, another button sends it away, and so does pulling it to a side.
  MouseArea {
    id: hand
    anchors.fill: parent
    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
    cursorShape: Qt.PointingHandCursor
    preventStealing: true
    property real start: 0
    property real last: 0
    property real pace: 0
    property real moved: 0
    property bool pulling: false
    // Given back with the button still down.
    property bool spent: false
    Connections { target: Store; enabled: hand.pulling; function onEscaped() { hand.spent = true; hand.canceled() } }
    // The card moves under the pointer, so where it is comes from what does not move.
    function at(mouse) { return mapToItem(face.card, mouse.x, 0).x }
    onPressed: function(mouse) { start = last = at(mouse); pace = 0; pulling = spent = false }
    onPositionChanged: function(mouse) {
      if (!(mouse.buttons & Qt.LeftButton) || spent) return
      var x = at(mouse)
      if (!pulling && Math.abs(x - start) > 8) { pulling = true; start = x; last = x }
      if (!pulling) return
      pace = pace * 0.6 + (x - last) * 0.4; last = x; moved = Date.now()
      face.pull = x - start
    }
    onReleased: function(mouse) {
      if (spent) return
      if (!pulling) { if (containsMouse || Math.abs(at(mouse) - start) <= 8) { if (mouse.button === Qt.LeftButton) face.card.activated(); else face.card.dismissed() } return }
      // A hand that stopped before letting go did not throw it.
      if (Date.now() - moved > 90) pace = 0
      var away = Math.abs(face.pull) > 90 || Math.abs(face.pull) > 24 && Math.abs(pace) > 7 && pace * face.pull > 0
      back.jump(face.pull); back.velocity = pace * 60; pulling = false
      back.target = away ? (face.pull > 0 ? 1 : -1) * face.wide : 0
      back.running = true
      if (away) face.card.dismissed()
    }
    onCanceled: { back.jump(face.pull); pulling = false; back.target = 0; back.running = true }
  }

  Item {
    id: inside
    anchors.fill: parent
    clip: true
    opacity: face.card.contentOpacity

    Item {
      id: badge
      x: face.pad; y: face.pad - (face.worded ? 0 : 1) + (face.block - height) / 2 * (face.worded && face.block > 46 ? 0 : 1)
      width: face.mark; height: face.mark
      Loader {
        anchors.fill: parent
        sourceComponent: ({ photo: photo, app: app, icon: icon, sign: symbol, letter: letter })[face.kind] || null
      }
      Component { id: photo; RoundImage { radius: 10; source: face.card.reloading ? "" : face.thumb.best } }
      Component { id: app; Suit { entry: face.entry } }
      Component {
        id: icon
        Image {
          source: face.card.reloading ? "" : face.thumb.best
          sourceSize.width: 128; sourceSize.height: 128; fillMode: Image.PreserveAspectFit; smooth: true; mipmap: true; asynchronous: true
          layer.enabled: face.thumb.mono
          layer.effect: MultiEffect { brightness: 1; colorization: 1; colorizationColor: Look.text }
        }
      }
      Component {
        id: symbol
        Glyph {
          readonly property int code: String(text).codePointAt(0) || 0
          text: face.sign; font.pixelSize: face.worded ? 27 : 20; color: face.card.critical ? Look.crit : Look.text
          font.family: code >= 0xe900 && code <= 0xe9ff ? "omarchy" : Look.icons
        }
      }
      Component {
        id: letter
        Rectangle {
          radius: width * 0.27; color: Look.fillHover
          Label { anchors.centerIn: parent; text: (face.of("source") || face.of("app") || "?").charAt(0).toUpperCase(); font.pixelSize: 16; font.weight: Font.DemiBold; color: Look.dim }
        }
      }
    }

    Label {
      id: head
      x: face.from; y: face.pad - (face.worded ? 0 : 1) + face.drop
      width: face.room - face.stampRoom - (face.beside ? face.across + 14 : 0)
      text: face.title; font.pixelSize: 14; font.weight: Font.DemiBold
      wrapMode: Text.Wrap; maximumLineCount: face.card.bodyOpen ? 6 : 2
    }
    Label {
      id: stamp
      anchors.right: parent.right; anchors.rightMargin: face.pad + 4 + (face.beside ? face.across + 10 : 0)
      y: head.y; height: Math.min(head.height, large.height)
      text: face.card.ageText; font.pixelSize: 12; color: Look.dim
    }
    Text {
      id: body
      x: face.from; y: head.y + head.height + 2; width: face.room
      visible: face.worded
      textFormat: Text.StyledText
      text: face.card.redacted ? Commons.I18n.t("notifications.redactedBody") : face.of("bodyRich")
      color: Qt.alpha(Look.text, 0.78); linkColor: Look.accent
      font.family: Look.font; font.pixelSize: 13
      wrapMode: Text.Wrap; elide: Text.ElideRight; maximumLineCount: face.card.bodyLines
      onLinkActivated: function(url) { face.card.linkOpened(); Security.openExternalUrl(url) }
    }

    Repeater {
      model: face.keys
      Item {
        id: button
        required property var modelData
        required property int index
        readonly property int line: Math.floor(index / face.columns)
        readonly property int slot: index % face.columns
        readonly property int along: line < face.rows - 1 ? face.columns : face.keys.length - line * face.columns
        readonly property real share: (face.wide - face.pad * 2 - (along - 1) * 8) / along
        readonly property bool taken: modelData.kind === "code" && face.card.copiedCode === String(modelData.value)
        // The deck keeps the pointer to itself and says where it is.
        readonly property bool hot: face.offered && face.card.pointerOver(button)
        width: face.beside ? face.sizes[index] : share; height: face.beside ? 30 : 32
        x: face.beside ? face.wide - face.pad - face.across + face.sizes.slice(0, index).reduce(function(a, b) { return a + b + 6 }, 0) : face.pad + slot * (share + 8)
        y: face.beside ? face.pad - 1 + (face.block - height) / 2 : face.pad + face.block + 12 + line * 40
        opacity: face.offered ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Pace.fade } }
        scale: squeeze.value
        Spring { id: squeeze; target: touch.pressed ? 0.94 : 1; kind: Pace.press }
        Rectangle {
          anchors.fill: parent; radius: height / 2
          color: button.hot ? Qt.alpha(Look.text, 0.22) : Qt.alpha(Look.text, 0.12)
          Behavior on color { ColorAnimation { duration: Pace.tint } }
        }
        Splash { id: splash; anchors.fill: parent; radius: height / 2 }
        Label {
          anchors.centerIn: parent; width: Math.min(implicitWidth, parent.width - 16)
          text: button.taken ? "󰄬" : (face.card.selected && button.index < 9 ? (button.index + 1) + "  " : "") + String(button.modelData.label || "")
          font.family: button.taken ? Look.icons : Look.font
          font.pixelSize: 13; font.weight: Font.Medium
        }
        MouseArea {
          id: touch
          anchors.fill: parent; enabled: face.offered; cursorShape: Qt.PointingHandCursor
          onPressed: function(mouse) { splash.at(mouse.x, mouse.y) }
          onClicked: face.card.doDeed(button.modelData)
        }
      }
    }
  }

  // The one the keyboard is on.
  Rectangle { anchors.fill: parent; visible: face.card.selected; radius: 22; color: "transparent"; border.width: 2; border.color: Look.accent }

  Item {
    id: shut
    x: 5; y: 5; width: 20; height: 20
    readonly property bool wanted: face.card.hovered && face.card.contentOpacity > 0.5 && !face.closed && !hand.pulling
    readonly property bool hot: wanted && face.card.pointerOver(shut)
    visible: show.value > 0.01; opacity: Math.min(1, show.value); scale: 0.6 + 0.4 * show.value
    Spring { id: show; target: shut.wanted ? 1 : 0; kind: Pace.quick }
    Rectangle { anchors.fill: parent; radius: 10; color: shut.hot ? Look.text : Look.pane; border.width: 1; border.color: Look.line; Behavior on color { ColorAnimation { duration: Pace.tint } } }
    Glyph { anchors.fill: parent; text: "󰅖"; font.pixelSize: 11; color: shut.hot ? Look.pane : Look.text }
    MouseArea { anchors.fill: parent; anchors.margins: -3; enabled: shut.wanted; cursorShape: Qt.PointingHandCursor; onClicked: face.card.dismissed() }
  }
}
