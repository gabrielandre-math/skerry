import QtQuick
import "."

// The results of a Finder, with one highlight that glides to the chosen one.
Item {
  id: hits
  required property var finder
  implicitHeight: list.height
  readonly property real mark: { var r = finder.results, y = 0; for (var i = 0; i <= finder.cursor && i < r.length; i++) { if (!i || r[i - 1].group !== r[i].group) y += 24; if (i < finder.cursor) y += 42 } return y }
  Rectangle { visible: hits.finder.results.length > 0; y: glide.value; width: parent.width; height: 40; radius: 12; color: Look.accent }
  Spring { id: glide; target: hits.mark; kind: Pace.quick; rest: 0.05 }
  onVisibleChanged: if (visible) glide.jump(mark)
  // A result that comes up under a pointer at rest is not a choice: the first one stays chosen until the pointer moves.
  HoverHandler {
    id: mouse
    property var rest: null
    property bool stirred: false
    function settle() { rest = null; stirred = false }
    onHoveredChanged: if (!hovered) settle()
    onPointChanged: { var p = point.scenePosition; if (!hovered) return; if (!rest) rest = p; else if (Math.hypot(p.x - rest.x, p.y - rest.y) > 3) stirred = true }
  }
  Connections { target: hits.finder; function onResultsChanged() { mouse.settle() } }
  Column {
    id: list
    width: parent.width
    spacing: 2
    Repeater {
      model: hits.finder.results
      Column {
        id: hit
        required property var modelData
        required property int index
        width: parent.width
        Label {
          visible: hit.index === 0 || hits.finder.results[hit.index - 1].group !== hit.modelData.group
          x: 8; height: 24; text: Store.t("group." + hit.modelData.group); font.pixelSize: 12; font.weight: Font.DemiBold; color: Look.dim
        }
        Press {
          width: parent.width; height: 40; radius: 12
          hover: "transparent"
          activeFocusOnTab: false
          readonly property bool pointed: hovered && mouse.stirred
          onPointedChanged: if (pointed) hits.finder.cursor = hit.index
          onClicked: hits.finder.choose(hit.index)
          Crisp { x: 10; anchors.verticalCenter: parent.verticalCenter; width: 24; height: 24; visible: !!hit.modelData.entry; source: hit.modelData.entry ? Store.iconOf(hit.modelData.entry) : "" }
          Loader { x: 11; anchors.verticalCenter: parent.verticalCenter; active: hit.modelData.sigil === true; sourceComponent: Sigil { size: 22; draws: false; plain: hits.finder.cursor === hit.index ? Look.accentText : "transparent" } }
          Glyph { x: 10; width: 24; height: parent.height; visible: !hit.modelData.entry && !hit.modelData.sigil; text: hit.modelData.glyph || ""; font.pixelSize: 18; color: hits.finder.cursor === hit.index ? Look.accentText : Look.dim }
          Label { id: hitName; x: 46; height: parent.height; width: Math.min(implicitWidth, 300); text: hit.modelData.name; font.weight: Font.Medium; color: hits.finder.cursor === hit.index ? Look.accentText : Look.text }
          Label { x: hitName.x + hitName.width + 12; height: parent.height; width: parent.width - x - 12; elide: Text.ElideMiddle; text: hit.modelData.detail; color: hits.finder.cursor === hit.index ? Look.accentText : Look.faint; opacity: hits.finder.cursor === hit.index ? 0.75 : 1 }
        }
      }
    }
  }
}
