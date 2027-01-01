import QtQuick
import "."

// The wallpapers found for a request: one touch puts one on, and it says how the download goes.
Grid {
  id: papers
  required property var job
  readonly property var all: job.papers || []
  width: parent ? parent.width : 0; columns: 2; spacing: 10
  Repeater {
    model: papers.all.length
    Press {
      id: tile
      required property int index
      readonly property var one: papers.all[index] || ({})
      readonly property bool getting: one.state === "getting"
      readonly property bool used: one.state === "used"
      width: (papers.width - papers.spacing) / 2; height: Math.round(width * 9 / 16) + 26; radius: 14; base: "transparent"; hover: "transparent"
      enabled: !getting && !used
      onClicked: Services.run(["wear", papers.job.id, String(index)])
      Rectangle { width: parent.width; height: parent.height - 26; radius: 14; color: Look.fill }
      RoundImage { width: parent.width; height: parent.height - 26; radius: 14; pixels: 640; source: tile.one.face ? "file://" + String(tile.one.face).split("/").map(encodeURIComponent).join("/") : "" }
      Rectangle { width: parent.width; height: parent.height - 26; radius: 14; color: "transparent"; border.width: 2; border.color: tile.used ? Look.accent : "transparent" }
      Rectangle {
        visible: opacity > 0; opacity: tile.hovered || tile.getting || tile.used || tile.one.state === "failed" ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Pace.fade } }
        x: 8; y: tile.height - 26 - height - 8; width: Math.min(tile.width - 16, word.implicitWidth + 20); height: 24; radius: 12; color: tile.used ? Look.accent : Qt.rgba(0, 0, 0, 0.62)
        Label { id: word; anchors.centerIn: parent; width: Math.min(implicitWidth, parent.width - 16); font.pixelSize: 11; font.weight: Font.Medium; color: tile.used ? Look.accentText : "#ffffff"; text: tile.getting ? Math.round(tile.one.done || 0) + "%" : Store.t("as.paper." + (tile.used ? "used" : tile.one.state === "failed" ? "failed" : "use")) }
      }
      Label { x: 4; y: parent.height - 21; width: parent.width - 8; font.pixelSize: 11; color: Look.dim; text: tile.one.note || tile.one.title || "" }
    }
  }
}
