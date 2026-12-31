import QtQuick
import "."

// A symbol that jumps a little when it changes.
Glyph {
  id: pop
  scale: jump.value
  onTextChanged: { jump.jump(0.55); jump.running = true }
  onVisibleChanged: if (visible) { jump.jump(0.3); jump.running = true }
  Spring { id: jump; target: 1; frequency: 22; damping: 0.42 }
}
