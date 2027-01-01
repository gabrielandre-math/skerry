-- Keys of the islands that are not combinations. Loaded by bindings.lua while the islands are on.
local function tell(message) hl.dispatch(hl.dsp.event("skerry:" .. message)) end

-- The Super key by itself opens Start. Holding it, combining it with another key or dragging with the mouse does not count.
local SUPER, ESC, SHIFT = { [133] = true, [134] = true }, 9, { [50] = true, [62] = true }
local alone, turn, where, held = false, 0, nil, false
-- The desktop does not have the keyboard, and a click on it does not say that SHIFT is held. It is only told with the pointer outside the window being typed in.
local function shift(down)
  if not down then if held then held = false; tell("shift:0") end; return end
  local j, p = hl.get_active_window(), hl.get_cursor_pos()
  if p and not (j and p.x >= j.at.x and p.y >= j.at.y and p.x < j.at.x + j.size.x and p.y < j.at.y + j.size.y) then held = true; tell("shift:1") end
end
hl.on("input.keyboard.key", function(key, _, down)
  if down == 1 and not SUPER[key] then alone = false end
  -- Esc in the middle of a drag gives back what is in the hand. The key goes on its way.
  if down == 1 and key == ESC then tell("esc") end
  if SHIFT[key] then shift(down == 1) end
end)
for _, key in ipairs({ "Super_L", "Super_R" }) do
  hl.bind(key, function()
    alone, turn, where = true, turn + 1, hl.get_cursor_pos()
    local mine = turn
    hl.timer(function() if turn == mine then alone = false end end, { timeout = 450, type = "oneshot" })
  end, { ignore_mods = true, non_consuming = true, transparent = true })
  hl.bind(key, function()
    local now = hl.get_cursor_pos()
    local still = where and now and math.abs(now.x - where.x) + math.abs(now.y - where.y) < 12
    if alone and still then tell("panel:start") end
    alone = false
  end, { ignore_mods = true, release = true, non_consuming = true, transparent = true, description = "Start" })
end

-- A right click on the empty desktop opens its menu. These layers let the click through; the bar checks its own islands.
local THROUGH = { ["omarchy-background"] = true, ["omarchy-bar-mist"] = true, ["omarchy-bar"] = true, ["omarchy-notifications"] = true,
  ["skerry-side"] = true, ["skerry-shade"] = true, ["skerry-beat"] = true, ["skerry-desk"] = true, ["skerry-files"] = true, ["skerry-flight"] = true, ["skerry-glance"] = true }
local function inside(p, x, y, w, h) return p.x >= x and p.y >= y and p.x < x + w and p.y < y + h end
local asked = nil
hl.bind("mouse:273", function()
  local p = hl.get_cursor_pos(); if not p then return end
  for _, w in ipairs(hl.get_windows()) do
    -- For Hyprland a minimized window is still visible where it was: what counts is its workspace.
    local a = w.workspace
    if w.visible and w.mapped and not w.hidden and (w.pinned or not a or a.active) and inside(p, w.at.x, w.at.y, w.size.x, w.size.y) then return end
  end
  for _, c in ipairs(hl.get_layers()) do
    if c.mapped and c.layer > 0 and not THROUGH[c.namespace] and inside(p, c.x, c.y, c.w, c.h) then return end
  end
  local m = hl.get_monitor_at_cursor(); if not m then return end
  asked = p
  tell(string.format("desk:%s:%d:%d", m.name, math.floor(p.x - m.x), math.floor(p.y - m.y)))
end, { non_consuming = true, description = "Desktop menu" })
-- The same gesture can go on to a line and let go there: the menu has to know when the button came up and how far the pointer went.
hl.bind("mouse:273", function()
  local p = hl.get_cursor_pos()
  if asked and p then tell("desk:up:" .. math.floor(math.abs(p.x - asked.x) + math.abs(p.y - asked.y))) end
  asked = nil
end, { release = true, non_consuming = true, ignore_mods = true })

-- F3 arranges the windows at once, and again changes the layout; with SHIFT it shows them all, with CTRL the keyboard goes to the dock, and with both to the gadgets. Mac keyboards send LaunchA in place of F3.
for _, key in ipairs({ "F3", "XF86LaunchA" }) do
  hl.bind(key, function() tell("panel:arrange") end, { description = "Arrange windows" })
  hl.bind("SHIFT + " .. key, function() tell("panel:organizer") end, { description = "See all windows" })
  hl.bind("CTRL + " .. key, function() tell("panel:dock") end, { description = "Keyboard to the dock" })
  hl.bind("CTRL + SHIFT + " .. key, function() tell("panel:desk") end, { description = "Keyboard to the gadgets" })
end
