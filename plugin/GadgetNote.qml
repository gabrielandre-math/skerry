import QtQuick
import Quickshell
import Quickshell.Io
import "."

// One sheet to write on. What is written is kept as it is typed.
Item {
  id: gadget
  implicitHeight: 172
  property bool preview: false
  readonly property bool typing: page.activeFocus
  signal wantsKeys()
  FileView { id: kept; path: Quickshell.env("HOME") + "/.local/state/skerry/note.txt"; printErrors: false; blockLoading: true; atomicWrites: true; onLoaded: if (!page.activeFocus) page.text = text() }
  Timer { id: later; interval: 700; onTriggered: if (kept.text() !== page.text) kept.setText(page.text) }
  Component.onDestruction: if (later.running) kept.setText(page.text)
  Rectangle { anchors.fill: parent; radius: 28; color: Qt.alpha("#f5c542", Look.pale ? 0.22 : 0.12) }
  Flickable {
    id: view
    x: 18; y: 16; width: parent.width - 36; height: parent.height - 32; clip: true; contentHeight: page.height; boundsBehavior: Flickable.StopAtBounds; interactive: contentHeight > height
    TextEdit {
      id: page
      width: view.width; height: Math.max(implicitHeight, view.height); wrapMode: TextEdit.Wrap; textFormat: TextEdit.PlainText; readOnly: gadget.preview
      color: Look.text; selectionColor: Look.accent; selectedTextColor: Look.accentText; font.family: Look.font; font.pixelSize: 14
      onTextChanged: if (activeFocus) later.restart()
      onCursorRectangleChanged: { if (cursorRectangle.y < view.contentY) view.contentY = cursorRectangle.y; else if (cursorRectangle.y + cursorRectangle.height > view.contentY + view.height) view.contentY = cursorRectangle.y + cursorRectangle.height - view.height }
      Keys.onEscapePressed: focus = false
    }
    Label { visible: page.text === ""; width: view.width; text: Store.t("g.note.hint"); font.pixelSize: 14; color: Look.dim }
  }
  MouseArea { anchors.fill: parent; visible: !gadget.typing && !gadget.preview; cursorShape: Qt.IBeamCursor; onClicked: { gadget.wantsKeys(); page.forceActiveFocus(); page.cursorPosition = page.length } }
}
