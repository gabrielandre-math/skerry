-- Keys of the islands that are not combinations. Loaded by bindings.lua while the islands are on.
local function tell(message) hl.dispatch(hl.dsp.event("skerry:" .. message)) end

-- The Super key by itself opens Start. Holding it, combining it with another key or dragging with the mouse does not count.
local SUPER = { [133] = true, [134] = true }
local alone, turn, where = false, 0, nil
hl.on("input.keyboard.key", function(key, _, down)
  if down == 1 and not SUPER[key] then alone = false end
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
  ["skerry-side"] = true, ["skerry-shade"] = true, ["skerry-desk"] = true, ["skerry-files"] = true, ["skerry-flight"] = true }
local function inside(p, x, y, w, h) return p.x >= x and p.y >= y and p.x < x + w and p.y < y + h end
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
  tell(string.format("desk:%s:%d:%d", m.name, math.floor(p.x - m.x), math.floor(p.y - m.y)))
end, { non_consuming = true, description = "Desktop menu" })

-- F3 arranges the windows at once, and again changes the layout; with SHIFT it shows them all. Mac keyboards send LaunchA in place of F3.
for _, key in ipairs({ "F3", "XF86LaunchA" }) do
  hl.bind(key, function() tell("panel:arrange") end, { description = "Arrange windows" })
  hl.bind("SHIFT + " .. key, function() tell("panel:organizer") end, { description = "See all windows" })
end
