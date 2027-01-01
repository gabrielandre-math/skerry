.pragma library

// The paths of what was dropped. Between two programs Qt may hand over no addresses when there is no portal to ask:
// then the list is read as it was written.
function paths(d) {
  var l = d.urls && d.urls.length ? d.urls.map(String) : []
  if (!l.length && d.formats.indexOf("text/uri-list") >= 0) l = String(d.getDataAsString("text/uri-list") || "").split(/\r?\n/)
  if (!l.length || !l[0]) l = d.formats.indexOf("application/x-skerry-files") >= 0 ? String(d.getDataAsString("text/plain") || "").split(/\r?\n/) : []
  return l.map(function(u) { return u.indexOf("file://") === 0 ? decodeURIComponent(u.slice(7)) : u.charAt(0) === "/" ? u : "" }).filter(Boolean)
}
