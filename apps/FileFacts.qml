import QtQuick
import Quickshell
import Quickshell.Io
import "Kit"

// What is known of one thing, or of many together. The size is counted on the disk and grows while one reads.
Item {
  id: props
  required property var app
  // The paths, and the one entry when it is only one.
  property var files: []
  property var entry: null
  readonly property bool one: files.length === 1
  property var card: ({})
  property var sum: ({ files: 0, folders: 0, size: 0, disk: 0, shut: 0, done: false })
  property var opener: ({ usual: "", mime: [], apps: [] })
  property int way: 0
  readonly property real tall: head.height + (one ? 44 : 0) + (way ? rights.height : facts.height) + 34
  onFilesChanged: load()
  Component.onCompleted: load()
  function load() {
    counting.running = false; reading.running = false; asking.running = false
    if (!files.length) return
    way = 0; card = {}; sum = { files: 0, folders: 0, size: 0, disk: 0, shut: 0, done: false }; opener = { usual: "", mime: [], apps: [] }
    counting.command = [app.tool, "folders", "size"].concat(files); counting.running = true
    if (files.length === 1) { reading.command = [app.tool, "folders", "card", files[0]]; reading.running = true }
  }
  Process { id: counting; stdout: SplitParser { onRead: function(l) { try { props.sum = JSON.parse(l) } catch (e) {} } } }
  Process { id: reading; stdout: StdioCollector { onStreamFinished: { try { props.card = JSON.parse(text) } catch (e) {} if (props.card.ok && !props.card.dir) { asking.command = [props.app.tool, "folders", "programs"].concat(props.files); asking.running = true } } } }
  Process { id: asking; stdout: StdioCollector { onStreamFinished: try { props.opener = JSON.parse(text) } catch (e) {} } }
  readonly property int mode: card.mode === undefined ? 0 : card.mode & 511
  function flip(bit) { var m = mode ^ bit; card = Object.assign({}, card, { mode: card.mode & ~511 | m }); app.setMode(files[0], m.toString(8)) }
  function amount() {
    if (!sum.done && !sum.files && !sum.folders) return app.t("p.counting")
    var s = app.bytes(sum.size) + (sum.size >= 1000 ? " (" + app.count(sum.size) + " bytes)" : "")
    return sum.done ? s : s + "..."
  }
  function inside() {
    var f = sum.files, d = Math.max(0, sum.folders - (one && card.dir ? 1 : 0)), l = []
    l.push(f === 1 ? app.t("fm.files.one") : app.t("fm.files").arg(app.count(f)))
    if (d) l.push(d === 1 ? app.t("fm.folders.one") : app.t("fm.folders").arg(app.count(d)))
    return l.join(", ")
  }
  Item {
    id: head
    x: 22; y: 20; width: parent.width - 44; height: 76
    Repeater {
      model: props.one ? 1 : Math.min(3, props.files.length)
      FileFace { required property int index; readonly property int back: (props.one ? 1 : Math.min(3, props.files.length)) - 1 - index; x: back * 8; y: back * 4; width: 66; height: 64; rotation: back * 5; opacity: 1 - back * 0.2; pixels: 96; home: props.app.home; entry: props.files[back] ? props.app.entryOf(props.files[back]) : null }
    }
    Label { x: 90; y: 10; width: parent.width - x; maximumLineCount: 2; wrapMode: Text.Wrap; font.pixelSize: 15; font.weight: Font.DemiBold; text: props.one ? props.files[0] === "/" ? props.app.t("disk") : props.app.title(props.files[0]) : props.app.t("items").arg(props.app.count(props.files.length)) }
    Label { x: 90; y: 48; width: parent.width - x; font.pixelSize: 12; color: Look.dim; text: props.one ? (props.card.ok === false ? props.app.t("p.locked") : props.app.kindOf(props.app.entryOf(props.files[0]))) : props.inside() }
  }
  FileSheet.Ways { visible: props.one; x: 22; y: head.y + head.height + 8; width: parent.width - 44; names: [props.app.t("fm.props.main"), props.app.t("fm.props.rights")]; at: props.way; onChosen: function(i) { props.way = i } }
  component Fact: Item {
    id: fact
    property string title: ""
    property string text: ""
    property string more: ""
    default property alias extra: slot.data
    visible: text !== ""
    width: facts.width; height: visible ? Math.max(28, said.implicitHeight + 11 + (more ? 15 : 0)) : 0
    Label { y: 6; width: 104; font.pixelSize: 12; color: Look.dim; text: fact.title }
    Label { id: said; x: 108; y: 5; width: parent.width - x - slot.childrenRect.width - (slot.children.length ? 8 : 0); wrapMode: Text.WrapAnywhere; maximumLineCount: 3; font.features: ({ tnum: 1 }); text: fact.text }
    Label { visible: fact.more !== ""; x: 108; y: said.y + said.implicitHeight + 1; width: parent.width - x; font.pixelSize: 11; color: Look.dim; text: fact.more }
    Item { id: slot; anchors.right: parent.right; width: childrenRect.width; height: 28 }
  }
  Column {
    id: facts
    visible: props.way === 0 || !props.one
    x: 22; y: head.y + head.height + (props.one ? 52 : 8); width: parent.width - 44
    Fact { title: props.app.t("size"); text: props.amount(); more: props.sum.done && Math.abs(props.sum.disk - props.sum.size) > 4096 ? props.app.t("fm.props.disk").arg(props.app.bytes(props.sum.disk)) : "" }
    Fact { title: props.app.t("fm.props.inside"); text: props.one && props.card.dir ? props.inside() : ""; more: props.sum.shut ? (props.sum.shut === 1 ? props.app.t("fm.props.shut.one") : props.app.t("fm.props.shut").arg(props.app.count(props.sum.shut))) : "" }
    Fact { title: props.app.t("place"); text: props.files.length ? (props.app.parentOf(props.files[0]) + "/").replace(props.app.home + "/", "~/").replace(/(.)\/$/, "$1") : ""; Press { id: copy; width: 26; height: 26; radius: 8; activeFocusOnTab: false; onClicked: { Quickshell.clipboardText = props.files.join("\n"); said_.text = "󰄬"; back.restart() } Glyph { id: said_; anchors.fill: parent; text: "󰆏"; font.pixelSize: 14; color: Look.dim } Timer { id: back; interval: 1200; onTriggered: said_.text = "󰆏" } Tip { visible: copy.hovered; text: props.app.t("copyPath") } } }
    Fact { title: props.app.t("fm.props.link"); text: props.card.link || "" }
    Fact { title: props.app.t("fm.props.created"); text: props.card.created ? props.app.when(props.card.created) : "" }
    Fact { title: props.app.t("modified"); text: props.card.modified ? props.app.when(props.card.modified) : "" }
    Fact { title: props.app.t("fm.props.opened"); text: props.card.opened ? props.app.when(props.card.opened) : "" }
    Fact {
      readonly property var e: props.opener.usual ? props.app.program(props.opener.usual) : null
      title: props.app.t("fm.props.opens"); text: props.one && props.card.ok && !props.card.dir ? (e ? e.name : props.app.t("fm.props.none")) : ""
      Press { width: change.implicitWidth + 20; height: 26; radius: 8; base: Look.fill; activeFocusOnTab: false; onClicked: props.app.choosing = props.files; Label { id: change; anchors.centerIn: parent; font.pixelSize: 12; text: props.app.t("fm.props.change") } }
    }
    Pieces.Tick { visible: props.one && props.card.ok === true && !props.card.dir; x: -6; width: parent.width + 6; enabled: props.card.mine === true; opacity: enabled ? 1 : 0.5; on: (props.mode & 64) > 0; text: props.app.t("fm.props.runs"); onClicked: props.flip(props.mode & 64 ? props.mode & 73 : 73 & ~props.mode & ((props.mode & 292) >> 2)) }
  }
  Column {
    id: rights
    visible: props.way === 1 && props.one
    x: 22; y: facts.y; width: parent.width - 44; spacing: 2
    Row { x: 132; Repeater { model: ["fm.props.read", "fm.props.write", "fm.props.run"]; Label { required property string modelData; width: (rights.width - 132) / 3; height: 26; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 11; color: Look.dim; text: props.app.t(modelData) } } }
    Repeater {
      model: [["fm.props.owner", "owner", 6], ["fm.props.group", "group", 3], ["fm.props.others", "", 0]]
      Item {
        id: who
        required property var modelData
        width: rights.width; height: 40
        Label { y: modelData[1] ? 4 : 11; width: 128; text: props.app.t(modelData[0]) }
        Label { visible: modelData[1] !== ""; y: 20; width: 128; font.pixelSize: 11; color: Look.dim; text: modelData[1] ? props.card[modelData[1]] || "" : "" }
        Row {
          x: 132; height: parent.height
          Repeater {
            model: [4, 2, 1]
            Item {
              id: cell
              required property int modelData
              readonly property int bit: modelData << who.modelData[2]
              readonly property bool on: (props.mode & bit) > 0
              width: (rights.width - 132) / 3; height: 40
              Press {
                id: box
                anchors.centerIn: parent; width: 30; height: 30; radius: 9; enabled: props.card.mine === true; opacity: enabled ? 1 : 0.5; onClicked: props.flip(cell.bit)
                Check { anchors.centerIn: parent; width: 18; height: 18; on: cell.on; near: box.hovered }
              }
            }
          }
        }
      }
    }
    Label { visible: props.card.mine === false; width: parent.width; height: 30; wrapMode: Text.Wrap; font.pixelSize: 11; color: Look.dim; text: props.app.t("fm.props.notmine") }
  }
}
