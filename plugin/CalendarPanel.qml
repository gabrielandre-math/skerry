import QtQuick
import "."
import "Parse.js" as Parse

// The month, what is marked on the chosen day, and a line to mark something.
Sheet {
  id: root
  panelWidth: 372
  panelHeight: all.height + 34
  focusItem: keys
  property string day: Store.today
  property int offset: 0
  // Said before the days change, so that the chosen one does not fade over the one that took its place.
  property bool paging: false
  function page(to) { paging = true; paged.restart(); offset = to }
  // The arrows walk over the days, and the month follows.
  function walk(by) { day = Parse.dayKey(Parse.addDays(new Date(day + "T12:00:00"), by)); var d = new Date(day + "T12:00:00"), n = Store.now, to = (d.getFullYear() - n.getFullYear()) * 12 + d.getMonth() - n.getMonth(); if (to !== offset) page(to) }
  Timer { id: paged; interval: 30; onTriggered: root.paging = false }
  // Which way the months are going.
  property int way: 1
  property int was: 0
  onOffsetChanged: { way = offset > was ? 1 : -1; was = offset }
  onOpenChanged: if (open) { day = Store.today; offset = 0 }
  readonly property int weekStart: Store.locale.firstDayOfWeek % 7
  readonly property date first: { var n = Store.now; return new Date(n.getFullYear(), n.getMonth() + offset, 1) }
  readonly property date start: Parse.addDays(first, -((first.getDay() - weekStart + 7) % 7))
  readonly property var marked: Store.eventsOn(day)
  function big(s) { return s.charAt(0).toUpperCase() + s.slice(1) }

  Item { id: keys; focus: true; Keys.onEscapePressed: root.dismissed(); Keys.onPressed: function(e) { var by = { [Qt.Key_Left]: -1, [Qt.Key_Right]: 1, [Qt.Key_Up]: -7, [Qt.Key_Down]: 7 }[e.key]; if (by) root.walk(by); else if (e.key === Qt.Key_PageUp) root.page(root.offset - 1); else if (e.key === Qt.Key_PageDown) root.page(root.offset + 1); else if (e.key === Qt.Key_Home) { root.day = Store.today; root.page(0) } else return; e.accepted = true } }
  // A notch of the wheel is one month; a touchpad gives it in small parts.
  WheelHandler { acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad; property real sum: 0; onWheel: function(e) { if (sum * e.angleDelta.y < 0) sum = 0; sum += e.angleDelta.y; var by = Math.trunc(sum / 100); if (by) { sum -= by * 100; root.page(root.offset - by) } } }

  component Arrow: Press { property string glyph: ""; width: 32; height: 32; radius: 11; Glyph { anchors.fill: parent; text: parent.parent.glyph; font.pixelSize: 17; color: Look.dim } }

  Column {
    id: all
    x: 16; y: 16; width: parent.width - 32; spacing: 10

    Item {
      width: parent.width; height: 32
      Shift { x: 6; height: parent.height; width: parent.width - 180; sideways: true; travel: 16; way: root.way; text: root.big(Store.locale.toString(root.first, "MMMM yyyy")); font.family: Look.display; font.pixelSize: 19; font.weight: Font.DemiBold }
      Row {
        anchors.right: parent.right; spacing: 2
        Act { readonly property bool off: root.offset !== 0 || root.day !== Store.today; enabled: off; opacity: off ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Pace.fade } } height: 32; pad: 24; size: 13; radius: 11; base: Look.fill; text: Store.t("cal.today"); onClicked: { root.page(0); root.day = Store.today } }
        Arrow { tip: "month.previous"; glyph: "󰅁"; onClicked: root.page(root.offset - 1) }
        Arrow { tip: "month.next"; glyph: "󰅂"; onClicked: root.page(root.offset + 1) }
      }
    }

    Grid {
      width: parent.width; columns: 7
      Fresh { on: root.offset; way: root.way }
      Repeater {
        model: 7
        Label { required property int index; width: all.width / 7; height: 22; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 11; color: Look.dim; text: Store.locale.dayName((root.weekStart + index) % 7, Locale.ShortFormat).replace(".", "") }
      }
      Repeater {
        model: 42
        Item {
          id: cell
          required property int index
          readonly property date date: Parse.addDays(root.start, index)
          readonly property string key: Parse.dayKey(date)
          readonly property bool here: date.getMonth() === root.first.getMonth()
          readonly property bool now: key === Store.today
          readonly property int n: Store.events.filter(function(e) { return e.day === cell.key }).length
          width: all.width / 7; height: 40
          Press {
            anchors.centerIn: parent; width: 38; height: 38; radius: 19; activeFocusOnTab: false
            selected: root.day === cell.key && !cell.now; still: root.paging
            // Today has its own disc: it does not fade over another day when the month changes.
            Rectangle { visible: cell.now; anchors.fill: parent; radius: 19; color: parent.parent.hovered ? Qt.lighter(Look.accent, 1.08) : Look.accent }
            onClicked: { root.day = cell.key; if (!cell.here) root.page(root.offset + (cell.date < root.first ? -1 : 1)) }
            Label { anchors.horizontalCenter: parent.horizontalCenter; y: (parent.height - height) / 2 - (cell.n ? 3 : 0); text: cell.date.getDate(); font.pixelSize: 14; font.weight: cell.now ? Font.Bold : Font.Medium; font.features: ({ tnum: 1 }); color: cell.now ? Look.accentText : cell.here ? Look.text : Look.faint }
            Row { anchors.horizontalCenter: parent.horizontalCenter; y: parent.height - 10; spacing: 2; Repeater { model: Math.min(3, cell.n); Rectangle { width: 4; height: 4; radius: 2; color: cell.now ? Look.accentText : Look.accent } } }
          }
        }
      }
    }

    Rectangle { width: parent.width; height: 1; color: Look.line }
    Shift { x: 6; height: 20; width: parent.width - 12; font.weight: Font.DemiBold; travel: 6; text: root.big(Store.locale.toString(new Date(root.day + "T12:00:00"), Store.t("cal.day"))) }
    Label { visible: !root.marked.length; x: 6; height: 18; width: parent.width - 12; text: Store.t("cal.none"); font.pixelSize: 13; color: Look.dim }
    Repeater {
      model: root.marked.slice(0, 5)
      Press {
        id: one
        required property var modelData
        width: all.width; height: 38; radius: 12; base: Look.fill; cursorShape: Qt.ArrowCursor
        Rectangle { x: 8; anchors.verticalCenter: parent.verticalCenter; width: 3; height: 20; radius: 1.5; color: Look.accent }
        Label { x: 20; height: parent.height; text: one.modelData.time || Store.t("event.allDay"); color: Look.dim; font.weight: Font.DemiBold; font.features: ({ tnum: 1 }) }
        Label { x: 84; width: parent.width - 122; height: parent.height; text: one.modelData.title }
        Arrow { tip: "remove"; opacity: one.hovered || hovered || one.activeFocus || activeFocus ? 1 : 0; anchors.right: parent.right; anchors.rightMargin: 3; y: 3; glyph: "󰅖"; onClicked: Store.removeEvent(one.modelData.id) }
      }
    }
    Field {
      width: parent.width; icon: "󰐕"; hint: Store.t("event.add")
      onAccepted: { var e = Store.addEvent(text, root.day); if (e) { root.day = e.day; text = "" } }
      Keys.onEscapePressed: root.dismissed()
    }
  }
}
