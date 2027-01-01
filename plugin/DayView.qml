import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import qs.Commons as Commons
import "."

// The whole screen for the day, when the person arrives: what the assistant makes of it, what is asked of them, what happened
// while they were away, and the gadgets that go with it. One button, Enter or Esc and the desktop is there.
PanelWindow {
  id: day
  required property Item anchorItem
  property var bar: null
  property string edge: ""
  property bool open: false
  signal dismissed()

  screen: anchorItem && anchorItem.QsWindow.window ? anchorItem.QsWindow.window.screen : null
  visible: open || come.value > 0.004
  color: "transparent"
  exclusionMode: ExclusionMode.Ignore
  anchors { top: true; bottom: true; left: true; right: true }
  WlrLayershell.namespace: "skerry-day"
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: !open ? WlrKeyboardFocus.None : primed ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
  mask: Region { item: day.open ? all : null }
  property bool primed: false
  Timer { id: prime; property int tries: 0; interval: 60; repeat: true; onRunningChanged: tries = 0; onTriggered: if ((++tries > 1 && all.Window.active) || tries > 25) { stop(); day.primed = true } }
  function t(k) { return Store.t("day." + k) }

  onOpenChanged: {
    Daily.showing = open
    if (open) {
      primed = false
      Daily.refresh(true); Services.recall(); Services.look()
      wave = 0; unlocked = Daily.locked; guided = false; presenting = false; held = false
      if (made && !Daily.locked) day.begin()
    } else { pause.stop(); presenting = false; awaited = false }
  }
  // It may be open before it is whole: then it begins when it is.
  property bool made: false
  Component.onCompleted: { made = true; if (open && !Daily.locked && wave === 0) day.begin() }
  // Behind the lock it waits, and rises when the screen is free.
  property bool unlocked: false
  property bool held: false
  // It begins with what happened already read, and does not wait long for it.
  Timer { id: hold; interval: 800; onTriggered: day.begin() }
  Connections { target: Daily; function onFreshChanged() { if (Daily.fresh && hold.running) { hold.stop(); day.begin() } } }
  function begin() {
    if (!Daily.fresh && !hold.running && wave === 0 && !held) { held = true; hold.start(); return }
    wind.puff()
    prime.restart()
    if (Commons.Style.reduceMotion) wave = 1; else waving.restart()
    Daily.note("seen")
    if (Services.on && !Commons.Style.reduceMotion && Look.prefs.dayTalk !== false && Daily.presented !== about) { present(); Qt.callLater(function() { if (day.open) all.forceActiveFocus() }) }
    else Qt.callLater(function() { if (day.open) ask.input.forceActiveFocus() })
  }

  // ---- the assistant presents it: it says what each part is about as that part comes
  readonly property string about: Store.today + (Daily.told ? Daily.told.id : "")
  property bool guided: false
  property bool presenting: false
  Binding { target: Lights; property: "talking"; value: day.open && (day.presenting || day.awaited || Daily.writing !== null) }
  property var script: []
  property int act: -1
  // What came before is there already; everything is, once it was presented.
  property int floor: -1
  property real turn: 0
  property string line: ""
  // It was still reading when it began.
  property bool awaited: false
  readonly property string scene: presenting && act >= 0 && act < script.length ? script[act] : ""
  NumberAnimation { id: turning; target: day; property: "turn"; from: 0; to: 1; duration: 1100 / Look.prefs.speed }
  Timer { id: pause; onTriggered: day.next() }
  function order(name) { return script.indexOf(name) }
  function shown(name, n, nth) {
    if (!guided) return due(n)
    var a = order(name)
    if (a <= floor) return 1
    if (a > act) return 0
    var x = Math.max(0, Math.min(1, (turn * 1100 - nth * 85) / 520)); return 1 - Math.pow(1 - x, 3)
  }
  function has(name) { return name === "away" ? happened.length > 0 : name === "first" ? !!(Daily.brief && Daily.brief.first) : true }
  function present() {
    awaited = !Daily.brief && (Daily.writing !== null || Daily.waited || Daily.page.brief === "asked")
    script = awaited ? ["hello", "away", "day", "asks", "first"] : ["hello", "asks", "away", "day", "first"]
    guided = true; presenting = true; floor = -1; act = -1; hero.jump(1); next()
  }
  function next() {
    if (floor < act) floor = act
    // Looked at when its turn comes: what was still being read may be there by then.
    do act++; while (act < script.length && !has(script[act]))
    if (act >= script.length) { settle(); return }
    line = lineOf(script[act])
    turning.restart()
    var n = line.split(/\s+/).length
    pause.interval = (700 + n * 75 + Math.max(1500, n * 190)) / Look.prefs.speed; pause.restart()
  }
  // Everything is there, and it may be used.
  function settle() { pause.stop(); presenting = false; Daily.presented = about; if (open) ask.input.forceActiveFocus() }
  function skip() { floor = act; act = script.length; turning.restart(); settle() }
  // What it was reading has come: it says that part now.
  Connections { target: Daily; function onBriefChanged() { if (!day.open || day.presenting || !day.awaited || !Daily.brief) return; day.awaited = false; day.script = ["asks", "first"]; day.floor = 9; day.act = -1; day.presenting = true; day.next() } }
  function lineOf(name) {
    var talk = Daily.brief && Daily.brief.talk || {}, list = Services.matters
    if (name === "asks") return awaited && !Daily.brief ? t("say.reading") : talk.needs ? bare(talk.needs) : !list.length ? t("say.none") : list.length === 1 ? t("say.one").arg(list[0].title) : t("say.many").arg(list.length).arg(list[0].title)
    if (name === "day") return talk.day ? bare(talk.day) : t("say.rest")
    if (name === "first") return t("say.first")
    if (name !== "away") return summary
    var p = Daily.page, parts = p.fell.slice(0, 2).map(function(f) { return f.times > 1 ? t("say.fell.times").arg(f.title).arg(f.times) : t("fell").arg(f.title) })
    if (p.did.length) parts.push(p.did.length === 1 ? t("say.did") : t("say.did.many").arg(p.did.length))
    var who = p.callers.slice(0, 2).map(function(c) { return c.name })
    if (who.length) parts.push(t(who.length > 1 ? "say.call.many" : "say.call").arg(who.join(t("say.and"))))
    return t("say.away").arg(parts.length > 1 ? parts.slice(0, -1).join(", ") + t("say.and") + parts[parts.length - 1] : parts[0])
  }
  function bare(text) { return String(text).trim().replace(/\.$/, "") }
  readonly property string summary: bare(Daily.told ? Daily.told.cause.split("\n")[0] : plain)
  Spring { id: hero; target: day.scene === "hello" ? 1 : 0; kind: Pace.drift; rest: 0.002 }
  Connections { target: Daily; function onLockedChanged() { if (!Daily.locked && day.open && day.wave === 0) day.begin() } }
  Component.onDestruction: if (open) Daily.showing = false
  // What it answers now is on the screen already.
  Timer { interval: 15000; running: day.open; repeat: true; triggeredOnStart: true; onTriggered: sight.setText(String(Math.floor(Date.now() / 1000))) }
  Sight { id: sight }
  Spring { id: come; target: day.open ? 1 : 0; kind: day.open ? Pace.fill : Pace.unfold; rest: 0.002 }
  property real wave: 0
  NumberAnimation { id: waving; target: day; property: "wave"; from: 0; to: 1; duration: 900 / Look.prefs.speed }
  function due(n) { var x = Math.max(0, Math.min(1, (wave * 900 - 120 - n * 62) / 420)); return 1 - Math.pow(1 - x, 3) }
  // A part that rises into its place when its turn comes.
  component Part: Item {
    id: part
    property int turn: 0
    // The part of the presentation that it belongs to, and its place in it.
    property string scene: "hello"
    property int nth: 0
    readonly property real here: day.shown(scene, turn, nth)
    // While it speaks of one thing the others stand back.
    property real back: day.presenting && scene !== "hello" && day.scene !== "first" && day.scene !== scene ? 0.42 : 1
    Behavior on back { NumberAnimation { duration: Pace.slow; easing.type: Easing.InOutQuad } }
    opacity: here * back * Math.min(1, come.value * 1.2)
    scale: 0.965 + 0.035 * here
    transform: Translate { y: (1 - part.here) * 30 - (day.open ? 0 : (1 - come.value) * 22) }
  }
  component Card: Part {
    id: card
    default property alias body: inner.data
    property bool lights: true
    Glass { anchors.fill: parent; radius: 26; tint: Look.block; deep: true }
    Aura { radius: 26; lit: true; visible: opacity > 0; opacity: card.lights && day.scene === card.scene ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Pace.slow } } }
    Item { id: inner; anchors.fill: parent }
  }

  readonly property real grown: Math.max(0.8, Math.min(1.2, height / 1080))
  readonly property bool narrow: width < 1500
  readonly property real rim: narrow ? 48 : 84
  readonly property real span: Math.min(width - rim * 2, 1640)
  readonly property real deep: Math.min(height - Math.max(76, height * 0.13), 940)
  readonly property real gadgetWide: 328
  readonly property real gap: narrow ? 40 : 68
  readonly property real rest: span - gadgetWide - gap * 2
  readonly property real sayWide: Math.min(560, rest * 0.5)
  readonly property real listWide: rest - sayWide

  Item {
    id: all
    anchors.fill: parent
    focus: true
    Keys.onEscapePressed: day.dismissed()
    Keys.onPressed: function(e) {
      if (!day.presenting || e.key === Qt.Key_Escape || e.key >= Qt.Key_Shift && e.key <= Qt.Key_ScrollLock || e.key === Qt.Key_Super_L || e.key === Qt.Key_Super_R) return
      day.skip(); e.accepted = true
      if (e.text.length === 1 && e.text > " ") ask.input.text = e.text
    }
    MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: if (day.presenting) day.skip(); else day.dismissed() }

    // The wallpaper itself, out of focus: the desktop comes back through it.
    Item {
      anchors.fill: parent
      opacity: Math.min(1, come.value)
      Rectangle { anchors.fill: parent; color: Commons.Color.background }
      Image { id: paper; anchors.fill: parent; visible: false; source: Look.paper; sourceSize.width: 640; fillMode: Image.PreserveAspectCrop; asynchronous: false; smooth: true }
      MultiEffect { anchors.fill: parent; scale: day.unlocked ? 1 : 1.1 - 0.1 * day.due(0); source: paper; autoPaddingEnabled: false; blurEnabled: true; blur: 1; blurMax: 128; blurMultiplier: 1.25; contrast: -0.08 }
      Rectangle { anchors.fill: parent; color: Commons.Color.background; opacity: (Look.pale ? 0.42 : 0.5) * day.due(0) }
    }
    // The light of the mark comes in with the person, over the whole screen.
    Breath { id: wind; anchors.fill: parent; radius: 0; open: day.open; keeps: false; power: 0.36; grain: height * 0.62; span: 2300; origin: Qt.point(width / 2, height * 0.49) }
    // The hour and the mark of the locked screen leave as the day comes.
    Mark {
      visible: leaving.visible; width: Math.round(76 * leaving.grown); drawn: 1; hot: true
      anchors.horizontalCenter: parent.horizontalCenter; y: day.height * 0.49 - height / 2
      opacity: Math.max(0, 1 - 2 * leaving.gone); scale: 1 + 0.5 * leaving.gone
    }
    Hour {
      id: leaving
      readonly property real gone: { var x = Math.min(1, day.wave * 900 / 380); return x * x * (3 - 2 * x) }
      visible: day.unlocked && gone < 1
      anchors.horizontalCenter: parent.horizontalCenter
      y: Math.round(day.height * 0.13) - 90 * gone; opacity: 1 - gone; scale: 1 - 0.1 * gone
      grown: Math.max(0.72, Math.min(1.3, day.height / 1080)); ink: Look.inkOn(day.screen, 3)
    }

    Label { anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 26; text: day.t("skip"); font.pixelSize: 12; color: Look.dim; opacity: day.presenting && day.act > 0 ? 0.8 : 0; Behavior on opacity { NumberAnimation { duration: Pace.slow } } }

    Item {
      id: body
      // As tall as what is in it, so that it stands in the middle of the screen.
      width: day.span; height: Math.min(day.deep, Math.max(side.height, lists.height, saying.height + 100, 520))
      anchors.centerIn: parent

      // ---- what there is to say
      Item {
        id: words
        width: day.sayWide; height: parent.height
        // It begins in the middle of the screen, alone, and makes room for the rest.
        transform: Translate { x: hero.value * (day.span - day.sayWide) / 2; y: hero.value * (words.height - speechPart.y - speechPart.height) / 2 }
        Column {
          id: saying
          width: parent.width
          spacing: 0
          Part {
            visible: Services.on || Look.edition !== ""; turn: 0; width: parent.width; height: mark.height + 18
            Sigil {
              id: mark
              size: Math.round(46 * day.grown); draws: day.open; transformOrigin: Item.Left; scale: 1 + 0.35 * hero.value
              busy: day.presenting && say.speaking || day.awaited || Daily.writing !== null; calling: day.presenting
              MouseArea { anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Services.on ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: if (!Services.on) mark.draw(); else if (day.presenting) day.skip(); else again.start() }
            }
            Link { visible: Services.on; anchors.left: mark.right; anchors.leftMargin: 16; anchors.verticalCenter: mark.verticalCenter; text: day.t("again"); opacity: day.presenting ? 0 : 1; enabled: !day.presenting; Behavior on opacity { NumberAnimation { duration: Pace.turn } } onClicked: again.start() }
          }
          Part {
            turn: 0; width: parent.width; height: hello.height + 30
            Label { id: hello; width: parent.width; text: { var h = Store.now.getHours(); return Store.t(h < 5 ? "greet.night" : h < 12 ? "greet.morning" : h < 18 ? "greet.afternoon" : "greet.evening").arg(Store.firstName) } font.family: Look.display; font.pixelSize: Math.round(48 * day.grown); font.weight: Font.DemiBold; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 26 }
            Row {
              y: hello.height + 6; spacing: 18
              Label { text: Store.locale.toString(Store.now, Store.t("cal.day")); font.pixelSize: 15; color: Look.dim }
              Row {
                visible: Store.weatherTemp !== ""; spacing: 7
                Symbol { anchors.verticalCenter: parent.verticalCenter; name: Store.weatherName; size: 18; color: Look.dim }
                Label { text: Store.weatherTemp; font.pixelSize: 15; color: Look.dim }
              }
            }
          }
          Item { width: 1; height: Math.round(44 * day.grown) }
          Part {
            id: speechPart
            turn: 1; nth: 2; width: parent.width; height: say.height
            Speech {
              id: say
              width: parent.width; size: Math.round(25 * day.grown); going: day.wave > 0.12
              pace: day.presenting ? 75 : 38
              text: day.presenting ? day.line : day.summary
            }
          }
          Item { width: 1; height: 18; visible: status.visible }
          // While it reads, what it is reading.
          Part {
            id: status
            turn: 2; nth: 4; width: parent.width; height: 24
            visible: Daily.writing !== null || Daily.waited
            Row {
              spacing: 9
              Repeater { model: Services.links.filter(function(l, i, a) { return a.findIndex(function(o) { return o.id === l.id }) === i }).slice(0, 6); ServiceMark { id: seen; required property var modelData; required property int index; service: modelData.id; size: 18; opacity: 0.45
                SequentialAnimation on opacity { running: status.visible && day.open && !Commons.Style.reduceMotion; loops: Animation.Infinite; PauseAnimation { duration: seen.index * 170 } NumberAnimation { to: 1; duration: 420; easing.type: Easing.InOutSine } NumberAnimation { to: 0.45; duration: 420; easing.type: Easing.InOutSine } PauseAnimation { duration: 1000 - seen.index * 170 } } } }
              Label { height: 18; text: day.t("reading"); font.pixelSize: 13; color: Look.dim }
            }
          }
          Item { width: 1; height: 26; visible: first.visible }
          Part {
            id: first
            readonly property string text: Daily.brief && Daily.brief.first ? Daily.brief.first.replace(/\.$/, "") : ""
            visible: text !== ""; turn: 3; scene: "first"; width: parent.width; height: begin.height
            Rectangle { width: 3; height: parent.height; radius: 1.5; color: Look.accent }
            Label { id: begin; x: 17; width: parent.width - 17; text: first.text; wrapMode: Text.Wrap; maximumLineCount: 4; lineHeight: 1.2; font.pixelSize: 15 }
          }
          Item { width: 1; height: 26; visible: offers.visible }
          Part {
            id: offers
            readonly property var list: (Daily.brief && Daily.brief.next || []).slice(0, 3)
            visible: list.length > 0 && day.deep > 600; turn: 4; scene: "first"; nth: 2; width: parent.width; height: could.height
            Column {
              id: could
              x: -12; width: parent.width + 12; spacing: 2
              Repeater {
                model: offers.list
                Press {
                  id: offer
                  required property string modelData
                  width: could.width; height: line.height + 20; radius: 14
                  Label { id: line; x: 12; y: 10; width: parent.width - 48; text: offer.modelData.replace(/\.$/, ""); wrapMode: Text.Wrap; maximumLineCount: 2; color: Qt.alpha(Look.text, 0.82); font.pixelSize: 14 }
                  Glyph { anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; text: "󰁔"; font.pixelSize: 15; color: offer.hovered ? Look.text : Look.faint }
                  onClicked: day.send(offer.modelData)
                }
              }
            }
          }
        }
        Part {
          turn: 7; scene: "first"; nth: 4
          anchors.bottom: parent.bottom
          width: parent.width; height: 48
          Rectangle { visible: Services.on; width: parent.width - go.width - 12; height: 48; radius: 24; color: Qt.alpha(Look.text, 0.1); border.width: 1; border.color: Qt.alpha(Look.text, ask.input.activeFocus ? 0.3 : 0.12)
            Field { id: ask; anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; bare: true; size: 15; hint: Store.t("as.say"); onAccepted: if (text.trim()) day.send(text); else day.dismissed(); input.Keys.onEscapePressed: day.dismissed() } }
          Press {
            id: go
            anchors.right: Services.on ? parent.right : undefined
            width: goWord.implicitWidth + 44; height: 48; radius: 24; base: Look.accent; hover: Qt.lighter(Look.accent, 1.1); onClicked: day.dismissed()
            Label { id: goWord; anchors.centerIn: parent; text: day.t("begin"); font.pixelSize: 15; font.weight: Font.DemiBold; color: Look.accentText }
          }
        }
      }

      // ---- what is asked of the person, and what happened without them
      Column {
        id: lists
        x: day.sayWide + day.gap; width: day.listWide; spacing: 14
        Card {
          turn: 2; scene: "asks"; width: parent.width; height: Math.min(asks.height + 66, day.deep * 0.62)
          Behavior on height { enabled: day.wave >= 1; NumberAnimation { duration: Pace.turn; easing.type: Easing.OutCubic } }
          clip: false
          Label { x: 22; y: 18; text: day.t("asks"); font.pixelSize: 15; font.weight: Font.DemiBold }
          Label { anchors.right: parent.right; anchors.rightMargin: 22; y: 19; text: Services.matters.length || ""; color: Look.dim; font.features: ({ tnum: 1 }) }
          Flickable {
            id: asked
            Reel { flick: asked }
            x: 22; y: 48; width: parent.width - 44; height: parent.height - 60; contentHeight: asks.height; clip: true; boundsBehavior: Flickable.StopAtBounds; interactive: contentHeight > height
            Column {
              id: asks
              width: parent.width; spacing: 4
              Label { visible: !Services.matters.length; height: 34; text: day.t(Services.on ? "asks.none" : "asks.off"); color: Look.dim; width: parent.width }
              Repeater { model: ScriptModel { values: Services.matters.slice(0, 8); objectProp: "title" } Matter { id: ask_; required property var modelData; required property int index; one: modelData; transform: Translate { x: (1 - day.shown("asks", 4 + ask_.index, 2 + ask_.index)) * 22 } onAsked: function(text) { day.send(text) } onWent: day.dismissed() } }
            }
          }
        }
        Card {
          readonly property var list: day.happened
          turn: 4; scene: "away"; width: parent.width; height: 56 + (list.length ? list.length * 44 : 38)
          // On the first time of all there is no absence to tell about.
          visible: (!Daily.page.booted || Daily.page.since > 0) && (y + height <= day.deep + 2 || y < 10)
          Label { x: 22; y: 18; text: day.t("away"); font.pixelSize: 15; font.weight: Font.DemiBold }
          Label { visible: Daily.page.since > 0; anchors.right: parent.right; anchors.rightMargin: 22; y: 19; text: day.t("since").arg(Services.when(Daily.page.since)); color: Look.dim; font.pixelSize: 12; font.features: ({ tnum: 1 }) }
          Label { visible: !parent.parent.list.length; x: 22; y: 46; height: 30; text: day.t("away.none"); color: Look.dim }
          Column {
            x: 22; y: 48; width: parent.width - 44
            Repeater {
              model: day.happened
              Item {
                id: event
                required property var modelData
                required property int index
                width: parent.width; height: 44
                readonly property real here: day.shown("away", 6 + index, 1 + index)
                opacity: here; transform: Translate { x: (1 - event.here) * 18 }
                Loader { width: 26; height: 26; y: 9; sourceComponent: event.modelData.entry ? suit : event.modelData.sign ? sign : letter }
                Component { id: suit; Suit { entry: event.modelData.entry } }
                Component { id: sign; Glyph { text: event.modelData.sign; font.pixelSize: 19; color: event.modelData.bad ? Look.warn : Look.dim } }
                Component { id: letter; Rectangle { radius: 7; color: Look.fillHover; Label { anchors.centerIn: parent; text: event.modelData.title.charAt(0).toUpperCase(); font.pixelSize: 12; font.weight: Font.DemiBold; color: Look.dim } } }
                Label { id: what; x: 40; height: 44; width: Math.min(implicitWidth, parent.width * 0.5); text: event.modelData.title; font.weight: Font.Medium }
                Label { x: what.x + what.width + 14; height: 44; width: parent.width - x; horizontalAlignment: Text.AlignRight; text: event.modelData.line; color: Look.dim; font.pixelSize: 12 }
              }
            }
          }
        }
      }

      // ---- the gadgets that go with it, as many as fit
      Column {
        id: side
        x: day.span - day.gadgetWide; width: day.gadgetWide; spacing: 12
        component Gadget: Card {
          id: gadget
          scene: "day"; lights: false
          property string file: ""
          readonly property Item in_: loaded.item
          visible: in_ !== null && in_.shown !== false && y + height <= day.deep + 2
          height: in_ ? in_.implicitHeight : 0
          Loader { id: loaded; anchors.fill: parent; source: gadget.file; onLoaded: if (item.seen !== undefined) item.seen = Qt.binding(function() { return day.open }) }
          Connections { target: gadget.in_; ignoreUnknownSignals: true; function onWantsKeys() {} }
        }
        Gadget { turn: 3; lights: true; width: parent.width; file: "GadgetAgenda.qml" }
        Gadget { turn: 4; nth: 1; width: parent.width; file: "GadgetWeather.qml" }
        Row {
          spacing: 12
          visible: y + 158 <= day.deep + 2
          Gadget { turn: 5; nth: 2; width: 158; file: "GadgetHealth.qml" }
          Gadget { turn: 6; nth: 3; width: 158; file: "GadgetMonth.qml" }
        }
        Gadget { turn: 7; nth: 4; width: parent.width; file: "GadgetTodos.qml" }
      }
    }
  }

  // Once more, from the beginning.
  SequentialAnimation {
    id: again
    NumberAnimation { target: body; property: "opacity"; to: 0; duration: Pace.tint }
    ScriptAction { script: { day.present(); mark.draw(); all.forceActiveFocus() } }
    NumberAnimation { target: body; property: "opacity"; to: 1; duration: Pace.fade }
  }

  function send(text) { Services.send(text); dismissed(); Store.panelRequested("assistant", screen ? screen.name : "") }

  // The day in the words of this computer alone, for when nobody wrote a brief.
  readonly property string plain: {
    var at = Qt.formatTime(Store.now, "HH:mm")
    var due = Store.events.filter(function(e) { return e.day === Store.today && (!e.time || e.time >= at) }).sort(function(a, b) { return (a.time || "") < (b.time || "") ? -1 : 1 })
    var tasks = Store.todos.filter(function(o) { return !o.done }).length, timed = due.find(function(e) { return !!e.time })
    var first = !due.length ? t("open") : due.length === 1 ? timed ? t("one").arg(timed.time) : t("one.any") : timed ? t("many").arg(due.length).arg(timed.time) : t("many.any").arg(due.length)
    if (tasks) first = t("and").arg(first).arg(tasks === 1 ? t("task") : t("tasks").arg(tasks))
    var pc = Services.past.found ? Services.past.found.title : Services.past.score >= 80 ? t("well") : ""
    return first + (pc ? ". " + pc : "")
  }
  // What happened, the serious first: what fell, what was put right, who called.
  readonly property var happened: {
    var p = Daily.page, out = []
    p.fell.forEach(function(f) { out.push({ title: Store.t("day.fell").arg(f.title), line: f.open ? Store.t("day.fell.open") : f.times > 1 ? Store.t("day.times").arg(f.times) : Services.when(f.at), entry: null, sign: "󰀦", bad: !f.open }) })
    p.did.forEach(function(d) { out.push({ title: d.title, line: d.body || Services.when(d.at), entry: null, sign: "󰄬", bad: false }) })
    p.callers.forEach(function(c) { out.push({ title: c.name, line: c.n === 1 ? Store.t("day.call") : Store.t("day.calls").arg(c.n), entry: Store.entryFor(c.icon) || Store.entryFor(c.name), sign: "", bad: false }) })
    return out.slice(0, 6)
  }
}
