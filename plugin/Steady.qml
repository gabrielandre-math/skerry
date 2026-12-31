import Quickshell

// A list for views whose rows change places. Qt crashes when this model moves a row, so a row
// that changes place leaves and comes back; every other row keeps its item.
ScriptModel {
  id: model
  property var list: []
  function id(v) { return objectProp ? v[objectProp] : v }
  onListChanged: settle()
  function settle() {
    var now = list || [], was = new Map(), seq = [], i
    for (i = 0; i < values.length; i++) was.set(id(values[i]), i)
    for (i = 0; i < now.length; i++) { var w = was.get(id(now[i])); if (w !== undefined) seq.push([w, i]) }
    // The longest run already in order stays.
    var tails = [], back = []
    for (i = 0; i < seq.length; i++) {
      var lo = 0, hi = tails.length
      while (lo < hi) { var mid = (lo + hi) >> 1; if (seq[tails[mid]][0] < seq[i][0]) lo = mid + 1; else hi = mid }
      back[i] = lo ? tails[lo - 1] : -1
      tails[lo] = i
    }
    if (tails.length < seq.length) {
      var stay = new Set()
      for (i = tails[tails.length - 1]; i >= 0; i = back[i]) stay.add(seq[i][1])
      values = now.filter(function(v, at) { return stay.has(at) })
    }
    values = now
  }
}
