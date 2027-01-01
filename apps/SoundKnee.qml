import QtQuick
import QtQuick.Shapes
import "Kit"

// How loud it comes out for how loud it goes in. The straight line is the sound untouched.
Item {
  id: bend
  property var points: null
  property real from: -24
  property bool lit: true
  function px(db) { return (Math.max(-60, Math.min(0, db)) + 60) / 60 * width }
  function py(db) { return height - px(db) }
  Rectangle { anchors.fill: parent; radius: 10; color: Qt.alpha(Look.text, 0.035); border.width: 1; border.color: Look.line }
  Repeater { model: [-45, -30, -15]; Item { required property real modelData; anchors.fill: parent; Rectangle { x: bend.px(parent.modelData); y: 1; width: 1; height: parent.height - 2; color: Qt.alpha(Look.text, 0.05) } Rectangle { y: bend.py(parent.modelData); x: 1; height: 1; width: parent.width - 2; color: Qt.alpha(Look.text, 0.05) } } }
  Rectangle { visible: bend.lit; x: bend.px(bend.from); y: 1; width: 1; height: parent.height - 2; color: Qt.alpha(Look.accent, 0.5) }
  Shape {
    anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
    ShapePath { strokeWidth: 1; strokeColor: Qt.alpha(Look.text, 0.28); fillColor: "transparent"; strokeStyle: ShapePath.DashLine; dashPattern: [4, 4]; startX: 0; startY: bend.height; PathLine { x: bend.width; y: 0 } }
    ShapePath { strokeWidth: bend.points ? 2 : 0; strokeColor: bend.points ? Look.accent : "transparent"; fillColor: "transparent"; joinStyle: ShapePath.RoundJoin; capStyle: ShapePath.RoundCap; PathPolyline { path: (bend.points || []).map(function(p) { return Qt.point(bend.px(p[0]), bend.py(p[1])) }) } }
  }
}
