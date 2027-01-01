import QtQuick
import "."

// The lamps of the computer: on or off here, the rest in Settings.
Tile {
  id: tile
  glyph: Lights.lit ? "󰛨" : "󰌶"; name: Store.t("lights"); on: Lights.lit
  detail: Store.t(!Lights.lit ? "off" : Lights.conf.follow && !tile.tight ? Lights.on ? "lights.now" : "lights.follow" : "on")
  onClicked: Store.settings("lights")
  onToggled: Lights.turn(!Lights.lit)
}
