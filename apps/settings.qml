//@ pragma AppId skerry-settings
//@ pragma UseQApplication
import QtQuick
import QtQuick.Controls.Basic as C
import Quickshell
import Quickshell.Io
import qs.Commons as Commons
import "Kit"

ShellRoot {
  id: app
  Words { id: strings; directory: Qt.resolvedUrl("i18n") }
  function t(k) { return strings.t("s." + k) }
  Renew { keep: ({ page: app.page }); busy: doing.running || dressing.running; onRestored: function(k) { app.page = k.page } }
  IpcHandler { target: "settings"; function go(to: string): void { app.page = to } }
  readonly property string home: Quickshell.env("HOME")
  property string page: Quickshell.env("SKERRY_PAGE") || "look"

  // ---- what lives outside the settings file
  property string edge: ""
  property string dock: ""
  function settle(to) { edge = to; run(["omarchy-shell", "skerry", "edge", to]); if (to === dock && (to === "left" || to === "right")) { dock = "bottom"; run(["omarchy", "bar", "position", "bottom"]) } }
  FileView { path: app.home + "/.config/omarchy/shell.json"; watchChanges: true; printErrors: false; onFileChanged: reload(); onLoaded: { try { var all = JSON.parse(text()); app.dock = all.bar.position || "top"; app.lockOn = (all.plugins || []).some(function(p) { return p.id === "io.github.gabrielandre-math.skerry-lock" }) } catch (e) {} } }
  property bool lockOn: false
  property bool lockHere: false
  FileView { path: app.home + "/.config/omarchy/plugins/io.github.gabrielandre-math.skerry-lock/manifest.json"; printErrors: false; onLoaded: app.lockHere = true }
  property string icons: ""
  // That set only comes with its own package.
  property bool packed: false
  FileView { path: app.home + "/.local/share/skerry/icon-pack/index.json"; printErrors: false; blockLoading: true; onLoaded: app.packed = true }
  property string explorer: ""
  property string wall: ""
  property var waiting: []
  function run(words) { if (doing.running) { waiting = waiting.concat([words]); return } doing.command = words; doing.running = true }
  Process { id: doing; onExited: { if (app.waiting.length) { var next = app.waiting[0]; app.waiting = app.waiting.slice(1); Qt.callLater(app.run, next) } else reading.running = true } }
  Process {
    id: reading
    running: true
    // An answer that does not come still takes its line, or the next ones would be read as another thing.
    command: ["bash", "-c", "one() { echo \"$(\"$@\" 2>/dev/null | head -1)\"; }; one jq -r '.edge // \"top\"' ~/.local/state/omarchy/skerry.json; one omarchy icons current; one xdg-mime query default inode/directory; b=$(readlink -f ~/.local/state/omarchy/current/background); s=${b/\\/loops\\//\\/}; s=${s%.*}.jpg; case $b in *.mp4|*.webm|*.mkv|*.mov) [[ -f $s ]] && b=$s || b=;; esac; echo \"$b\"; timeout 1 omarchy-shell skerry apps 2>/dev/null"]
    stdout: StdioCollector { onStreamFinished: { var l = text.split("\n"); app.edge = l[0]; app.icons = l[1]; app.explorer = l[2] === "skerry-files.desktop" ? "skerry" : "folio"; app.wall = l[3]; app.docked = Number(l[4]) || 0 } }
  }
  // ---- themes: this family, and the one in use when it is another
  property int docked: 0
  // ---- what this computer has, and what would help it
  property var machine: null
  readonly property var advice: machine && machine.advice ? machine.advice : []
  Process { id: looking; running: app.page === "look"; command: [app.home + "/.local/share/skerry/skerry-core", "machine"]; stdout: StdioCollector { onStreamFinished: { try { app.machine = JSON.parse(text) } catch (e) {} } } }
  Connections { target: Look; function onLevelChanged() { looking.running = true } function onPrefsChanged() { if (app.page === "look") looking.running = true } }
  // Something may be being installed in the terminal that a button here opened.
  Timer { interval: 5000; repeat: true; running: app.page === "look" && app.advice.length > 0; onTriggered: looking.running = true }
  // The bar keeps the room of the dock, whose size lives in the same file as every other choice.
  function stretch() { stretching.restart() }
  Timer { id: stretching; interval: 120; onTriggered: Quickshell.execDetached([app.home + "/.local/bin/skerry", "height"]) }
  property var themes: []
  property string theme: ""
  property string asked: ""
  function dress(slug) { if (slug === theme || asked) return; asked = slug; dressing.command = ["omarchy", "theme", "set", slug]; dressing.running = true }
  Process { id: dressing; onExited: { app.asked = ""; listing.running = true } }
  Process {
    id: listing
    running: true
    // The user's folder may only add photographs to a theme that came with the system.
    command: ["bash", "-c", `
      mine=~/.config/omarchy/themes; theirs=/usr/share/omarchy/themes
      cat ~/.local/state/omarchy/current/theme.name; echo
      for s in $(ls $mine $theirs | grep -v ':$' | sort -u); do
        d=$mine/$s; [ -f $d/colors.toml ] || d=$theirs/$s; [ -f $d/colors.toml ] || continue
        b=$(ls $mine/$s/backgrounds/* $theirs/$s/backgrounds/* 2>/dev/null | grep -iE -m1 '(jpe?g|png|webp)$')
        awk -F'"' -v s=$s -v b="$b" '{ split($1, k, " "); if (!(k[1] in v)) v[k[1]] = $2 } END { print s "|" v["mode"] "|" v["background"] "|" v["foreground"] "|" v["accent"] "|" v["magenta"] "|" b }' $d/colors.toml
      done`]
    stdout: StdioCollector { onStreamFinished: {
      var l = text.trim().split("\n").filter(Boolean)
      app.theme = l[0].trim()
      app.themes = l.slice(1).map(function(x) { var p = x.split("|"); return { id: p[0], name: p[0].replace(/-/g, " ").replace(/(^| )([a-z])/g, function(m, a, b) { return a + b.toUpperCase() }), dark: p[1] !== "light", back: p[2], text: p[3], accent: p[4], other: p[5], wall: p[6] } })
    } }
  }
  Follow { onChanged: listing.running = true }
  Timer { interval: 2500; running: true; repeat: true; onTriggered: if (!doing.running) reading.running = true }

  FloatingWindow {
    id: win
    title: app.t("title")
    implicitWidth: 980; implicitHeight: 660
    minimumSize: Qt.size(700, 420)
    color: Look.body
    onClosed: Qt.quit()

    component Head: Label { height: 34; leftPadding: 4; font.pixelSize: 12; color: Look.dim; verticalAlignment: Text.AlignBottom; bottomPadding: 6 }
    component Card: Rectangle {
      id: card
      property string title: ""
      property string note: ""
      default property alias control: slot.data
      width: parent ? parent.width : 0; height: note ? 60 : 50; radius: 12; color: Look.fill
      Label { x: 16; y: card.note ? 11 : 0; height: card.note ? implicitHeight : parent.height; width: parent.width - slot.width - 44; text: card.title }
      Shift { moves: false; visible: card.note !== ""; x: 16; y: 32; width: parent.width - slot.width - 44; text: card.note; font.pixelSize: 11; color: Look.dim }
      Item { id: slot; anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; width: childrenRect.width; height: childrenRect.height }
    }
    component Choice: Segments {}
    // A slide with its number and a tick at the size or the tint it came with.
    component Dial: Row {
      id: dial
      property alias value: track.value
      property real usual: 0
      property var say: function(v) { return Math.round(v * 100) + "%" }
      signal moved(real to)
      spacing: 12
      Slide { id: track; width: 230; height: 34; live: false; mark: dial.usual; markName: app.t("usual"); onMoved: function(to) { dial.moved(to) } }
      Item { width: 40; height: 24; Roll { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; weight: Font.Normal; text: dial.say(track.held) } }
    }
    // The optional pack is a layer of its own over whichever set the system uses.
    component Suits: Segments {
      options: (app.packed ? [["pack", "MacTahoe"]] : []).concat([["Skerry", "Skerry"], ["Papercraft", "Papercraft"], ["Original", app.t("original")]])
      value: app.packed && Look.prefs.suit !== false ? "pack" : app.icons
      onChosen: function(to) { if (app.packed) Look.choose("suit", to === "pack"); if (to === "pack") return; app.icons = to; app.run(["omarchy", "icons", "set", to]) }
    }
    component Toggle: Flip {}

    Item {
      id: root
      Tips {}
      anchors.fill: parent
      focus: true
      Keys.onEscapePressed: Qt.quit()
      Keys.onPressed: function(e) { if (e.key === Qt.Key_B && e.modifiers === Qt.ControlModifier) { root.turn(); e.accepted = true } else reel.key(e) }
      // The sidebar folds into a rail of icons. Everything follows one spring: 0 is open, 1 is folded.
      readonly property bool folded: Look.prefs.rail === true
      readonly property real split: 230 - 154 * fold.value
      readonly property real tile: 206 - 162 * fold.value
      readonly property real words: Math.max(0, 1 - fold.value * 2.2)
      function turn() { Look.choose("rail", !folded) }
      Spring { id: fold; target: root.folded ? 1 : 0; kind: Pace.unfold; rest: 0.0008 }

      TopBar { window: win; middle: 22 }
      Mark { x: 22 + 4 * fold.value; y: 50; width: 24 }
      Label { x: 58; y: 46; height: 32; opacity: root.words; visible: opacity > 0; text: app.t("title"); font.pixelSize: 16; font.weight: Font.DemiBold }
      Rectangle { x: 12 + 4 * fold.value; y: 98 + mark.value; width: root.tile; height: 40; radius: 12; color: Look.fillHover; Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 3; height: 18; radius: 1.5; color: Look.accent } }
      Spring { id: mark; kind: Pace.move; rest: 0.05 }
      Column {
        x: 12 + 4 * fold.value; y: 98; width: root.tile; spacing: 2
        Repeater {
          id: tabs
          model: [["look", "󰸌"], ["themes", "󰸉"], ["bar", "󰘮"], ["desktop", "󰍹"], ["sound", "󰕾"], ["lights", "󰌌"], ["files", "󰉖"], ["agents", "󰚩"], ["keys", "󰘳"], ["about", "󰋽"]]
          Press {
            id: tab
            required property var modelData
            required property int index
            readonly property bool here: app.page === modelData[0]
            onHereChanged: if (here) mark.target = index * 42
            Component.onCompleted: if (here) mark.jump(mark.target = index * 42)
            width: root.tile; height: 40; radius: 12
            onClicked: app.page = modelData[0]
            function walk(by) { var t = tabs.itemAt(index + by); if (!t) return; app.page = t.modelData[0]; t.forceActiveFocus() }
            Keys.onDownPressed: walk(1)
            Keys.onUpPressed: walk(-1)
            Glyph { x: 12; width: 20; height: parent.height; text: tab.modelData[1]; font.pixelSize: 17; color: app.page === tab.modelData[0] ? Look.accent : Look.dim; Behavior on color { ColorAnimation { duration: Pace.fade } } }
            Label { x: 44; height: parent.height; opacity: root.words; visible: opacity > 0; text: app.t(tab.modelData[0]) }
            Tip { visible: tab.hovered && root.folded; x: tab.width + 8; y: (tab.height - height) / 2; text: app.t(tab.modelData[0]) }
          }
        }
      }
      Rectangle { x: root.split; width: 1; height: parent.height; color: Look.line }
      // Open, the button stands on the line of the window's own buttons; folded, beside the name of the page.
      Press {
        id: folder
        x: root.split - 42 + 54 * fold.value; y: 6 + 12 * fold.value; width: 32; height: 32; radius: 9
        onClicked: { root.turn(); root.forceActiveFocus() }
        Rectangle {
          anchors.centerIn: parent; width: 18; height: 14; radius: 4; color: "transparent"; border.width: 1.4; border.color: folder.hovered ? Look.text : Look.dim
          Rectangle { x: 6; y: 1.4; width: 1.4; height: parent.height - 2.8; color: parent.border.color }
          Rectangle { x: 2.6; y: 2.6; width: 2.4; height: parent.height - 5.2; radius: 1; color: parent.border.color; opacity: 0.55 * (1 - fold.value) }
        }
        Tip { visible: folder.hovered; x: 0; y: folder.height + 6; text: app.t(root.folded ? "side.show" : "side.hide") }
      }
      Shift { x: root.split + 26 + 26 * fold.value; y: 18; height: 32; text: app.t(app.page); font.family: Look.display; font.pixelSize: 20 }

      Flickable {
        id: scroll
        Reel { id: reel; flick: scroll }
        x: root.split + 22; y: 60; width: parent.width - x - 20; height: parent.height - y; clip: true; boundsBehavior: Flickable.StopAtBounds
        contentHeight: pages.children.length ? pages.height + 20 : 0
        C.ScrollBar.vertical: Rail {}
        Item {
          id: pages
          width: parent.width; height: childrenRect.height
          // Each page rises into place when it comes.
          Loader { id: leaf; width: parent.width; opacity: Math.min(1, rise.value * 1.3); transform: Translate { y: (1 - rise.value) * 20 } onItemChanged: { scroll.contentY = 0; rise.jump(0); rise.running = true } Spring { id: rise; target: 1; kind: Pace.open }
            sourceComponent: ({ look: lookPage, themes: themesPage, bar: barPage, desktop: desktopPage, sound: soundPage, lights: lightsPage, files: filesPage, agents: agentsPage, keys: keysPage, about: aboutPage })[app.page] || lookPage }
        }
      }

      Component {
        id: lookPage
        Column {
          spacing: 6
          Head { text: app.t("general") }
          Card { title: app.t("lang"); note: app.t("lang.note"); Choice { options: [["", app.t("lang.system")], ["pt-BR", "Português"], ["en", "English"]]; value: Look.prefs.lang; onChosen: function(to) { Look.choose("lang", to) } } }
          Card {
            title: app.t("power")
            readonly property bool auto: ["full", "light", "low"].indexOf(Look.prefs.power) < 0
            readonly property string what: app.t("power." + Look.level + ".note")
            note: auto ? app.t(app.machine && app.machine.battery && app.machine.battery.inUse ? "power.battery" : "power.now").arg(app.t("power." + Look.level).toLowerCase()) + " " + what : what.charAt(0).toUpperCase() + what.slice(1)
            Choice {
              options: [["auto", app.t("power.auto")], ["full", app.t("power.full")], ["light", app.t("power.light")], ["low", app.t("power.low")]]; value: parent.auto ? "auto" : Look.prefs.power
              onChosen: function(to) { Quickshell.execDetached([app.home + "/.local/bin/skerry", "level", to]) }
            }
          }
          Repeater {
            model: app.advice
            Card {
              id: hint
              required property var modelData
              title: app.t("advice." + modelData.id); note: app.t("advice." + modelData.id + "." + modelData.state)
              Act { visible: !!hint.modelData.command; pad: 30; width: visible ? span : 0; size: 13; text: app.t("advice.do." + hint.modelData.state); onClicked: Quickshell.execDetached(hint.modelData.command) }
            }
          }
          Head { text: app.t("colorsHead") }
          Card {
            title: app.t("colors"); note: panels.length ? app.t("colors." + (Look.prefs.colors || "auto")) + " " + panels.map(p => p.gamut + "%").join(" / ") + " sRGB" : app.t("colors.away")
            readonly property var panels: { try { return JSON.parse(screens.text()) } catch (e) { return [] } }
            FileView { id: screens; path: app.home + "/.cache/skerry/colors/screens.json"; watchChanges: true; printErrors: false; blockLoading: true; onFileChanged: reload() }
            Choice {
              options: [["auto", app.t("colors.o.auto")], ["exact", app.t("colors.o.exact")], ["monitor", app.t("colors.o.monitor")]]; value: Look.prefs.colors || "auto"
              onChosen: function(to) { Look.choose("colors", to); Quickshell.execDetached([app.home + "/.local/bin/skerry", "colors", to]) }
            }
          }
          Head { text: app.t("glassHead") }
          Card { title: app.t("tint"); note: app.t("tint.note"); Dial { value: Look.glass; usual: Look.hints.glass !== undefined ? Look.hints.glass : Look.defaults.glass; onMoved: function(to) { Look.setGlass(Math.round(to * 100) / 100) } } }
          Card {
            title: app.t("accent"); note: app.t("accent.note")
            Row {
              spacing: 9
              // Whatever the wallpaper is, its colour.
              Press {
                id: paper
                width: 26; height: 26; radius: 13; hover: "transparent"
                onClicked: Quickshell.execDetached([app.home + "/.local/bin/skerry", "accent", "auto"])
                RoundImage { anchors.fill: parent; radius: 12; pixels: 60; source: app.wall ? Commons.Util.fileUrl(app.wall) : "" }
                Rectangle { anchors.fill: parent; radius: 12; color: "transparent"; border.width: 1; border.color: Look.shine }
                Hoop { on: Look.prefs.auto === true }
              }
              Repeater {
                model: ["", "#7aa7ff", "#a58bff", "#f275b6", "#ff7a86", "#ff9a45", "#f7c531", "#4fd27d", "#35d0bd"]
                Press {
                  id: dot
                  required property string modelData
                  width: 26; height: 26; radius: 13; base: modelData || Commons.Color.accent; hover: Qt.lighter(modelData || Commons.Color.accent, 1.15)
                  onClicked: { Look.choose("accent", modelData); Quickshell.execDetached([app.home + "/.local/bin/skerry", "accent", modelData || "theme"]) }
                  Hoop { on: Look.prefs.auto !== true && Look.prefs.accent === dot.modelData }
                }
              }
            }
          }
          Card { title: app.t("icons"); note: app.t("icons.note"); Suits {} }
          Card { title: app.t("font"); note: app.t("font.note"); Choice { options: [["inter", app.t("font.inter")], ["omarchy", app.t("font.omarchy")]]; value: Look.prefs.font; onChosen: function(to) { Look.choose("font", to); Quickshell.execDetached([app.home + "/.local/bin/skerry", "font", to]) } } }
          Head { text: app.t("motion") }
          Card { title: app.t("character"); Choice { options: [[false, app.t("springy")], [true, app.t("calm")]]; value: Look.prefs.calm; onChosen: function(to) { Look.choose("calm", to) } } }
          Card { title: app.t("speed"); Choice { options: [[0.7, app.t("slow")], [1, app.t("normal")], [1.4, app.t("fast")]]; value: Look.prefs.speed; onChosen: function(to) { Look.choose("speed", to) } } }
          Card { title: app.t("light"); note: app.t("light.note"); Toggle { on: Look.prefs.light; onClicked: Look.choose("light", !on) } }
        }
      }
      Component {
        id: themesPage
        Column {
          spacing: 6
          Head { text: app.t("paper.head") }
          Card {
            title: app.t("paper"); note: app.t("paper.note")
            Row {
              spacing: 8
              Choice { options: [[0, app.t("paper.never")], [10, "10 min"], [30, "30 min"], [60, "1 h"], [180, "3 h"]]; value: Number(Look.prefs.rotate); onChosen: function(to) { Look.choose("rotate", Number(to)) } }
              Press { tip: "paper.next"; width: 34; height: 34; radius: 10; base: Look.fillHover; onClicked: Quickshell.execDetached([app.home + "/.local/bin/skerry", "paper", "next"]); Glyph { anchors.fill: parent; text: "󰒭"; font.pixelSize: 16 } }
            }
          }
          Card { title: app.t("papers"); note: app.t("papers.note"); Act { pad: 30; height: 36; radius: 10; base: Look.fillHover; size: 13; text: app.t("papers.open"); onClicked: Quickshell.execDetached([app.home + "/.local/bin/skerry-wallpapers"]) } }
          Card { title: app.t("behind"); note: app.t("behind.note"); Toggle { on: Look.prefs.paperBehind; onClicked: Look.choose("paperBehind", !on) } }
          Head { text: app.t("themes.head") }
          component Coats: Flow {
            id: coats
            property var list: []
            width: parent.width; spacing: 12
            Repeater {
              model: coats.list
              Press {
                id: coat
                required property var modelData
                required property int index
                readonly property bool used: app.theme === modelData.id
                width: Math.floor((parent.width - 24) / 3); height: width * 0.6 + 44; radius: 18; base: Look.fill
                onClicked: { if (app.theme.indexOf("skerry-") !== 0) Quickshell.execDetached(["bash", "-c", "printf %s \"$1\" > ~/.config/omarchy/skerry/theme-before", "bash", app.theme]); app.dress(modelData.id) }
                RoundImage { id: view; x: 7; y: 7; width: parent.width - 14; height: parent.height - 51; radius: 12; pixels: 520; source: coat.modelData.wall ? Commons.Util.fileUrl(coat.modelData.wall) : "" }
                // The theme at a glance: a window, a bar and its rings.
                Rectangle {
                  x: view.x + view.width * 0.12; y: view.y + view.height * (coat.hovered ? 0.15 : 0.18); width: view.width * 0.58; height: view.height * 0.5; radius: 10; color: Qt.alpha(coat.modelData.back, 0.86); border.width: 1.5; border.color: coat.modelData.accent
                  Behavior on y { NumberAnimation { duration: Pace.still(180); easing.type: Easing.OutCubic } }
                  Column { x: 11; y: 11; spacing: 6; Repeater { model: [[0.62, coat.modelData.accent, 1], [0.8, coat.modelData.text, 0.75], [0.46, coat.modelData.other, 1]]; Rectangle { required property var modelData; width: view.width * 0.4 * modelData[0]; height: 4; radius: 2; color: modelData[1]; opacity: modelData[2] } } }
                }
                Rectangle {
                  anchors.horizontalCenter: view.horizontalCenter; y: view.y + view.height - height - 8; width: 84; height: 20; radius: 10; color: Qt.alpha(coat.modelData.back, 0.8); border.width: 1; border.color: Qt.alpha(coat.modelData.text, 0.2)
                  Row { anchors.centerIn: parent; spacing: 6; Repeater { model: [coat.modelData.accent, coat.modelData.other, coat.modelData.text]; Rectangle { required property string modelData; width: 9; height: 9; radius: 3; color: modelData } } }
                }
                Label { x: 14; y: parent.height - 38; height: 30; text: coat.modelData.name; font.weight: Font.DemiBold }
                Shift { anchors.right: parent.right; anchors.rightMargin: 14; y: parent.height - 38; height: 30; horizontalAlignment: Text.AlignRight; font.pixelSize: 12; color: coat.used ? Look.accent : Look.dim; text: app.asked === coat.modelData.id ? app.t("themes.wearing") : coat.used ? app.t("themes.used") : coat.modelData.dark ? app.t("themes.dark") : app.t("themes.light") }
                Hoop { on: coat.used; gap: 0; radius: 18; ink: Look.accent }
              }
            }
          }
          Coats { list: app.themes.filter(function(t) { return t.id.indexOf("skerry-") === 0 }) }
          Head { text: app.t("themes.system") }
          Coats { list: app.themes.filter(function(t) { return t.id.indexOf("skerry-") !== 0 }) }
        }
      }
      Component {
        id: barPage
        Column {
          spacing: 6
          Head { text: app.t("start") }
          Card { title: app.t("dock"); note: app.t("dock.note"); Dial { value: ((Look.prefs.dock || 1) - 0.8) / 0.8; usual: 0.25; say: function(v) { return Math.round((0.8 + v * 0.8) * 20) * 5 + "%" } onMoved: function(to) { Look.choose("dock", Math.round((0.8 + to * 0.8) * 20) / 20); app.stretch() } } }
          Card { title: app.t("dockside"); note: app.t("dockside.note"); Choice { options: [["left", app.t("left")], ["bottom", app.t("bottom")], ["right", app.t("right")], ["top", app.t("top")]]; value: app.dock; onChosen: function(to) { app.dock = to; app.run(["omarchy", "bar", "position", to]); if (to === app.edge) app.settle(to === "left" ? "right" : to === "right" ? "left" : "top") } } }
          Card { title: app.t("swell"); note: app.t("swell.note"); Toggle { on: Look.prefs.swell; onClicked: Look.choose("swell", !on) } }
          Card { title: app.t("apps"); note: app.docked ? app.t("apps.now").replace("%1", app.docked) : app.t("apps.note"); Choice { options: [[5, "5"], [8, "8"], [12, "12"], [18, "18"]]; value: Look.prefs.apps; onChosen: function(to) { Look.choose("apps", to) } } }
          Card { title: app.t("bin"); note: app.t("bin.note"); Toggle { on: Look.prefs.bin !== false; onClicked: Look.choose("bin", !on) } }
          Card { title: app.t("tiles"); note: app.t("tiles.note"); Choice { options: [["need", app.t("tiles.need")], ["all", app.t("tiles.all")], ["none", app.t("tiles.none")]]; value: Look.prefs.tiles === false ? "none" : Look.wrap; onChosen: function(to) { Look.choose("tiles", to !== "none"); if (to !== "none") Look.choose("wrap", to); app.stretch() } } }
          Card { title: app.t("hide"); note: app.t("hide.note"); Toggle { on: Look.prefs.hide; onClicked: Look.choose("hide", !on) } }
          Head { text: app.t("group") }
          Card { title: app.t("where"); note: app.t("where.note"); Choice { options: [["left", app.t("left")], ["top", app.t("top")], ["right", app.t("right")], ["bottom", app.t("bottom")]]; value: app.edge; onChosen: function(to) { app.settle(to) } } }
          Card { title: app.t("menubar"); note: app.t("menubar.note"); Toggle { on: Look.prefs.menubar !== false; onClicked: Look.choose("menubar", !on) } }
          Card { title: app.t("clock"); Toggle { on: Look.prefs.clock; onClicked: Look.choose("clock", !on) } }
          Card { title: app.t("status"); Toggle { on: Look.prefs.status; onClicked: Look.choose("status", !on) } }
          Card { title: app.t("load"); Toggle { on: Look.prefs.load; onClicked: Look.choose("load", !on) } }
        }
      }
      Component {
        id: desktopPage
        Column {
          spacing: 6
          Head { text: app.t("desk.gadgets") }
          Card { title: app.t("desk"); note: app.t("desk.note"); Toggle { on: Look.prefs.desk !== false; onClicked: Look.choose("desk", !on) } }
          Card {
            title: app.t("desk.pick"); note: app.t("desk.pick.note")
            Act { pad: 28; height: 32; radius: 10; base: Look.fillHover; size: 13; text: app.t("desk.pick.go"); onClicked: { if (Look.prefs.desk === false) Look.choose("desk", true); app.run(["hyprctl", "-q", "dispatch", "hl.dsp.event(\"skerry:panel:gadgets\")"]) } }
          }
          Head { text: app.t("arrive") }
          Card { title: app.t("day"); note: app.t("day.note"); Choice { options: [["first", app.t("day.first")], ["back", app.t("day.back")], ["off", app.t("day.off")]]; value: Look.prefs.day || "first"; onChosen: function(to) { Look.choose("day", to) } } }
          Card { title: app.t("day.talk"); note: app.t("day.talk.note"); Toggle { on: Look.prefs.dayTalk !== false; onClicked: Look.choose("dayTalk", !on) } }
          Card {
            title: app.t("day.now"); note: app.t("day.now.note")
            Act { pad: 28; height: 32; radius: 10; base: Look.fillHover; size: 13; text: app.t("desk.pick.go"); onClicked: app.run(["hyprctl", "-q", "dispatch", "hl.dsp.event(\"skerry:panel:daily\")"]) }
          }
          Card {
            visible: app.lockHere; title: app.t("lock.ours"); note: app.t("lock.ours.note")
            Toggle { on: app.lockOn; onClicked: app.run(["sh", "-c", on ? "omarchy-plugin-disable io.github.gabrielandre-math.skerry-lock && omarchy-plugin-enable omarchy.lock" : "omarchy-plugin-enable io.github.gabrielandre-math.skerry-lock"]) }
          }
          Card { visible: app.lockOn; title: app.t("lock"); note: app.t("lock.note"); Choice { options: [["off", app.t("lock.off")], ["counts", app.t("lock.counts")], ["titles", app.t("lock.titles")]]; value: Look.prefs.lockShows || "counts"; onChosen: function(to) { Look.choose("lockShows", to) } } }
          Head { text: app.t("desk.files.head") }
          Card { title: app.t("desk.files"); note: app.t("desk.files.note"); Toggle { on: Look.prefs.deskFiles !== false; onClicked: Look.choose("deskFiles", !on) } }
          Card { title: app.t("desk.sort"); note: app.t("desk.sort.note"); Choice { options: [["", app.t("desk.sort.no")], ["kind", app.t("desk.sort.kind")], ["name", app.t("desk.sort.name")], ["date", app.t("desk.sort.date")]]; value: Look.prefs.deskSort || ""; onChosen: function(to) { Look.choose("deskSort", to) } } }
        }
      }
      Component {
        id: filesPage
        Column {
          spacing: 6
          Card { title: app.t("explorer"); note: app.t("explorer.note"); Choice { options: [["skerry", "Skerry"], ["folio", "Folio"]]; value: app.explorer; onChosen: function(to) { app.explorer = to; app.run([app.home + "/.local/bin/skerry", "files", to]) } } }
          Card { title: app.t("icons"); note: app.t("icons.note"); Suits {} }
        }
      }
      Component { id: soundPage; SoundPage {} }
      Component { id: agentsPage; Agents {} }
      Component { id: lightsPage; LightsPage {} }
      Component {
        id: keysPage
        Column {
          spacing: 6
          Repeater {
            model: [["k.start", "SUPER + D"], ["k.day", "SUPER + N"], ["k.daily", "SUPER + B"], ["k.quick", "SUPER + P"], ["k.files", "SUPER + E"], ["k.tasks", "CTRL + SHIFT + ESC"], ["k.clips", "SUPER + CTRL + V"], ["k.search", "SUPER + R"], ["k.ask", "SUPER + U"], ["k.askText", "SUPER + SHIFT + U"], ["k.askScreen", "SUPER + ALT + U"], ["k.windows", "ALT + TAB"], ["k.org", "F3"], ["k.see", "SHIFT + F3"], ["k.toDock", "CTRL + F3"], ["k.toDesk", "CTRL + SHIFT + F3"], ["k.snap", "CTRL + ALT + ←→↑↓"], ["k.min", "SUPER + M"], ["k.menu", "SUPER + SPACE"]]
            Card {
              id: key
              required property var modelData
              title: app.t(modelData[0])
              Row { spacing: 5; Repeater { model: key.modelData[1].split(" + "); Rectangle { id: cap; required property string modelData; width: Math.max(28, capWord.implicitWidth + 18); height: 28; radius: 8; color: Look.fillHover; Label { id: capWord; anchors.centerIn: parent; text: cap.modelData; font.pixelSize: 12 } } } }
            }
          }
        }
      }
      Component {
        id: aboutPage
        Column {
          spacing: 6
          Item { width: parent.width; height: 130; Mark { anchors.centerIn: parent; width: 84 } }
          Card { title: app.t("version"); note: app.t("version.note") }
          Card { title: app.t("turn"); note: app.t("turn.note"); Act { pad: 30; height: 36; radius: 10; base: Look.fillHover; size: 13; text: app.t("turn.do"); onClicked: { app.run([app.home + "/.local/bin/skerry", "off"]) } } }
        }
      }
    }
  }
}
