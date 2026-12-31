-- A video wallpaper only moves on a screen where it can be seen. Covered by windows, a screen keeps the last frame and
-- costs nothing; with all of them covered, the video is not even read. Loaded by windows.lua.
local home = os.getenv("HOME")
local said, turn, leaving = nil, 0, nil

-- Settings > Themes: "Keep moving behind windows". Only at the full level: at the others the video rests when nobody sees it.
local function always()
  local n = io.open(home .. "/.local/state/skerry/level"); local level = n and n:read("l"); if n then n:close() end
  if level == "light" or level == "low" then return false end
  local h = io.open(home .. "/.config/omarchy/skerry/settings.json"); if not h then return false end
  local s = h:read("a"); h:close(); return s:match('"paperBehind"%s*:%s*true') ~= nil
end
local function covered(m, behind)
  if behind then return false end
  local w, h = m.width / m.scale, m.height / m.scale
  if m.transform and m.transform % 2 == 1 then w, h = h, w end
  local tiled, largest = 0, 0
  for _, j in ipairs(hl.get_windows()) do
    if j.address ~= leaving and j.mapped and j.visible and not j.hidden and j.monitor and j.monitor.name == m.name then
      local a = math.max(0, math.min(j.at.x + j.size.x, m.x + w) - math.max(j.at.x, m.x)) * math.max(0, math.min(j.at.y + j.size.y, m.y + h) - math.max(j.at.y, m.y))
      if j.floating then largest = math.max(largest, a) else tiled = tiled + a end
    end
  end
  -- The bar at the top and the dock take about 9% of the screen.
  return math.max(tiled, largest) >= 0.84 * w * h
end

local resting = {}
-- Uncovering counts at once; covering waits for the window to settle (settled = true).
local function check(settled, again)
  local out, all, fresh, behind = {}, true, {}, always()
  for _, m in ipairs(hl.get_monitors()) do
    if covered(m, behind) and (settled or resting[m.name]) then out[#out + 1] = m.name; fresh[m.name] = true else all = false end
  end
  resting = fresh
  local now = table.concat(out, " ") .. (all and "|all" or "|")
  if now == said and not again then return end
  said = now
  hl.dispatch(hl.dsp.exec_cmd(string.format("%s/.local/bin/skerry paper rest '%s' %s", home, table.concat(out, " "), all and "all" or "")))
end
-- With a fullscreen window the player sends a list of its own, and the one from here has to come last.
local function soon(fullscreen) check(false); turn = turn + 1; local mine = turn; hl.timer(function() if turn == mine then check(true, fullscreen) end end, { timeout = 260, type = "oneshot" }) end
for _, e in ipairs({ "window.open", "window.close", "window.minimize", "window.move_to_workspace", "window.fullscreen", "window.update_state", "workspace.active", "workspace.move_to_monitor", "monitor.added", "monitor.removed" }) do hl.on(e, function(j) leaving = e == "window.close" and j and j.address or nil; soon(e == "window.fullscreen") end) end
-- Nothing tells when a window is stretched with the mouse. The player forgets the list when it starts over, so it goes again every 20 s.
local tick = 0
hl.timer(function() tick = tick + 1; check(true, tick % 8 == 0) end, { timeout = 2500, type = "repeat" })
return function() check(true, true) end
