import QtQuick
import QtQuick.Controls.Basic as C
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import "Kit"

// A look at the chosen file without opening it: space brings it out of its icon, space puts it back.
// Everything slow is read outside of this window (skerry-core preview), and what is shown first is the thumbnail
// that is already there.
Scope {
  id: quick
  required property var app
  // The icon of a file in the window, or null when it is not on screen.
  property var faceOf: function(path) { return null }
  // The keys that are not of the preview go on to the files.
  signal pass(var event)

  property bool open: false
  property var entry: null
  readonly property alias shown: air.visible
  readonly property string temp: Quickshell.env("XDG_RUNTIME_DIR") + "/skerry/preview-" + Quickshell.processId
  readonly property string ext: entry && !entry.dir && entry.name.lastIndexOf(".") > 0 ? entry.name.split(".").pop().toLowerCase() : ""
  readonly property string kind: !entry ? "" : entry.dir ? "folder"
    : /^(png|jpe?g|webp|gif|bmp|svg|avif|ico|tiff?|heic|heif|jxl|psd|xcf|dng|cr2|nef|arw)$/.test(ext) ? "image"
    : /^(mp4|mkv|webm|mov|avi|m4v)$/.test(ext) ? "film"
    : /^(mp3|flac|wav|ogg|opus|m4a|aac)$/.test(ext) ? "song"
    : ext === "pdf" ? "pdf"
    : /^(zip|7z|rar|gz|xz|zst|tar|tgz|bz2|docx?|odt|xlsx?|ods|pptx?|odp|appimage|deb|rpm|exe|msi|apk|iso|img|dmg|ttf|otf|woff2?)$/.test(ext) ? "other" : "text"
  // What there is to show, once it is known that it can be shown.
  property string face: ""

  function toggle(e) { if (open) close(); else if (e) begin(e) }
  function begin(e) {  entry = e; look(); where.running = true }
  function close() { if (!open) return; open = false; where.running = true; aim() }
  function follow(e) { if (!open || !e || (entry && e.path === entry.path)) return; entry = e; look() }
  // The keys of the preview; false for one that is not its own.
  function key(e) {
    if (e.modifiers & (Qt.ControlModifier | Qt.AltModifier)) return false
    if (e.key === Qt.Key_Space || e.key === Qt.Key_Escape) { if (!e.isAutoRepeat) close() }
    else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) enter()
    else if (e.key === Qt.Key_PageDown || e.key === Qt.Key_PageUp) { if (body.item && body.item.turn) body.item.turn(e.key === Qt.Key_PageDown ? 1 : -1) }
    else if (e.key === Qt.Key_F2) { close(); return false }
    else return false
    return true
  }
  function enter() { var i = app.shown.findIndex(function(x) { return quick.entry && x.path === quick.entry.path }); close(); if (i >= 0) app.openAt(i) }

  // ---- where the icon is on the screen
  property var out: null
  property point shift: Qt.point(0, 0)
  property rect origin: Qt.rect(0, 0, 0, 0)
  function aim() {
    var f = entry ? faceOf(entry.path) : null
    if (!f || !out) { origin = Qt.rect(0, 0, 0, 0); return }
    var p = f.mapToItem(null, 0, 0)
    origin = Qt.rect(shift.x + p.x, shift.y + p.y, f.width, f.height)
  }
  Process {
    id: where
    command: ["bash", "-c", "echo \"[$(hyprctl clients -j),$(hyprctl monitors -j)]\""]
    stdout: StdioCollector { onStreamFinished: {
      try {
        var d = JSON.parse(text), w = d[0].filter(function(c) { return c.pid === Quickshell.processId })[0], m = d[1].filter(function(x) { return w ? x.id === w.monitor : x.focused })[0]
        if (quick.entry && !quick.open && !air.visible) quick.out = Quickshell.screens.filter(function(s) { return s.name === m.name })[0] || Quickshell.screens[0]
        if (w) quick.shift = Qt.point(w.at[0] - m.x, w.at[1] - m.y)
      } catch (e) {}
      quick.aim()
      if (quick.starting) { quick.starting = false; hold.restart() }
    } }
  }
  property bool starting: false
  // A moment for the picture to say how large it is, so that the card grows to its own size at once.
  Timer { id: hold; interval: quick.sized ? 1 : 110; onTriggered: { wide.jump(quick.want.width); tall.jump(quick.want.height); quick.open = true } }
  property bool sized: false
  onSizedChanged: if (sized && hold.running) hold.restart()

  // ---- what it is
  property var facts: ({})
  property var lines: []
  property bool more: false
  property bool locked: false
  property string still: ""
  property int page: 1
  property int pages: 0
  property bool slow: false
  property int turnOf: 0
  function look() {
    if (!open) starting = true
    reader.running = false; painter.running = false
    facts = ({}); lines = []; more = false; locked = false; still = ""; page = 1; pages = 0; slow = false; sized = false; turnOf++
    natural = Qt.size(0, 0)
    var f = faceOf(entry.path), a = f && f.shape > 0 ? f.shape : 0
    guess = a
    face = kind === "text" ? "" : kind
    if (kind === "other" || kind === "folder" || kind === "song") sized = true
    soon.interval = open ? 70 : 1
    soon.restart()
  }
  // Passing over many files with the arrows reads only the one where they stop.
  Timer { id: soon; onTriggered: quick.read() }
  Timer { running: quick.open && (reader.running || painter.running) && quick.kind !== "folder"; interval: 260; onTriggered: quick.slow = true }
  readonly property string tool: Qt.resolvedUrl("skerry-core").toString().replace("file://", "")
  readonly property int fine: Math.round(Math.max(room.width, room.height) * air.dots)
  function read() {
    var p = entry.path
    if (kind === "text") reader.ask(["text", p])
    else if (kind === "folder") reader.ask(["folder", p])
    else if (kind === "song" || kind === "image" && ext !== "svg") reader.ask(["media", p])
    else if (kind === "film") { reader.ask(["media", p]); painter.ask(["frame", p, temp + "/" + Qt.md5(p) + ".jpg", String(fine)]) }
    else if (kind === "pdf") painter.ask(["page", p, String(page), pageFile(page), String(fine)])
  }
  function pageFile(n) { return temp + "/" + Qt.md5(entry.path + entry.time) + "-" + n }
  function turn(n) {
    var to = Math.max(1, Math.min(pages, page + n))
    if (kind !== "pdf" || to === page || painter.running && !painter.ahead) return
    page = to; painter.ask(["page", entry.path, String(to), pageFile(to), String(fine)])
  }
  component Reader: Process {
    id: r
    property int of: 0
    property bool ahead: false
    signal told(var d)
    function ask(args) { running = false; of = quick.turnOf; ahead = false; command = [quick.tool, "preview"].concat(args); running = true }
    stdout: SplitParser { onRead: function(l) { if (r.of !== quick.turnOf) return; try { r.told(JSON.parse(l)) } catch (e) {} } }
  }
  Reader {
    id: reader
    onTold: function(d) {
      quick.locked = d.locked === true
      if (quick.kind === "text") { quick.lines = d.lines || []; quick.more = d.more === true; quick.face = d.text ? "text" : "other"; quick.sized = true }
      else { quick.facts = d; if (d.wide && !quick.guess) quick.guess = d.wide / d.high }
    }
  }
  Reader {
    id: painter
    onTold: function(d) {
      if (ahead) return
      if (quick.kind === "pdf") {
        quick.locked = d.locked === true
        if (d.ok) { quick.pages = d.total; quick.still = "file://" + d.file } else { quick.face = "other"; quick.sized = true }
      } else if (d.ok) quick.still = "file://" + d.file
      else if (quick.kind === "image") quick.face = "other"
    }
    // The next page is ready before it is asked for.
    onExited: if (!ahead && quick.open && quick.kind === "pdf" && quick.page < quick.pages) nextPage.restart()
  }
  Timer { id: nextPage; interval: 120; onTriggered: { if (quick.kind !== "pdf" || painter.running || quick.page >= quick.pages) return; painter.ask(["page", quick.entry.path, String(quick.page + 1), quick.pageFile(quick.page + 1), String(quick.fine)]); painter.ahead = true } }

  // ---- how large
  readonly property int head: 46
  readonly property size room: out ? Qt.size(Math.round(out.width * 0.76), Math.round(out.height * 0.86) - head - 8) : Qt.size(900, 600)
  property real guess: 0
  property size natural: Qt.size(0, 0)
  readonly property size want: {
    var w = 540, h = 190
    if (face === "text") { w = Math.min(room.width, lines.length ? 820 : 540); h = Math.min(room.height, Math.max(150, lines.length * 19 + 34 + (more ? 30 : 0))) }
    else if (face === "image" || face === "film" || face === "pdf") {
      var a = natural.width > 0 ? natural.width / natural.height : guess || (face === "pdf" ? 0.7071 : 16 / 9)
      w = natural.width > 0 && face === "image" ? (ext === "svg" ? 640 : Math.min(natural.width, facts.wide || 1e5) / air.dots) : 1e5; h = w / a
      var k = Math.min(1, room.width / w, room.height / h)
      w = Math.max(320, w * k); h = Math.max(200, h * k)
    } else if (face === "folder") h = 176
    else if (face === "song") h = 236
    else if (face === "") { w = 820; h = 420 }
    return Qt.size(Math.round(w) + 16, Math.round(h) + head + 8)
  }

  onOpenChanged: if (open) going.jump(0); else { reader.running = false; painter.running = false }
  Component.onDestruction: Quickshell.execDetached([tool, "preview", "clean", temp])

  PanelWindow {
    id: air
    readonly property real dots: screen ? screen.devicePixelRatio || 1 : 1
    screen: quick.out
    visible: quick.open || way.value > 0.01
    onVisibleChanged: if (!visible) { quick.entry = null; quick.face = ""; quick.lines = []; quick.still = ""; Quickshell.execDetached([quick.tool, "preview", "clean", quick.temp]) }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    WlrLayershell.namespace: "skerry"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: quick.open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    // Only the card takes the pointer: the files behind it can still be chosen.
    mask: Region { x: card.x; y: card.y; width: quick.open ? card.width : 0; height: quick.open ? card.height : 0 }
    HyprlandWindow.visibleMask: Region {
      readonly property real w: card.width * card.scale + 90
      readonly property real h: card.height * card.scale + 90
      x: Math.floor(card.x + card.width / 2 - w / 2); y: Math.floor(card.y + card.height / 2 - h / 2); width: Math.ceil(w); height: Math.ceil(h)
    }

    // The first frame of a new window is slow; the movement waits for it.
    property bool away: false
    FrameAnimation { property int seen: 0; running: quick.open && !air.away; onRunningChanged: seen = 0; onTriggered: if (++seen > 14 || (seen > 1 && air.backingWindowVisible)) air.away = true }
    Connections { target: quick; function onOpenChanged() { if (!quick.open) air.away = false } }
    Spring { id: way; target: quick.open && air.away ? 1 : 0; frequency: quick.open ? 17 : 22; damping: quick.open ? 0.8 : 0.97 }
    Spring { id: going; target: 1; value: 1 }
    Spring { id: wide; target: quick.want.width; frequency: 24; damping: 0.86; rest: 0.1 }
    Spring { id: tall; target: quick.want.height; frequency: 24; damping: 0.86; rest: 0.1 }

    Item {
      id: keys
      anchors.fill: parent; focus: true
      Keys.onPressed: function(e) { e.accepted = true; if (!quick.key(e)) quick.pass(e) }
    }

    Item {
      id: card
      readonly property bool from: quick.origin.width > 0
      readonly property real t: way.value
      width: Math.max(1, Math.round(wide.value)); height: Math.max(1, Math.round(tall.value))
      readonly property real small: from ? Math.min(quick.origin.width / width, quick.origin.height / height) : 0.86
      scale: small + (1 - small) * t
      x: (from ? (quick.origin.x + quick.origin.width / 2) * (1 - t) + air.width / 2 * t : air.width / 2) - width / 2
      y: (from ? (quick.origin.y + quick.origin.height / 2) * (1 - t) + air.height / 2 * t : air.height / 2) - height / 2
      opacity: Math.max(0, Math.min(1, t * (from ? 5 : 1.8)))

      Glass { anchors.fill: parent; radius: 22; tint: Look.panel; deep: true }
      MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: keys.forceActiveFocus() }

      // head
      Press { id: shut; x: 9; y: 8; width: 30; height: 30; radius: 15; activeFocusOnTab: false; base: Look.fill; onClicked: quick.close(); Glyph { anchors.fill: parent; text: "󰅖"; font.pixelSize: 14; color: Look.dim } }
      Label { id: name; x: 50; y: 8; height: 30; width: Math.min(implicitWidth, doors.x - 62 - extra.implicitWidth); text: quick.entry ? quick.entry.name : ""; elide: Text.ElideMiddle; font.weight: Font.DemiBold }
      Label { id: extra; x: name.x + name.width + 10; y: 8; height: 30; color: Look.dim; font.pixelSize: 12; visible: x + width < doors.x
        text: { var f = quick.facts, l = []; if (/^(image|film)$/.test(quick.face) && f.wide) l.push(f.wide + " x " + f.high); if (/^(image|film|pdf|text)$/.test(quick.face) && quick.entry) l.push(quick.app.bytes(quick.entry.size)); return l.join("   ") } }
      Press {
        id: doors
        visible: !quick.app.inTrash
        x: parent.width - width - 9; y: 8; width: opens.implicitWidth + 26; height: 30; radius: 15; activeFocusOnTab: false; base: Look.fill
        onClicked: quick.enter()
        Label { id: opens; anchors.centerIn: parent; text: quick.app.t("open"); font.pixelSize: 12 }
      }

      ClippingRectangle {
        id: frame
        x: 8; y: quick.head; width: parent.width - 16; height: parent.height - y - 8
        radius: 14; color: quick.face === "text" ? Look.solid : quick.face === "film" || quick.face === "pdf" ? Look.fill : "transparent"
        Loader {
          id: body
          anchors.fill: parent
          sourceComponent: ({ image: imageView, film: filmView, song: songView, pdf: pdfView, text: textView, folder: factsView, other: factsView })[quick.face] || null
        }
        Glyph { visible: quick.slow && (reader.running || painter.running && !painter.ahead); anchors.centerIn: parent; width: 40; height: 40; text: "󰝲"; font.pixelSize: 26; color: Look.dim; id: spin; RotationAnimator on rotation { running: spin.visible; from: 0; to: 360; duration: 900; loops: Animation.Infinite } }
      }
    }
  }

  // The thumbnail of the icon, already in memory, stands in until the real picture comes.
  component Stand: Image { fillMode: Image.PreserveAspectFit; asynchronous: true; smooth: true }

  Component {
    id: imageView
    Item {
      id: pic
      readonly property string url: quick.entry ? quick.app.uri(quick.entry.path) : ""
      readonly property bool moves: quick.ext === "gif" && quick.entry && quick.entry.size < 24e6
      property string saved: ""
      Stand { anchors.fill: parent; visible: big.status !== Image.Ready && quick.guess > 0; source: pic.url; sourceSize: Qt.size(154, 154) }
      Image {
        id: big
        // A small picture is shown at its own size, and not blown up.
        readonly property bool small: quick.facts.wide > 0 && quick.ext !== "svg" && quick.facts.wide / air.dots < parent.width && quick.facts.high / air.dots < parent.height
        anchors.centerIn: parent; width: small ? quick.facts.wide / air.dots : parent.width; height: small ? quick.facts.high / air.dots : parent.height; visible: status === Image.Ready && !film.visible
        asynchronous: true; autoTransform: true; fillMode: Image.PreserveAspectFit; smooth: true; mipmap: true; cache: false; retainWhileLoading: true
        source: pic.saved || pic.url
        // Never more dots than the screen has for it, however many the file has.
        sourceSize: Qt.size(quick.room.width * air.dots, quick.room.height * air.dots)
        onStatusChanged: {
          if (status === Image.Ready) { quick.natural = Qt.size(implicitWidth, implicitHeight); quick.sized = true }
          else if (status === Image.Error && !pic.saved && !painter.running) painter.ask(["image", quick.entry.path, quick.temp + "/" + Qt.md5(pic.url) + ".png", String(quick.fine)])
        }
      }
      onUrlChanged: saved = ""
      Connections { target: quick; function onStillChanged() { if (quick.still && quick.kind === "image") pic.saved = quick.still } }
      AnimatedImage { id: film; anchors.fill: big; visible: pic.moves && status === AnimatedImage.Ready; source: pic.moves && big.status === Image.Ready ? pic.url : ""; fillMode: Image.PreserveAspectFit; playing: visible && way.value > 0.9; cache: false }
    }
  }

  Component {
    id: filmView
    Item {
      id: cinema
      property bool playing: false
      readonly property string path: quick.entry ? quick.entry.path : ""
      onPathChanged: playing = false
      Stand { id: shot; anchors.fill: parent; source: quick.still; onStatusChanged: if (status === Image.Ready) { quick.natural = Qt.size(implicitWidth, implicitHeight); quick.sized = true } }
      Stand { anchors.fill: parent; visible: shot.status !== Image.Ready && quick.guess > 0; source: quick.entry ? "file://" + quick.app.home + "/.cache/thumbnails/large/" + Qt.md5(quick.app.uri(cinema.path)) + ".png" : "" }
      // Nothing of the player is loaded until it is asked for.
      Loader { id: film; anchors.fill: parent; active: cinema.playing; source: "Film.qml"; onLoaded: { item.film = true; item.source = quick.app.uri(cinema.path); item.play() } }
      Press {
        visible: !cinema.playing
        anchors.centerIn: parent; width: 68; height: 68; radius: 34; activeFocusOnTab: false; base: Qt.rgba(0, 0, 0, 0.45); hover: Qt.rgba(0, 0, 0, 0.6)
        onClicked: cinema.playing = true
        Glyph { anchors.fill: parent; text: "󰐊"; font.pixelSize: 34; color: "#ffffff" }
      }
    }
  }

  Component {
    id: pdfView
    Item {
      id: paper
      function turn(n) { quick.turn(n) }
      Image {
        id: leaf
        anchors.fill: parent; asynchronous: true; fillMode: Image.PreserveAspectFit; smooth: true; cache: false; retainWhileLoading: true
        source: quick.still
        onStatusChanged: if (status === Image.Ready) { quick.natural = Qt.size(implicitWidth, implicitHeight); quick.sized = true }
      }
      WheelHandler { acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad; property real sum: 0; onWheel: function(w) { sum += w.angleDelta.y; if (Math.abs(sum) >= 120) { quick.turn(sum < 0 ? 1 : -1); sum = 0 } } }
      HoverHandler { id: near }
      Rectangle {
        visible: quick.pages > 1; opacity: near.hovered ? 1 : 0.75
        anchors.horizontalCenter: parent.horizontalCenter; y: parent.height - 46; width: count.implicitWidth + 84; height: 34; radius: 17; color: Qt.rgba(0.08, 0.08, 0.09, 0.78)
        Press { x: 3; y: 3; width: 28; height: 28; radius: 14; activeFocusOnTab: false; enabled: quick.page > 1; opacity: enabled ? 1 : 0.35; hover: Qt.rgba(1, 1, 1, 0.18); onClicked: quick.turn(-1); Glyph { anchors.fill: parent; text: "󰅁"; color: "#ffffff" } }
        Label { id: count; anchors.centerIn: parent; text: quick.app.t("p.page").arg(quick.page).arg(quick.pages); font.pixelSize: 12; color: "#ffffff" }
        Press { x: parent.width - 31; y: 3; width: 28; height: 28; radius: 14; activeFocusOnTab: false; enabled: quick.page < quick.pages; opacity: enabled ? 1 : 0.35; hover: Qt.rgba(1, 1, 1, 0.18); onClicked: quick.turn(1); Glyph { anchors.fill: parent; text: "󰅂"; color: "#ffffff" } }
      }
    }
  }

  Component {
    id: textView
    Item {
      function turn(n) { roll.to(roll.contentY + n * (roll.height - 40)) }
      ListView {
        id: roll
        function to(y) { slide.target = Math.max(0, Math.min(Math.max(0, contentHeight - height), y)) }
        anchors.fill: parent; clip: true; boundsBehavior: Flickable.StopAtBounds; interactive: false; reuseItems: true; cacheBuffer: 300
        model: quick.lines
        onModelChanged: { slide.jump(0); slide.target = 0; contentY = 0 }
        Spring { id: slide; frequency: 30; damping: 0.98; rest: 0.2; onValueChanged: roll.contentY = value }
        header: Item { height: 14; width: 1 }
        footer: Label { leftPadding: 18; height: quick.more ? 44 : 14; color: Look.dim; font.pixelSize: 12; text: quick.more ? quick.app.t("p.cut") : "" }
        delegate: Text {
          required property string modelData
          width: roll.width; leftPadding: 18; rightPadding: 18; text: modelData; textFormat: Text.StyledText; wrapMode: Text.WrapAtWordBoundaryOrAnywhere
          font.family: Look.icons; font.pixelSize: 13; color: Look.text; lineHeight: 1.12
        }
        C.ScrollBar.vertical: C.ScrollBar { policy: C.ScrollBar.AsNeeded; onPositionChanged: if (pressed) { slide.jump(roll.contentY); slide.target = roll.contentY } }
      }
      WheelHandler { acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad; onWheel: function(w) { roll.to(slide.target - w.angleDelta.y) } }
      Label { visible: quick.lines.length === 0; anchors.centerIn: parent; color: Look.dim; text: quick.app.t("p.empty") }
    }
  }

  component Facts: Item {
    Icon { id: big; x: 18; y: 14; width: 136; height: 136; entry: quick.entry || { path: "", name: "", dir: false }; home: quick.app.home; pixels: 256 }
    Column {
      x: 178; width: parent.width - x - 18; anchors.verticalCenter: big.verticalCenter; spacing: 9
      Repeater {
        model: {
          var e = quick.entry, a = quick.app, f = quick.facts, l = []
          if (!e) return l
          l.push([a.t("kind"), a.kindOf(e)])
          if (e.dir) { if (!quick.locked) l.push([a.t("p.contents"), f.items === undefined ? a.t("p.counting") : a.t("p.items").arg(Number(f.items).toLocaleString(Qt.locale("pt_BR"), "f", 0)) + (f.done ? "" : "...")], [a.t("size"), f.items === undefined ? "" : a.bytes(f.size) + (f.done ? "" : "...")]) }
          else l.push([a.t("size"), a.bytes(e.size)])
          if (f.long) l.push([a.t("p.long"), quick.clock(f.long)])
          l.push([a.t("modified"), a.when(e.time)])
          if (quick.locked) l.push(["", a.t("p.locked")])
          return l.filter(function(r) { return r[1] !== "" })
        }
        Item {
          required property var modelData
          width: parent.width; height: 19
          Label { height: parent.height; width: 86; text: modelData[0]; color: Look.dim; font.pixelSize: 12 }
          Label { x: modelData[0] ? 92 : 0; height: parent.height; width: parent.width - x; text: modelData[1]; color: modelData[0] ? Look.text : Look.warn }
        }
      }
    }
  }
  function clock(s) { s = Math.round(s); var h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60, p = function(n) { return (n < 10 ? "0" : "") + n }; return (h ? h + ":" + p(m) : m) + ":" + p(s % 60) }
  Component { id: factsView; Facts {} }
  Component {
    id: songView
    Item {
      Facts { anchors.fill: parent; anchors.bottomMargin: 56 }
      // The player is slow to load: not while the arrows are only passing by.
      Timer { running: true; interval: 280; onTriggered: disc.active = true }
      Loader { id: disc; x: 14; y: parent.height - 48; width: parent.width - 28; height: 40; active: false; source: "Film.qml"; onLoaded: { item.film = false; item.long = Qt.binding(function() { return quick.facts.long || 0 }); item.source = Qt.binding(function() { return quick.entry ? quick.app.uri(quick.entry.path) : "" }) } }
    }
  }
}
