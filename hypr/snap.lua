-- Snapping of floating windows: dragging to an edge, CTRL + ALT + arrows and the organizer (F3).
-- Loaded by windows.lua.
local GAP = 8
-- Height of the title bar, which the windows of the islands do not have.
local function title(window) return skerry_windows and skerry_windows.bar and skerry_windows.bar(window) or 30 end
local ZONES = {
  left = { 0, 0, 0.5, 1 }, right = { 0.5, 0, 0.5, 1 }, full = { 0, 0, 1, 1 },
  left_top = { 0, 0, 0.5, 0.5 }, left_bottom = { 0, 0.5, 0.5, 0.5 },
  right_top = { 0.5, 0, 0.5, 0.5 }, right_bottom = { 0.5, 0.5, 0.5, 0.5 },
}
-- Address -> where the window was before it snapped, and the zone it went to.
local before = {}

local function screen(m)
  local w, h = math.floor(m.width / m.scale + 0.5), math.floor(m.height / m.scale + 0.5)
  if (m.transform or 0) % 2 == 1 then w, h = h, w end
  return w, h
end

-- The rectangle of a zone, title bar included.
local function place(m, z)
  local w, h = screen(m)
  local r = m.reserved or {}
  local x, y = m.x + (r.left or 0), m.y + (r.top or 0)
  w, h = w - (r.left or 0) - (r.right or 0) - GAP, h - (r.top or 0) - (r.bottom or 0) - GAP
  local x1, y1 = math.floor(x + GAP + z[1] * w + 0.5), math.floor(y + GAP + z[2] * h + 0.5)
  local x2, y2 = math.floor(x + (z[1] + z[3]) * w + 0.5), math.floor(y + (z[2] + z[4]) * h + 0.5)
  return x1, y1, x2 - x1, y2 - y1
end

local function put(window, x, y, w, h)
  hl.dispatch(hl.dsp.window.resize({ x = w, y = h, relative = false, window = window }))
  hl.dispatch(hl.dsp.window.move({ x = x, y = y, relative = false, window = window }))
end

-- A program whose smallest size is larger than the zone stays larger, without leaving the screen or covering the bar.
local function fit(address, m, x, y, w, h)
  local window = hl.get_window("address:" .. address)
  if not window or window.size.x <= w + 2 and window.size.y <= h + 2 then return end
  local x1, y1, wide, tall = place(m, ZONES.full)
  hl.dispatch(hl.dsp.window.move({
    x = math.max(x1, math.min(x, x1 + wide - window.size.x)),
    y = math.max(y1 + title(window), math.min(y, y1 + tall - window.size.y)),
    relative = false, window = window,
  }))
end

local function snap(window, z, name, monitor)
  monitor = monitor or window.monitor
  if not monitor then return end
  if (window.fullscreen or 0) ~= 0 then
    hl.dispatch(hl.dsp.window.fullscreen({ mode = window.fullscreen == 1 and "maximized" or "fullscreen", action = "unset", window = window }))
  end
  if not before[window.address] then
    before[window.address] = { x = window.at.x, y = window.at.y, w = window.size.x, h = window.size.y }
  end
  if not window.floating then hl.dispatch(hl.dsp.window.float({ action = "on", window = window })) end
  local x, y, w, h = place(monitor, z)
  before[window.address].zone = name or "other"
  local address, t = window.address, title(window)
  put(window, x, y + t, w, h - t)
  fit(address, monitor, x, y + t, w, h - t)
  hl.timer(function() fit(address, monitor, x, y + t, w, h - t) end, { timeout = 60, type = "oneshot" })
end

local function release(window)
  local a = before[window.address]
  if not a then return end
  before[window.address] = nil
  put(window, a.x, a.y, a.w, a.h)
end

hl.on("window.close", function(window) if window then before[window.address] = nil end end)

-- Keyboard: the sides, the quarters from them, up for the whole screen and down to go back.
local STEP = {
  left = { left_top = "left", left_bottom = "left", right_top = "left_top", right_bottom = "left_bottom", _ = "left" },
  right = { right_top = "right", right_bottom = "right", left_top = "right_top", left_bottom = "right_bottom", _ = "right" },
  up = { left = "left_top", right = "right_top", left_bottom = "left", right_bottom = "right", _ = "full" },
  down = { left = "left_bottom", right = "right_bottom", left_top = "left", right_top = "right" },
}
local function walk(side)
  local window = hl.get_active_window()
  if not window or window.pinned then return end
  local now = before[window.address] and before[window.address].zone
  local to = now and STEP[side][now] or STEP[side]._
  if to then snap(window, ZONES[to], to) elseif now then release(window) end
