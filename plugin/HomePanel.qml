import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import "."
import "Parse.js" as Parse

Sheet {
  id: root
  panelWidth: 440
  panelHeight: Math.min(roomHeight, 820)
  focusItem: keys
  cascades: [upper, lower]

  property int tab: 0
  property int lastTab: 0
  signal tabAboutToChange(int old)
  onTabChanged: { tabAboutToChange(lastTab); lastTab = tab }
  property int minutes: 10
  property string day: Store.today
  property int offset: 0
  // Another page of days. Said before they change, so that the chosen day does not fade over the one that took its place.
  property bool paging: false
  function page(to, whole) { paging = true; paged.restart(); month = whole; offset = to }
  Timer { id: paged; interval: 30; onTriggered: root.paging = false }
  property bool month: false
  readonly property bool short_: roomHeight < 720

  onOpenChanged: {
    Store.readClips(String(root), open)
    if (open) { day = Store.today; offset = 0; Store.seen = Store.notes.length }
  }

  component Section: Rectangle { radius: 16; color: Look.fill; width: parent ? parent.width : 0 }
  component IconButton: Press {
    property string glyph: ""
    property int size: 16
    property color tone: Look.dim
    width: 30; height: 30; radius: 10
    Glyph { anchors.fill: parent; text: parent.parent.glyph; font.pixelSize: parent.parent.size; color: parent.parent.tone }
  }

  Item {
    id: keys
    anchors.fill: parent
    focus: true
    Keys.onEscapePressed: root.dismissed()
    Keys.onPressed: function(e) { if (e.key >= Qt.Key_1 && e.key <= Qt.Key_3) root.tab = e.key - Qt.Key_1 }

    Item {
      id: head
      x: 20; y: 18; width: parent.width - 40; height: 46
      Label {
        text: { var h = Store.now.getHours(); return Store.t(h < 5 ? "greet.night" : h < 12 ? "greet.morning" : h < 18 ? "greet.afternoon" : "greet.evening").arg(owner.first) }
        font.family: Look.display; font.pixelSize: 19; font.weight: Font.DemiBold
      }
      Label { y: 26; text: Store.locale.toString(Store.now, Store.t("cal.day")); color: Look.dim }
      Roll { anchors.right: parent.right; y: -7; text: Store.locale.toString(Store.now, "HH:mm"); family: Look.display; size: 40; weight: Font.Light }
    }

    Column {
      id: upper
      x: 16; y: 76; width: parent.width - 32
      spacing: 10

      Section {
        visible: Store.player !== null
        height: 108
        clip: true
        RoundImage { id: art; melts: true; x: 12; y: 12; width: 84; height: 84; radius: 12; source: Store.player ? Store.player.trackArtUrl || "" : "" }
        Rectangle { x: 12; y: 12; width: 84; height: 84; radius: 12; color: Look.fill; visible: !art.visible; Glyph { anchors.centerIn: parent; text: "󰝚"; font.pixelSize: 30; color: Look.faint } }
        Marquee { x: 110; y: 13; width: parent.width - 122; text: Store.player ? Store.player.trackTitle || "" : ""; size: 14; weight: Font.DemiBold; walking: root.open }
        Shift { x: 110; y: 32; width: parent.width - 122; text: Store.player ? Store.player.trackArtist || Store.player.identity : ""; color: Look.dim }
        Item {
          id: progress
          x: 110; y: 54; width: parent.width - 122; height: 12
          readonly property real length: Store.player && Store.player.lengthSupported ? Store.player.length : 0
          property real at: 0
          // A second of music is less than a pixel: gliding over it would draw the whole panel without rest. Only a leap glides.
          property bool leap: false
          function read() { var to = Store.player && Store.player.positionSupported ? Store.player.position : 0; leap = Math.abs(to - at) > 2; at = to }
          Timer { interval: 500; repeat: true; triggeredOnStart: true; running: root.open && Store.player !== null; onTriggered: progress.read() }
          Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 4; radius: 2; color: Look.line }
          Rectangle { anchors.verticalCenter: parent.verticalCenter; width: progress.length > 0 ? parent.width * Math.min(1, progress.at / progress.length) : 0; height: 4; radius: 2; color: Look.accent; Behavior on width { enabled: progress.leap; NumberAnimation { duration: Pace.slow } } }
          MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: function(m) { if (Store.player && Store.player.canSeek && progress.length > 0) { Store.player.position = progress.length * m.x / width; progress.read() } } }
        }
        Label { x: 110; y: 74; text: Parse.clock(progress.at); font.pixelSize: 12; color: Look.dim; font.features: ({ tnum: 1 }) }
        Label { anchors.right: parent.right; anchors.rightMargin: 12; y: 74; text: progress.length > 0 ? Parse.clock(progress.length) : ""; font.pixelSize: 12; color: Look.dim; font.features: ({ tnum: 1 }) }
        Row {
          y: 68; x: 110 + (parent.width - 122 - width) / 2; spacing: 8
          IconButton { tip: "previous"; glyph: "󰒮"; size: 18; tone: Look.text; onClicked: if (Store.player) Store.player.previous() }
          Press {
            tip: Store.playing ? "pause" : "play"
            width: 30; height: 30; radius: 15; base: Look.text; hover: Look.text
            onClicked: if (Store.player) Store.player.togglePlaying()
            Pop { anchors.fill: parent; text: Store.playing ? "󰏤" : "󰐊"; font.pixelSize: 17; color: Commons.Color.background }
          }
          IconButton { tip: "next"; glyph: "󰒭"; size: 18; tone: Look.text; onClicked: if (Store.player) Store.player.next() }
        }
      }

      Section {
        height: 50
        Row {
          x: 7; y: 7; spacing: 7; visible: Store.timer === null
          Rectangle {
            width: 142; height: 36; radius: 18; color: Look.fill
            IconButton { tip: "less"; x: 3; y: 3; radius: 16; glyph: "󰍴"; repeats: true; enabled: root.minutes > 1; opacity: enabled ? 1 : 0.35; onClicked: function(m) { root.minutes = Math.max(1, root.minutes - (m.modifiers & Qt.ShiftModifier ? 10 : 1) * (root.minutes > 10 ? 5 : 1)) } }
            Roll { anchors.centerIn: parent; text: Store.t("minutes").arg(root.minutes); size: 14 }
            IconButton { tip: "more"; x: parent.width - 33; y: 3; radius: 16; glyph: "󰐕"; repeats: true; enabled: root.minutes < 180; opacity: enabled ? 1 : 0.35; onClicked: function(m) { root.minutes = Math.min(180, root.minutes + (m.modifiers & Qt.ShiftModifier ? 10 : 1) * (root.minutes >= 10 ? 5 : 1)) } }
          }
          Press { width: 110; height: 36; radius: 18; base: Look.fill; onClicked: Store.startTimer(root.minutes, false)
            Row { anchors.centerIn: parent; spacing: 7; Glyph { height: 18; text: "󰐊"; font.pixelSize: 15 } Label { height: 18; text: Store.t("timer.start"); font.weight: Font.Medium } } }
          Press { width: upper.width - 142 - 110 - 28; height: 36; radius: 18; base: Look.accent; hover: Look.accent; onClicked: Store.startTimer(25, true)
            Row { anchors.centerIn: parent; spacing: 7; Glyph { height: 18; text: "󰓾"; font.pixelSize: 15; color: Look.accentText } Label { height: 18; text: Store.t("focus") + " 25"; font.weight: Font.DemiBold; color: Look.accentText } } }
        }
        Item {
          anchors.fill: parent; visible: Store.timer !== null
          Ring { x: 14; anchors.verticalCenter: parent.verticalCenter; value: Store.timer ? Store.left / Store.timer.total : 0 }
          Roll { x: 48; anchors.verticalCenter: parent.verticalCenter; text: Parse.clock(Math.ceil(Store.left)); size: 18 }
          Label { x: 118; height: parent.height; text: Store.timer && Store.timer.focus ? Store.t("focus.on") : ""; color: Look.dim }
          Act { anchors.right: parent.right; anchors.rightMargin: 7; y: 7; width: 92; height: 36; radius: 18; base: Look.fill; size: 13; weight: Font.Medium; text: Store.t("timer.stop"); onClicked: Store.stopTimer() }
        }
      }

      Rectangle {
        id: tabs
        width: parent.width; height: 38; radius: 16; color: Look.fill
        readonly property real cell: (width - 6) / 3
        activeFocusOnTab: true
        Keys.onLeftPressed: root.tab = Math.max(0, root.tab - 1)
        Keys.onRightPressed: root.tab = Math.min(2, root.tab + 1)
        Halo { on: tabs.activeFocus; radius: 16 }
        Rectangle { x: 3 + slide.value; y: 3; width: parent.cell; height: 32; radius: 10; color: Look.fillHover }
        Spring { id: slide; target: root.tab * tabs.cell; kind: Pace.move; rest: 0.1 }
        Repeater {
          model: [Store.t("tab.clips"), Store.t("tab.todos"), Store.t("tab.notes")]
          Item {
            id: tabItem
            required property int index
            required property string modelData
            readonly property int n: index === 1 ? Store.todos.filter(function(t) { return !t.done }).length : index === 2 ? Store.notes.length : 0
            x: 3 + index * parent.cell; width: parent.cell; height: 38
            Row {
              anchors.centerIn: parent; spacing: 6
              scale: give.value; Spring { id: give; target: touch.containsPress ? 0.94 : 1; kind: Pace.press }
              Label { text: tabItem.modelData; font.weight: Font.Medium; color: root.tab === tabItem.index || touch.containsMouse ? Look.text : Look.dim; Behavior on color { ColorAnimation { duration: Pace.tint } } }
              Roll { visible: tabItem.n > 0; text: tabItem.n; weight: Font.Normal; color: Look.faint }
            }
            MouseArea { id: touch; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onPressed: if (root.tab !== tabItem.index) root.tab = tabItem.index }
          }
        }
      }
    }

    Item {
      id: middle
      x: 16; width: parent.width - 32
      y: upper.y + upper.height + 8
      height: lower.y - y - 8
      clip: true

      Field {
        id: todoField
        visible: root.tab === 1
        width: parent.width; hint: Store.t("todo.add"); icon: "󰐕"
        onAccepted: { if (Keep.addTodo(text)) text = "" }
        Keys.onEscapePressed: root.dismissed()
      }
      ListView {
        id: list
        property int was: 0
        width: parent.width; y: root.tab === 1 ? 44 : 0; height: parent.height - y
        x: (1 - side.value) * 60 * (root.tab >= was ? 1 : -1); opacity: Math.min(1, side.value * 1.4)
        Spring { id: side; target: 1; kind: Pace.open }
        Connections { target: root; function onTabAboutToChange(old) { list.was = old; side.jump(0); side.running = true } }
        spacing: 2
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.tab === 1 ? tasks : root.tab === 0 ? Store.clips.slice(0, 30) : Store.notes
        // By its number, so that a tick changes the line and not the list.
        Steady { id: tasks; objectProp: "id"; list: Store.todos }
        add: Arrive {}
        remove: Leave {}
        displaced: Room {}
        Reel { flick: list }
        delegate: Press {
          id: rowItem
          required property var modelData
          required property int index
          readonly property int kind: root.tab
          readonly property bool image: kind === 0 && modelData.type === "image"
          width: list.width; height: kind === 2 && !!modelData.body ? 52 : 44
          onClicked: {
            if (kind === 0) {
              if (image) Quickshell.execDetached(["bash", "-c", "wl-copy --type image/png < \"$1\"", "bash", modelData.path || ""])
              else Quickshell.clipboardText = modelData.text || ""
              root.dismissed()
            } else if (kind === 1) {
              Keep.turnTodo(rowItem.modelData.id)
            }
          }
          Rectangle {
            x: 6; anchors.verticalCenter: parent.verticalCenter; width: 32; height: 32; radius: 10; color: Look.fill
            Pop {
              anchors.fill: parent; font.pixelSize: 15; color: rowItem.kind === 1 && rowItem.modelData.done ? Look.accent : Look.dim
              text: rowItem.kind === 0 ? (rowItem.image ? "󰋩" : /^https?:\/\//.test(rowItem.modelData.text || "") ? "󰌹" : "󰊄") : rowItem.kind === 1 ? (rowItem.modelData.done ? "󰄲" : "󰄱") : (rowItem.modelData.glyph || "󰂚")
            }
            RoundImage { anchors.fill: parent; radius: 10; pixels: 64; source: rowItem.image && rowItem.modelData.path ? Util.fileUrl(rowItem.modelData.path) : rowItem.kind === 2 ? Store.icon(rowItem.modelData.appIcon) : "" }
          }
          Label {
            x: 48; width: parent.width - 48 - 70; y: rowItem.kind === 2 && !!rowItem.modelData.body ? 8 : (parent.height - height) / 2
            text: rowItem.kind === 0 ? (rowItem.image ? Store.t("clip.image") : String(rowItem.modelData.text || "").replace(/\s+/g, " ").slice(0, 160)) : rowItem.kind === 1 ? rowItem.modelData.text : (rowItem.modelData.summary || rowItem.modelData.app)
            font.weight: rowItem.kind === 2 ? Font.DemiBold : Font.Normal
            font.strikeout: rowItem.kind === 1 && rowItem.modelData.done
            color: rowItem.kind === 1 && rowItem.modelData.done ? Look.faint : Look.text
          }
          Label { visible: rowItem.kind === 2; x: 48; y: 27; width: parent.width - 48 - 16; text: String(rowItem.modelData.body || "").replace(/\s+/g, " ").slice(0, 200); font.pixelSize: 12; color: Look.dim }
          Label { visible: rowItem.kind === 2; anchors.right: parent.right; anchors.rightMargin: 12; y: rowItem.modelData.body ? 8 : (parent.height - height) / 2; text: root.ago(rowItem.modelData.ts); font.pixelSize: 12; color: Look.faint }
          IconButton { tip: "remove"; visible: rowItem.kind === 1; opacity: rowItem.hovered || hovered || rowItem.activeFocus || activeFocus ? 1 : 0; anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter; glyph: "󰅖"; size: 14; onClicked: { Store.todos = Store.todos.filter(function(t) { return t.id !== rowItem.modelData.id }); Store.save() } }
        }
      }
      Label {
        anchors.centerIn: parent; anchors.verticalCenterOffset: root.tab === 1 ? 22 : 0
        visible: list.count === 0; color: Look.faint
        text: Store.t(root.tab === 0 ? "empty.clips" : root.tab === 1 ? "empty.todos" : "empty.notes")
      }
    }

    Column {
      id: lower
      x: 16; width: parent.width - 32
      y: parent.height - height - 16
      spacing: 8

      Item {
        width: parent.width; height: 28
        Press {
          x: -4; height: 28; width: monthName.implicitWidth + 40; radius: 10
          onClicked: root.page(0, !root.month)
          Shift { id: monthName; x: 8; height: parent.height; sideways: true; way: calendar.way; text: { var s = Store.locale.toString(calendar.first, "MMMM yyyy"); return s.charAt(0).toUpperCase() + s.slice(1) } font.pixelSize: 14; font.weight: Font.DemiBold }
          Glyph { anchors.right: parent.right; anchors.rightMargin: 7; width: 16; height: parent.height; text: "󰅀"; font.pixelSize: 15; color: Look.dim; rotation: flip.value; Spring { id: flip; target: root.month ? 180 : 0; kind: Pace.move; rest: 0.1 } }
        }
        Row { anchors.right: parent.right; IconButton { tip: "month.previous"; height: 28; glyph: "󰅁"; onClicked: root.page(root.offset - 1, root.month) } IconButton { tip: "month.next"; height: 28; glyph: "󰅂"; onClicked: root.page(root.offset + 1, root.month) } }
      }

      Grid {
        id: calendar
        property int way: 1
        property int was: 0
        Connections { target: root; function onOffsetChanged() { calendar.way = root.offset > calendar.was ? 1 : -1; calendar.was = root.offset } }
        Fresh { on: Parse.dayKey(calendar.start) + root.month; way: calendar.way }
        readonly property int weekStart: Store.locale.firstDayOfWeek % 7
        readonly property date base: { var n = Store.now; return root.month ? new Date(n.getFullYear(), n.getMonth() + root.offset, 1) : Parse.addDays(n, root.offset * 7) }
        readonly property date start: Parse.addDays(base, -((base.getDay() - weekStart + 7) % 7))
        readonly property date first: root.month ? base : Parse.addDays(start, 3)
        readonly property int weeks: root.month ? Math.ceil(((base.getDay() - weekStart + 7) % 7 + new Date(base.getFullYear(), base.getMonth() + 1, 0).getDate()) / 7) : 1
        width: parent.width; columns: 7
        Repeater {
          model: 7
          Label { required property int index; width: calendar.width / 7; height: 20; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 11; color: Look.faint; text: Store.locale.dayName((calendar.weekStart + index) % 7, Locale.ShortFormat) }
        }
        Repeater {
          model: calendar.weeks * 7
          Item {
            id: cell
            required property int index
            readonly property date date: Parse.addDays(calendar.start, index)
            readonly property string key: Parse.dayKey(date)
            readonly property int n: Store.events.filter(function(e) { return e.day === cell.key }).length
            readonly property bool now: key === Store.today
            width: calendar.width / 7; height: root.month ? 34 : 40
            Press {
              anchors.centerIn: parent; width: 36; height: root.month ? 32 : 38; radius: 10
              selected: root.day === cell.key; still: root.paging
              onClicked: root.day = cell.key
              Label { anchors.horizontalCenter: parent.horizontalCenter; y: (parent.height - height) / 2 - (cell.n ? 3 : 0); text: cell.date.getDate(); font.weight: Font.DemiBold; color: root.day === cell.key ? Look.accentText : cell.now ? Look.accent : root.month && cell.date.getMonth() !== calendar.base.getMonth() ? Look.faint : Look.text }
              Row { anchors.horizontalCenter: parent.horizontalCenter; y: parent.height - 9; spacing: 2; Repeater { model: Math.min(3, cell.n); Rectangle { width: 4; height: 4; radius: 2; color: root.day === cell.key ? Look.accentText : Look.accent } } }
            }
          }
        }
      }

      Repeater {
        model: Store.eventsOn(root.day).slice(0, root.short_ || root.month ? 2 : 3)
        Press {
          id: ev
          required property var modelData
          width: lower.width; height: 36; radius: 10; base: Look.fill
          cursorShape: Qt.ArrowCursor
          Rectangle { x: 0; anchors.verticalCenter: parent.verticalCenter; width: 3; height: 20; radius: 1.5; color: Look.accent }
          Label { x: 14; height: parent.height; text: ev.modelData.time || Store.t("event.allDay"); color: Look.dim; font.weight: Font.DemiBold; font.features: ({ tnum: 1 }) }
          Label { x: 78; width: parent.width - 116; height: parent.height; text: ev.modelData.title }
          IconButton { tip: "remove"; visible: ev.hovered; anchors.right: parent.right; anchors.rightMargin: 4; anchors.verticalCenter: parent.verticalCenter; glyph: "󰅖"; size: 14; onClicked: Store.removeEvent(ev.modelData.id) }
        }
      }

      Field {
        width: parent.width
        icon: "󰐕"; hint: Store.t("event.add")
        onAccepted: { var e = Store.addEvent(text, root.day); if (e) { root.day = e.day; text = "" } }
        Keys.onEscapePressed: root.dismissed()
      }
    }
  }

  QtObject { id: owner; readonly property string first: Store.firstName }

  function ago(ts) {
    var s = Store.now.getTime() / 1000 - Number(ts || 0)
    if (s < 60) return Store.t("ago.now")
    if (s < 3600) return Store.t("ago.min").arg(Math.floor(s / 60))
    if (s < 86400) return Store.t("ago.hour").arg(Math.floor(s / 3600))
    return Store.t("ago.day").arg(Math.floor(s / 86400))
  }
}
