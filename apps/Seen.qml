import QtQuick

// Whether the person can see the window now. A compositor stops asking for pictures of what is minimized, on another
// workspace or behind the lock, so a tiny spot changes once a second and the frames that come back are the answer.
Item {
  id: sight
  property bool on: true
  property real last: Date.now()
  width: 1; height: 1
  Rectangle { id: spot; anchors.fill: parent; color: "transparent"; property bool flip: false; Rectangle { anchors.fill: parent; opacity: 0.01; color: spot.flip ? "#000000" : "#ffffff" } }
  Connections { target: sight.Window.window; function onFrameSwapped() { sight.last = Date.now(); sight.on = true } }
  Timer { interval: 1000; repeat: true; running: true; onTriggered: { if (Date.now() - sight.last > 1700) sight.on = false; spot.flip = !spot.flip } }
}
