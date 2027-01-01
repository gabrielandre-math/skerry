-- Key combinations of Skerry. Loaded by start.lua while the bar is on; with it off, Omarchy's own come back.
-- A combination written in the file "keys-kept" is left alone. The installer puts there the ones you bound yourself.
local home = os.getenv("HOME")
local kept = {}
local f = io.open(home .. "/.config/omarchy/skerry/keys-kept")
if f then
  for line in f:lines() do kept[line:upper():gsub("%s", "")] = true end
  f:close()
end
local function bind(keys, description, action, options)
  if not kept[keys:upper():gsub("%s", "")] then o.rebind(keys, description, action, options) end
end
local function tell(message) return hl.dsp.event("skerry:" .. message) end
local command = home .. "/.local/bin/skerry"

bind("SUPER + D", "Start", tell("panel:start"))
bind("SUPER + N", "Day panel", tell("panel:home"))
bind("SUPER + B", "Overview of the day", tell("panel:daily"))
bind("SUPER + P", "Quick settings", tell("panel:quick"))
bind("SUPER + R", "Quick search", tell("panel:search"))
bind("SUPER + CTRL + V", "Clipboard", tell("panel:clips"))
bind("SUPER + M", "Minimize window", command .. " minimize")
if io.open(command .. "-files") then bind("SUPER + E", "Files", command .. " open-files") end
if io.open(command .. "-tasks") then bind("CTRL + SHIFT + Escape", "Task manager", "uwsm-app -- " .. command .. "-tasks") end
-- Asking the agents: from nothing, about the selected text, about a piece of the screen.
if io.open(command .. "-ask") then
  local ask = "uwsm-app -- " .. command .. "-ask"
  bind("SUPER + U", "Ask an agent", ask)
  bind("SUPER + SHIFT + U", "Ask about the selected text", ask .. " text")
  bind("SUPER + ALT + U", "Ask about a piece of the screen", ask .. " screen")
end

-- Alt+Tab with the windows live: holding shows them, letting Alt go picks the one chosen.
if not kept["ALT+TAB"] then
  local holding = false
  local function walk(way)
    return function() holding = true; hl.dispatch(tell("windows:" .. way)) end
  end
  bind("ALT + TAB", "Switch window", walk("next"), { repeating = true })
  bind("ALT + SHIFT + TAB", "Switch window backwards", walk("prev"), { repeating = true })
  o.bind("ALT + Alt_L", "Go to the chosen window", function()
    if holding then holding = false; hl.dispatch(tell("windows:done")) end
  end, { release = true, transparent = true, ignore_mods = true, non_consuming = true })
end
