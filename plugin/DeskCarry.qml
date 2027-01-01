import QtQuick
import Quickshell
import Quickshell.Wayland
import "."

// A gadget in the hand: its picture under the pointer, over everything, and the groups of the screen with the place it would
// take in each. The pointer goes on belonging to the card, so nothing here answers to it.
Scope {
  id: way
  required property var desk
  readonly property bool out: desk.settling
  Spring { id: come; target: way.out ? 0 : 1; kind: Pace.open; Component.onCompleted: { jump(0); target = Qt.binding(function() { return way.out ? 0 : 1 }); running = true } }

  // ---- the groups: an outline round the cards each one has, and the exact place that waits for this one
  PanelWindow {
    screen: way.desk.screen
    visible: true
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    mask: Region {}
    WlrLayershell.namespace: "skerry-flight"
    WlrLayershell.layer: WlrLayer.Top
    Repeater {
      model: way.desk.groups
      Item {
        id: zone
        required property string modelData
        readonly property var offer: way.desk.offers[modelData] || null
        readonly property bool on: way.desk.aimed === modelData
        // Kept while it goes away, when there is no offer any more.
        property rect set: Qt.rect(0, 0, 0, 0)
        property rect spot: Qt.rect(0, 0, 0, 0)
        property bool kin: false
        onOfferChanged: if (offer && offer.spot) { var first = !spot.width; spot = offer.spot; kin = offer.set !== null; set = offer.set || spot; if (first) [zx, zy, zw, zh, px, py].forEach(function(s) { s.jump(s.target) }) }
        visible: spot.width > 0
        opacity: Math.min(1, come.value * 1.2)
        transform: Scale { origin.x: px.value + way.desk.load.width / 2; origin.y: py.value + way.desk.load.height / 2; xScale: 0.92 + 0.08 * come.value; yScale: 0.92 + 0.08 * come.value }
        Spring { id: zx; target: zone.set.x; kind: Pace.open; rest: 0.2 }
        Spring { id: zy; target: zone.set.y; kind: Pace.open; rest: 0.2 }
        Spring { id: zw; target: zone.set.width; kind: Pace.open; rest: 0.2 }
        Spring { id: zh; target: zone.set.height; kind: Pace.open; rest: 0.2 }
        Spring { id: px; target: zone.spot.x; kind: Pace.open; rest: 0.2 }
        Spring { id: py; target: zone.spot.y; kind: Pace.open; rest: 0.2 }
        Rectangle {
          x: zx.value - 9; y: zy.value - 9; width: zw.value + 18; height: zh.value + 18; radius: 36
          opacity: zone.kin ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Pace.fade } }
          color: zone.on ? Qt.alpha(Look.accent, 0.12) : "transparent"; border.width: 1.5; border.color: zone.on ? Qt.alpha(Look.accent, 0.85) : Qt.rgba(1, 1, 1, 0.3)
          Behavior on color { ColorAnimation { duration: Pace.fade } } Behavior on border.color { ColorAnimation { duration: Pace.fade } }
        }
        Rectangle {
          x: px.value; y: py.value; width: way.desk.load.width; height: way.desk.load.height; radius: 28
          // White over dark, so that it shows on any wallpaper.
          color: zone.on ? Qt.alpha(Look.accent, 0.34) : zone.kin ? "transparent" : Qt.rgba(0, 0, 0, 0.22); border.width: zone.on ? 2 : 1.5; border.color: zone.on ? Look.accent : Qt.rgba(1, 1, 1, zone.kin ? 0 : 0.42)
          Behavior on color { ColorAnimation { duration: Pace.fade } } Behavior on border.color { ColorAnimation { duration: Pace.fade } }
        }
      }
    }
  }

  // ---- the picture itself: it leans to where it goes, and is drawn to its place when it is let go
  PanelWindow {
    id: win
    screen: way.desk.screen
    visible: true
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    mask: Region {}
    // The glass of it goes on being glass.
    WlrLayershell.namespace: "skerry"
    WlrLayershell.layer: WlrLayer.Overlay

    // The card leaves only when its picture is really on the screen.
    FrameAnimation {
      property int seen: 0
      running: !way.desk.flying && !way.out && picture.status === Image.Ready
      onTriggered: if (win.backingWindowVisible && ++seen > 2) way.desk.flying = true
    }
    readonly property var goal: way.desk.settling ? way.desk.refuge || way.desk.plan.spots[way.desk.carried] || null : null
    onGoalChanged: if (goal && way.desk.flying) { if (!landed.running) { hx.jump(way.desk.hand.x); hy.jump(way.desk.hand.y) } hx.target = goal.x; hy.target = goal.y; hx.running = true; hy.running = true; landed.start() }
    Spring { id: hx; kind: Pace.open; rest: 0.3 }
    Spring { id: hy; kind: Pace.open; rest: 0.3 }
    property real last: way.desk.hand.x
    property real lean: 0
    Timer { interval: 32; repeat: true; running: !way.out; onTriggered: { win.lean = Math.max(-4, Math.min(4, (way.desk.hand.x - win.last) * 0.14)); win.last = way.desk.hand.x } }
    Spring { id: tilt; target: way.out ? 0 : win.lean; kind: Pace.arrive; rest: 0.02 }
    Spring { id: up; target: way.out ? 1 : 1.045; kind: Pace.move }
    Image {
      id: picture
      opacity: way.desk.flying ? 1 : 0
      x: win.goal ? hx.value : way.desk.hand.x; y: win.goal ? hy.value : way.desk.hand.y
      width: way.desk.load.width; height: way.desk.load.height; source: way.desk.picture; smooth: true; mipmap: true
      scale: up.value; rotation: tilt.value
    }
    // The card of the new place may still be coming up.
    Timer {
      id: landed
      property int tries: 0
      interval: 60; repeat: true
      onTriggered: {
        var c = way.desk.cards[way.desk.carried], w = c ? c.QsWindow.window : null
        if (++tries < 16 && (hx.running || hy.running || !way.desk.refuge && (!w || !w.backingWindowVisible))) return
        stop(); way.desk.flying = false; gone.start()
      }
    }
    // One frame with both, so that it never blinks.
    Timer { id: gone; interval: 40; onTriggered: way.desk.settle() }
  }
}