end
for side, name in pairs({ left = "left half", right = "right half", up = "whole screen", down = "back to its size" }) do
  hl.bind("CTRL + ALT + " .. side, function() walk(side) end, { description = "Window: " .. name })
end

-- Dragging: nothing tells that it began, but only then does the window move along with the cursor.
local seen, drag = nil, nil
local clock

local function show(name, m)
  if drag.zone == name and drag.screen == (name and m.name) then return end
  drag.zone, drag.screen = name, name and m.name
  if not name then hl.dispatch(hl.dsp.event("skerry:zone")); return end
  local x, y, w, h = place(m, ZONES[name])
  hl.dispatch(hl.dsp.event(string.format("skerry:zone:%s:%d:%d:%d:%d", m.name, x - m.x, y - m.y, w, h)))
end

local function edge(c)
  local m = hl.get_monitor_at_cursor()
  if not m then return nil end
  local w, h = screen(m)
  local x, y = c.x - m.x, c.y - m.y
  local side = x < 14 and "left" or x > w - 14 and "right" or nil
  if side then return side .. (y < h * 0.2 and "_top" or y > h * 0.8 and "_bottom" or ""), m end
  if y < 14 then return "full", m end
  return nil, m
end

local function drop()
  local a = drag
  drag = nil
  clock:set_timeout(120)
  if not a then return end
  if a.zone then hl.dispatch(hl.dsp.event("skerry:zone")) end
  local window = hl.get_window("address:" .. a.address)
  if not window then return end
  local was = before[a.address]
  if a.zone then
    if not was then before[a.address] = { x = a.x, y = a.y, w = window.size.x, h = window.size.y } end
    snap(window, ZONES[a.zone], a.zone, hl.get_monitor(a.screen))
  elseif was then
    -- Taken out of the zone, it goes back to its size, under the cursor.
    local c = hl.get_cursor_pos() or window.at
    local share = math.max(0.1, math.min(0.9, (c.x - window.at.x) / window.size.x))
    before[a.address] = nil
    put(window, math.floor(c.x - share * was.w), window.at.y, was.w, was.h)
  end
end

local function look()
  local window, c = hl.get_active_window(), hl.get_cursor_pos()
  if not window or not c or not window.floating or (window.fullscreen or 0) ~= 0 then
    seen = nil
    if drag then drop() end
    return
  end
  local v = seen
  seen = { address = window.address, x = window.at.x, y = window.at.y, w = window.size.x, h = window.size.y, cx = c.x, cy = c.y }
  if not v or v.address ~= window.address then return end
  local dx, dy, mx, my = seen.x - v.x, seen.y - v.y, c.x - v.cx, c.y - v.cy
  local moved, mouse = math.abs(dx) + math.abs(dy) > 0, math.abs(mx) + math.abs(my)
  if drag then
    -- At the top the window stops under the bar while the cursor keeps going up.
    local held = c.y < window.at.y - title(window)
    if not moved and (held and math.abs(mx) or mouse) > 1 then drop(); seen = nil; return end
    -- Nothing tells that the button went up. With the cursor at rest, 2 px back and forth show whether the window still follows it.
    if mouse <= 1 and (drag.zone or before[drag.address]) then
      local middle = window.monitor and window.monitor.x + screen(window.monitor) / 2 or c.x
      drag.nudge = not drag.nudge
      hl.dispatch(hl.dsp.cursor.move({ x = math.floor(c.x + ((c.x > middle) == drag.nudge and -2 or 2)), y = math.floor(c.y) }))
      return
    end
    local name, m = edge(c)
    -- On the way to the next monitor does not count.
    if name and name ~= drag.zone and mouse > 24 then return end
    show(name, m)
  elseif moved and mouse > 1 and math.abs(dx - mx) <= 2 and math.abs(dy - my) <= 2 and seen.w == v.w and seen.h == v.h then
    drag = { address = window.address, x = v.x, y = v.y, zone = nil, screen = nil }
    clock:set_timeout(30)
  end
end
clock = hl.timer(look, { timeout = 120, type = "repeat" })

-- For the organizer.
skerry_snap = {
  -- Several at once, { address, x, y, width, height }, already in place when the organizer goes away.
  lay = function(list, in_view)
    for _, l in ipairs(list) do
      local window = hl.get_window("address:" .. l[1])
      local zone = { l[2], l[3], l[4], l[5] }
      if window and in_view then snap(window, zone)
      elseif window then skerry_windows.still(window, function() snap(window, zone) end) end
    end
    return hl.dsp.no_op()
  end,
  zone = function(address, x, y, w, h)
    local window = hl.get_window("address:" .. address)
    if window then snap(window, { x, y, w, h }) end
    return hl.dsp.no_op()
  end,
}
