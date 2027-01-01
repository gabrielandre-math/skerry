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
  -- Floated from here, not on its own account: with the tag, tiling the workspace counts with it again.
  if not window.floating then
    hl.dispatch(hl.dsp.window.tag({ tag = "+skerry-loose", window = window }))
    hl.dispatch(hl.dsp.window.float({ action = "on", window = window }))
  end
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
  hl.dispatch(hl.dsp.event(string.format("skerry:zone:%s:%d:%d:%d:%d", m.name, math.floor(x - m.x), math.floor(y - m.y), math.floor(w), math.floor(h))))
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
  if a.zone then hl.dispatch(hl.dsp.event("skerry:zone:stays")) end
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

-- Address -> the smallest size the program took, in points and with the title bar.
local least = {}
hl.on("window.close", function(window) if window then least[window.address] = nil end end)

-- The parts of one axis (1 across, 2 down) with their dividers pushed until each program fits in its own.
-- A divider that two parts share moves for both, so the windows stay in line. Returns what is still missing.
local function push(parts, axis, needs)
  local near = function(a, b) return math.abs(a - b) < 0.002 end
  local group = {}
  for i in ipairs(parts) do group[i] = i end
  for i, a in ipairs(parts) do
    for j = 1, i - 1 do
      local b, joined = parts[j], false
      for _, p in ipairs({ a[axis], a[axis] + a[axis + 2] }) do
        if p > 0.002 and p < 0.998 and (near(p, b[axis]) or near(p, b[axis] + b[axis + 2])) then joined = true end
      end
      if joined and group[i] ~= group[j] then
        local from, to = group[i], group[j]
        for k in ipairs(parts) do if group[k] == from then group[k] = to end end
      end
    end
  end
  for g = 1, #parts do
    local lines, short = { 0, 1 }, false
    for i, a in ipairs(parts) do
      if group[i] == g then
        if needs[i] > a[axis + 2] + 0.0015 then short = true end
        for _, p in ipairs({ a[axis], a[axis] + a[axis + 2] }) do
          local new = true
          for _, l in ipairs(lines) do if near(l, p) then new = false end end
          if new then lines[#lines + 1] = p end
        end
      end
    end
    if short then
      table.sort(lines)
      local size, floor, from, to = {}, {}, {}, {}
      for k = 1, #lines - 1 do size[k], floor[k] = lines[k + 1] - lines[k], 0.18 end
      for i, a in ipairs(parts) do
        if group[i] == g then
          for k, l in ipairs(lines) do
            if near(l, a[axis]) then from[i] = k end
            if near(l, a[axis] + a[axis + 2]) then to[i] = k - 1 end
          end
          if from[i] == to[i] then floor[from[i]] = math.max(floor[from[i]], needs[i]) end
        end
      end
      for i in pairs(from) do
        local has, spare = 0, 0
        for k = 1, #size do
          if k >= from[i] and k <= to[i] then has = has + size[k] else spare = spare + math.max(0, size[k] - floor[k]) end
        end
        local d = needs[i] - has
        if d > 0 and spare > 0 then
          d = math.min(d, spare)
          for k = 1, #size do
            if k >= from[i] and k <= to[i] then size[k] = size[k] + d * size[k] / has
            else size[k] = size[k] - d * math.max(0, size[k] - floor[k]) / spare end
          end
        end
      end
      local sum = { 0 }
      for k = 1, #size do sum[k + 1] = sum[k] + size[k] end
      for i, a in ipairs(parts) do
        if group[i] == g then a[axis], a[axis + 2] = sum[from[i]], sum[to[i] + 1] - sum[from[i]] end
      end
    end
  end
  local rest = 0
  for i, a in ipairs(parts) do rest = rest + math.max(0, needs[i] - a[axis + 2] - 0.0015) end
  return rest
end

-- When the windows of a row do not fit together, swaps the two that help the most, until they do.
local function share(parts, wide, tall)
  local function try(order)
    local t = {}
    for i, k in ipairs(order) do t[i] = { table.unpack(parts[k]) } end
    return push(t, 1, wide) + push(t, 2, tall), t
  end
  local order = {}
  for i in ipairs(parts) do order[i] = i end
  local short, right = try(order)
  for _ = 1, #parts do
    if short <= 0 then break end
    local best, x, y = short - 0.001, nil, nil
    for i = 1, #order do
      for j = 1, i - 1 do
        order[i], order[j] = order[j], order[i]
        local f = try(order)
        order[i], order[j] = order[j], order[i]
        if f < best then best, x, y = f, i, j end
      end
    end
    if not x then break end
    order[x], order[y] = order[y], order[x]
    short, right = try(order)
  end
  return right
end

-- Puts each window in its part. Only then is it known which ones did not shrink enough, so it checks and shares again.
local function arrange(list, in_view, round)
  local parts, windows, wide, tall = {}, {}, {}, {}
  for _, l in ipairs(list) do
    local window = hl.get_window("address:" .. l[1])
    if window and window.monitor then
      local i, _, _, w, h = #parts + 1, place(window.monitor, ZONES.full)
      local m = least[window.address] or {}
      parts[i], windows[i] = { l[2], l[3], l[4], l[5] }, window
      wide[i], tall[i] = m.w and (m.w + GAP + 1) / (w + GAP) or 0, m.h and (m.h + GAP + 1) / (h + GAP) or 0
    end
  end
  parts = share(parts, wide, tall)
  for i, window in ipairs(windows) do
    if in_view then snap(window, parts[i]) else skerry_windows.still(window, function() snap(window, parts[i]) end) end
  end
  if round >= 4 then return end
  hl.timer(function()
    local changed = false
    for i, old in ipairs(windows) do
      local window = hl.get_window("address:" .. old.address)
      if window and window.monitor then
        local _, _, w, h = place(window.monitor, parts[i])
        local t, m = title(window), least[window.address] or {}
        if window.size.x > w + 2 and window.size.x > (m.w or 0) then m.w, changed = window.size.x, true end
        if window.size.y + t > h + 2 and window.size.y + t > (m.h or 0) then m.h, changed = window.size.y + t, true end
        least[window.address] = m
        -- A size that came 1 or 2 px off is asked for again.
        local dx, dy = math.abs(window.size.x - w), math.abs(window.size.y + t - h)
        if dx + dy > 0 and dx <= 2 and dy <= 2 then changed = true end
      end
    end
    if changed then arrange(list, in_view, round + 1) end
  end, { timeout = 70, type = "oneshot" })
end

-- For the organizer.
skerry_snap = {
  -- Several at once, { address, x, y, width, height }, already in place when the organizer goes away.
  lay = function(list, in_view) arrange(list, in_view, 1); return hl.dsp.no_op() end,
  zone = function(address, x, y, w, h)
    local window = hl.get_window("address:" .. address)
    if window then snap(window, { x, y, w, h }) end
    return hl.dsp.no_op()
  end,
}
