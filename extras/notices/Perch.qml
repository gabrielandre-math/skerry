import QtQuick
import qs.Commons
import "../io.github.gabrielandre-math.skerry/plugin"

// One monitor's cards. With the information group at the top they hang from
// its middle and unfold out of it.
Item {
  id: perch
  required property var modelData
  property var service
  readonly property var clipper: { var c = modelData ? modelData.contentItem.children : []; for (var i = 0; i < c.length; i++) if ("motionInset" in c[i]) return c[i]; return null }
  readonly property Item deck: clipper && clipper.children.length ? clipper.children[0] : null
  readonly property bool under: Store.edge === "top" && deck !== null
  readonly property bool showing: !!modelData && modelData.hasSomethingToShow === true && service.awaited === ""

  Binding { target: perch.modelData; property: "anchors.right"; value: false; when: perch.under }
  Binding { target: perch.clipper; property: "anchors.topMargin"; value: Look.sideMargin + Look.islandHeight + 8; when: perch.under }
  Binding { target: perch.deck; property: "anchors.rightMargin"; value: perch.clipper ? (perch.clipper.width - perch.deck.width) / 2 : 0; when: perch.under }
  Binding { target: perch.deck; property: "opacity"; value: Math.min(1, out.value * 1.6); when: perch.deck !== null && (out.value < 1 || !perch.showing) && !Style.reduceMotion }

  Spring { id: out; target: perch.showing ? 1 : 0; kind: Pace.open; onTargetChanged: if (target === 0) jump(0) }
  Scale {
    id: grow
    origin.x: perch.deck ? perch.under ? perch.deck.width / 2 : perch.deck.width : 0
    xScale: Style.reduceMotion ? 1 : 0.5 + 0.5 * out.value; yScale: Style.reduceMotion ? 1 : 0.35 + 0.65 * out.value
  }
  onDeckChanged: if (deck) { deck.transform = [grow]; dress() }
  // The shadow of the glass falls outside the cards.
  Binding { target: perch.clipper; property: "clip"; value: false; when: perch.faced }
  property bool faced: false

  // Every card gets our face. One that is laid out in another way than expected keeps its own, with one width
  // for all, so a short one does not hang from a side, and one typeface.
  Connections { target: perch.deck; function onChildrenChanged() { perch.dress() } }
  function dress() {
    for (var i = 0; i < deck.children.length; i++) {
      var card = deck.children[i]
      if (!("baseWidth" in card) || !("minWidth" in card) || dressed.indexOf(card) >= 0) continue
      dressed = dressed.filter(function(c) { return !!c }).concat([card])
      if (mask(card)) continue
      card.minWidth = Qt.binding(function() { return this.baseWidth })
      type(card)
    }
  }
  property var dressed: []
  Component { id: made; Face {} }
  function find(item, name) {
    for (var i = 0; i < item.children.length; i++) {
      var one = item.children[i], deeper = name in one ? one : find(one, name)
      if (deeper) return deeper
    }
    return null
  }
  function mask(card) {
    var plate = find(card, "borderSpec"), thumb = find(card, "sourcesKey"), bar = find(card, "segmentHeight")
    if (!plate || !thumb || !bar || !("allDeeds" in card) || !("contentOpacity" in card)) return false
    type(card)
    ;[plate, thumb.parent, bar].forEach(function(part) { part.opacity = 0; part.enabled = false })
    var tint = card.children[1]
    if (tint && tint !== thumb.parent.parent) tint.opacity = 0
    var face = made.createObject(card, { card: card, thumb: thumb, service: perch.service, joins: out.value > 0.9 })
    if (!face) return false
    face.counts = Qt.binding(function() { return !!perch.modelData && perch.modelData.showingNotifications === true })
    faced = true
    perch.service.faces = perch.service.faces.filter(function(f) { return !!f && !!f.card }).concat([face])
    return true
  }
  function type(item) {
    if (item.font && item.font.family === "Liberation Sans") item.font.family = Look.font
    // The thumbnail reloads when the scale of the screen changes. Dropping its layer in that moment
    // crashes the shell, so the layer no longer depends on the picture being ready.
    if ("rounded" in item && "sourceSize" in item) item.layer.enabled = Qt.binding(function() { return item.rounded || item.opacity < 1 })
    for (var i = 0; i < item.children.length; i++) type(item.children[i])
  }
}
