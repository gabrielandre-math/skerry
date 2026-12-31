import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import "."

// Pictures of the person's own folder, one after the other.
Item {
  id: gadget
  implicitHeight: 196
  property bool seen: true
  property int at: -1
  property bool front: false
  readonly property int n: folder.count
  readonly property string file: at >= 0 && at < n ? String(folder.get(at, "filePath")) : ""
  function go() { if (n > 0) at = n === 1 ? 0 : (Math.max(0, at) + 1 + Math.floor(Math.random() * (n - 1))) % n }
  function pressed() { if (file) Quickshell.execDetached(["xdg-open", file]) }
  readonly property var offers: [["\u{f04ad}", Store.t("g.photo.next"), go], ["\u{f0770}", Store.t("g.photo.folder"), function() { Store.run("xdg-open \"$(xdg-user-dir PICTURES)\"") }]]
  FolderListModel { id: folder; folder: "file://" + Quickshell.env("HOME") + "/Pictures"; showDirs: false; nameFilters: ["*.jpg", "*.jpeg", "*.png", "*.webp", "*.avif"]; caseSensitive: false; onStatusChanged: if (status === FolderListModel.Ready && gadget.at < 0) gadget.go() }
  onFileChanged: { var next = front ? one : two; next.source = file ? "file://" + file.split("/").map(encodeURIComponent).join("/") : ""; front = !front }
  Timer { interval: 900000; repeat: true; running: gadget.seen && gadget.n > 1; onTriggered: gadget.go() }
  RoundImage { id: one; anchors.fill: parent; radius: 28; pixels: 720; opacity: gadget.front ? 0 : 1; Behavior on opacity { NumberAnimation { duration: 600; easing.type: Easing.InOutQuad } } }
  RoundImage { id: two; anchors.fill: parent; radius: 28; pixels: 720; opacity: gadget.front ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 600; easing.type: Easing.InOutQuad } } }
  Label { visible: !gadget.n; anchors.centerIn: parent; width: parent.width - 60; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; text: Store.t("g.photo.none"); color: Look.dim }
}
