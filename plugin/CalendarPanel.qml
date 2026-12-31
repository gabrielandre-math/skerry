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
  onOpenChanged: if (open) { day = Store.today; offset = 0 }
  readonly property int weekStart: Store.locale.firstDayOfWeek % 7
  readonly property date first: { var n = Store.now; return new Date(n.getFullYear(), n.getMonth() + offset, 1) }
  readonly property date start: Parse.addDays(first, -((first.getDay() - weekStart + 7) % 7))
  readonly property var marked: Store.eventsOn(day)
  function big(s) { return s.charAt(0).toUpperCase() + s.slice(1) }

  Item { id: keys; focus: true; Keys.onEscapePressed: root.dismissed(); Keys.onLeftPressed: root.offset--; Keys.onRightPressed: root.offset++ }
  // A notch of the wheel is one month; a touchpad gives it in small parts.
  WheelHandler { acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad; property real sum: 0; onWheel: function(e) { if (sum * e.angleDelta.y < 0) sum = 0; sum += e.angleDelta.y; var by = Math.trunc(sum / 100); if (by) { sum -= by * 100; root.offset -= by } } }

  component Arrow: Press { property string glyph: ""; width: 32; height: 32; radius: 11; activeFocusOnTab: false; Glyph { anchors.fill: parent; text: parent.parent.glyph; font.pixelSize: 17; color: Look.dim } }

  Column {
    id: all
    x: 16; y: 16; width: parent.width - 32; spacing: 10

    Item {
      width: parent.width; height: 32
      Label { x: 6; height: parent.height; width: parent.width - 180; text: root.big(Store.locale.toString(root.first, "MMMM yyyy")); font.family: Look.display; font.pixelSize: 19; font.weight: Font.DemiBold }
      Row {
        anchors.right: parent.right; spacing: 2
        Press { visible: root.offset !== 0 || root.day !== Store.today; width: now.implicitWidth + 24; height: 32; radius: 11; base: Look.fill; activeFocusOnTab: false; onClicked: { root.offset = 0; root.day = Store.today } Label { id: now; anchors.centerIn: parent; text: Store.t("cal.today"); font.weight: Font.Medium } }
        Arrow { glyph: "󰅁"; onClicked: root.offset-- }
        Arrow { glyph: "󰅂"; onClicked: root.offset++ }
      }
    }

    Grid {
      width: parent.width; columns: 7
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
            selected: root.day === cell.key && !cell.now; base: cell.now ? Look.accent : "transparent"; hover: cell.now ? Look.accent : Look.fillHover
            onClicked: { root.day = cell.key; if (!cell.here) root.offset += cell.date < root.first ? -1 : 1 }
            Label { anchors.horizontalCenter: parent.horizontalCenter; y: (parent.height - height) / 2 - (cell.n ? 3 : 0); text: cell.date.getDate(); font.pixelSize: 14; font.weight: cell.now ? Font.Bold : Font.Medium; font.features: ({ tnum: 1 }); color: cell.now ? Look.accentText : cell.here ? Look.text : Look.faint }
            Row { anchors.horizontalCenter: parent.horizontalCenter; y: parent.height - 10; spacing: 2; Repeater { model: Math.min(3, cell.n); Rectangle { width: 4; height: 4; radius: 2; color: cell.now ? Look.accentText : Look.accent } } }
          }
        }
      }
    }

    Rectangle { width: parent.width; height: 1; color: Look.line }
    Label { x: 6; height: 20; width: parent.width - 12; text: root.big(Store.locale.toString(new Date(root.day + "T12:00:00"), Store.t("cal.day"))); font.weight: Font.DemiBold }
    Label { visible: !root.marked.length; x: 6; height: 18; width: parent.width - 12; text: Store.t("cal.none"); font.pixelSize: 13; color: Look.dim }
    Repeater {
      model: root.marked.slice(0, 5)
      Press {
        id: one
        required property var modelData
        width: all.width; height: 38; radius: 12; base: Look.fill; cursorShape: Qt.ArrowCursor; activeFocusOnTab: false
        Rectangle { x: 8; anchors.verticalCenter: parent.verticalCenter; width: 3; height: 20; radius: 1.5; color: Look.accent }
        Label { x: 20; height: parent.height; text: one.modelData.time || Store.t("event.allDay"); color: Look.dim; font.weight: Font.DemiBold; font.features: ({ tnum: 1 }) }
        Label { x: 84; width: parent.width - 122; height: parent.height; text: one.modelData.title }
        Arrow { visible: one.hovered || hovered; anchors.right: parent.right; anchors.rightMargin: 3; y: 3; glyph: "󰅖"; onClicked: Store.removeEvent(one.modelData.id) }
      }
    }
    Field {
      width: parent.width; icon: "󰐕"; hint: Store.t("event.add")
      onAccepted: { var e = Store.addEvent(text, root.day); if (e) { root.day = e.day; text = "" } }
      Keys.onEscapePressed: root.dismissed()
    }
  }
}
