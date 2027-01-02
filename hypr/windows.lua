-- Windows kept in the dock. Loaded by bindings.lua while the islands are on.
-- The pointer only moves by hand: a window that comes to the front does not pull it to its middle, and keeps the keyboard until the pointer enters
-- another one.
hl.config({ cursor = { no_warps = true }, input = { mouse_refocus = false } })

local KEPT = "special:minimized"
local function kept(window) return window and window.workspace and window.workspace.name == KEPT end

-- An address for Hyprland, with or without 0x; without one, the window in use.
local function which(address)
  if not address or address == "" then return hl.get_active_window() end
  return hl.get_window("address:0x" .. tostring(address):gsub("^0x", ""))
end

-- Goes and comes at once: the bar is what shows the way to the icon.
local function still(window, act)
  local target = "address:" .. window.address
  hl.dispatch(hl.dsp.window.set_prop({ prop = "no_anim", value = "1", window = target }))
  act(target)
  hl.timer(function() if hl.get_window(target) then hl.dispatch(hl.dsp.window.set_prop({ prop = "no_anim", value = "unset", window = target })) end end, { timeout = 80, type = "oneshot" })
end

-- With a maximized window, Hyprland keeps over it every floating one that was ever in front, even after a click on the maximized one.
-- Here the maximized window that is clicked or called comes to the front, and the others go behind it in the order they were in.
-- A question of the program itself, like "Save as", stays over it: with it out of sight the window would seem frozen.
hl.window_rule({ match = { modal = true }, tag = "+question" })
hl.window_rule({ match = { class = "^(xdg-desktop-portal.*|hyprpolkitagent|polkit-.*)$" }, tag = "+question" })
-- Some programs do not say that a window is a question. Another window of the same program counts as one, except in those that open several alike.
local MANY = { "chrom", "brave", "edge", "vivaldi", "helium", "firefox", "zen", "librewolf", "kitty", "foot", "ghostty", "alacritty", "wezterm", "code", "cursor", "obsidian" }
local function question(window, whole)
  for _, t in pairs(type(window.tags) == "table" and window.tags or { window.tags }) do
    if tostring(t):gsub("%*$", "") == "question" then return true end
  end
  if window.pid ~= whole.pid then return false end
  local class = (window.class or ""):lower()
  for _, name in ipairs(MANY) do if class:find(name, 1, true) then return false end end
  return true
end
-- The maximized window of a workspace, the floating ones over it from the lowest to the highest, and whether it is the last of the stack.
local function stack(space)
  local whole, found, loose, last = nil, {}, {}, nil
  for _, w in ipairs(hl.get_windows()) do
    if w.mapped and not w.hidden and w.workspace and w.workspace.id == space.id then
      if (w.fullscreen or 0) > 0 then whole, last = w, w
      elseif w.floating and not w.pinned then
        last = w
        if w.allowed_over_fullscreen then found[#found + 1] = w end
      end
    end
  end
  for _, w in ipairs(whole and found or {}) do if not question(w, whole) then loose[#loose + 1] = w end end
  return whole, loose, whole ~= nil and last ~= nil and last.address == whole.address
end
local function order(list, mode)
  for i = 1, #list do
    local w = list[mode == "top" and i or #list + 1 - i]
    hl.dispatch(hl.dsp.window.alter_zorder({ mode = mode, window = "address:" .. w.address }))
  end
end
-- The bar takes a picture of the ones that leave, and it is the picture that draws back and fades; with no answer from it, they leave from here.
local leaving = {}
local function recede(address, pictured)
  if not leaving[address] then return end
  leaving[address] = nil
  local window, current = hl.get_window("address:" .. address), hl.get_active_window()
  if not window or not window.workspace then return end
  local whole, loose = stack(window.workspace)
  if not whole or whole.address ~= address then return end
  -- Called again in the meantime, one of them has the keyboard, and nothing leaves.
  for _, w in ipairs(loose) do if current and current.address == w.address then return end end
  if pictured then for _, w in ipairs(loose) do still(w, function() end) end end
  -- They stay right behind the maximized one, and not behind them all: with it put away, the one that was in front is still in front.
  local going, others = {}, {}
  for _, w in ipairs(loose) do going[w.address] = true end
  for _, w in ipairs(hl.get_windows()) do
    if w.mapped and not w.hidden and w.floating and not w.pinned and (w.fullscreen or 0) == 0 and not going[w.address] and w.workspace and w.workspace.id == window.workspace.id then others[#others + 1] = w end
  end
  order(loose, "bottom")
  order(others, "bottom")
end
local function come_forward(window)
  local space, m = window and window.workspace, window and window.monitor
  if not space or not m or (window.fullscreen or 0) == 0 then return end
  local whole, loose = stack(space)
  if not whole or whole.address ~= window.address or #loose == 0 or leaving[window.address] then return end
  local address, turn, boxes = window.address, {}, {}
  for i, w in ipairs(loose) do
    local b = skerry_windows.bar(w)
    boxes[i] = string.format("%d,%d,%d,%d", math.floor(w.at.x - m.x), math.floor(w.at.y - m.y - b), math.floor(w.size.x), math.floor(w.size.y + b))
  end
  leaving[address] = turn
  hl.dispatch(hl.dsp.event("skerry:recede:" .. address .. ":" .. table.concat(boxes, ";") .. ":" .. m.name))
  hl.timer(function() if leaving[address] == turn then recede(address) end end, { timeout = 260, type = "oneshot" })
end
-- Behind a maximized window it is not seen; on its way back it rises a little to its place while it fades in.
local function rise(window)
  if not window.floating or window.pinned or window.allowed_over_fullscreen or not window.workspace or not stack(window.workspace) then return false end
  local target, x, y = "address:" .. window.address, math.floor(window.at.x), math.floor(window.at.y)
  local function animate(value) hl.dispatch(hl.dsp.window.set_prop({ prop = "no_anim", value = value, window = target })) end
  animate("1")
  hl.dispatch(hl.dsp.window.move({ x = x, y = y + 16, window = target }))
  hl.timer(function()
    if not hl.get_window(target) then return end
    animate("unset")
    hl.dispatch(hl.dsp.focus({ window = target }))
    hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = target }))
    hl.dispatch(hl.dsp.window.move({ x = x, y = y, window = target }))
  end, { timeout = 24, type = "oneshot" })
  return true
end
-- The click gets here before Hyprland raises the window that was clicked. With the maximized one already at the top of the stack the
-- floating ones go up first, so a moment later it is only at the top if the click was on it, and not on a panel or on another window.
for _, button in ipairs({ "mouse:272", "mouse:273" }) do
  hl.bind(button, function()
    local m = hl.get_monitor_at_cursor()
    local space = m and (m.active_special_workspace or m.active_workspace)
    if not space then return end
    local whole, loose, on_top = stack(space)
    if not whole or #loose == 0 then return end
    if on_top then order(loose, "top") end
    local target = "address:" .. whole.address
    hl.timer(function()
      local w = hl.get_window(target)
      if not w or not w.workspace then return end
      local _, _, clicked = stack(w.workspace)
      if clicked then come_forward(w) end
    end, { timeout = 1, type = "oneshot" })
  end, { non_consuming = true, ignore_mods = true, description = "Bring the clicked window to the front" })
end
-- The title bar keeps its click for itself, so it does not get here, but it raises the window all the same. With the maximized window in
-- use and a floating one over it, the stack is looked at until that happens or the keyboard goes to another window.
-- Called by the keyboard or by a command it comes to the front too; only the pointer going over it changes nothing.
local watching
local CALLED = { [2] = true, [4] = true, [16] = true, [256] = true, [512] = true } -- a key, a command, the title bar and both ways of switching windows
local reason -- why the window in use got the keyboard: 1 is only the pointer being over it
hl.on("window.active", function(window, why)
  reason = why
  if watching then watching:set_enabled(false); watching = nil end
  if not window or (window.fullscreen or 0) == 0 or not window.workspace then return end
  local _, loose, on_top = stack(window.workspace)
  if #loose == 0 then return end
  if CALLED[why] then come_forward(window); return end
  if on_top then order(loose, "top") end
  local target, me = "address:" .. window.address, nil
  me = hl.timer(function()
    local w = hl.get_window(target)
    local _, over, clicked = nil, {}, false
    if w and w.active and (w.fullscreen or 0) > 0 and w.workspace then _, over, clicked = stack(w.workspace) end
    if clicked then come_forward(w) end
    if clicked or #over == 0 then me:set_enabled(false); if watching == me then watching = nil end end
  end, { timeout = 70, type = "repeat" })
  watching = me
end)

-- A program that calls its own minimized window would make Hyprland open the whole hidden workspace over the screen,
-- where minimizing has no effect. Here only that window comes back, to the workspace in front.
local calls, undone = {}, {} -- on their way to the screen, and the ones minimized again on that way
local minimize
local full = {} -- maximized when it was kept: the hidden workspace holds one maximized window at a time and undoes the others
-- A panel closing at that moment gives the keyboard back to the window under the pointer, or leaves it with nobody.
-- With the pointer still and no other request in between, the keyboard belongs to the window that was called.
local request
local function settle(target)
  local turn, start, remaining, me = {}, hl.get_cursor_pos(), 4, nil
  request = turn
  me = hl.timer(function()
    local w, owner, p = hl.get_window(target), hl.get_active_window(), hl.get_cursor_pos()
    remaining = remaining - 1
    if request ~= turn or not w or kept(w) or not w.workspace or not w.workspace.visible then me:set_enabled(false); return end
    local unmoved = start and p and math.abs(p.x - start.x) + math.abs(p.y - start.y) < 3
    if not w.active and (not owner or (unmoved and reason == 1)) then hl.dispatch(hl.dsp.focus({ window = target })) end
    if remaining == 0 then me:set_enabled(false) end
  end, { timeout = 130, type = "repeat" })
end

local function give_back(target)
  local space = hl.get_active_workspace()
  if not space or space.special then return end
  local window = hl.get_window(target)
  if not window then return end
  still(window, function() hl.dispatch(hl.dsp.window.move({ workspace = space.id > 0 and tostring(space.id) or "name:" .. space.name, follow = false, window = target })) end)
  local mode = full[window.address]
  full[window.address] = nil
  if mode and (window.fullscreen or 0) == 0 then hl.dispatch(hl.dsp.window.fullscreen({ mode = mode, action = "set", window = target })) end
  hl.dispatch(hl.dsp.focus({ window = target }))
  hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = target }))
  come_forward(hl.get_window(target))
  settle(target)
  if undone[window.address] then
    undone[window.address] = nil
    hl.timer(function() minimize(hl.get_window(target)) end, { timeout = 60, type = "oneshot" })
  end
end

-- The bar brings it back with the animation; without an answer, it comes back from here. Minimized again meanwhile, it stays.
local function call(window)
  local address, turn = window.address, {}
  undone[address] = nil
  local target = "address:" .. address
  calls[address] = turn
  hl.dispatch(hl.dsp.event("skerry:back:" .. address))
  hl.timer(function()
    if calls[address] ~= turn then return end
    calls[address] = nil
    if kept(hl.get_window(target)) then give_back(target) end
  end, { timeout = 900, type = "oneshot" })
end

-- Closes without an animation, so the other kept windows do not flash on the screen. The animation is the one in look.lua.
local function close()
  hl.animation({ leaf = "specialWorkspaceOut", enabled = false })
  hl.dispatch(hl.dsp.workspace.toggle_special("minimized"))
  hl.timer(function() hl.animation({ leaf = "specialWorkspaceOut", enabled = true, speed = 2, bezier = "away", style = "slidefadevert -20%" }) end, { timeout = 60, type = "oneshot" })
end

-- A kept window that asks for attention comes back.
hl.window_rule({ match = { workspace = KEPT }, focus_on_activate = false })
hl.on("window.urgent", function(window) if kept(window) then call(window) end end)

hl.on("workspace.special_active", function(space)
  if not space or space.name ~= KEPT then return end
  hl.timer(function()
    local own, open = hl.get_active_window(), hl.get_workspace(KEPT)
    if open and open.visible then close() end
    if kept(own) then call(own) end
  end, { timeout = 1, type = "oneshot" })
end)

-- This tag alone says which windows have no title bar: snapping, F3 and minimize all go by it.
-- Programs that draw their own frame have none, except browsers, which get the bar in buttons.lua.
local bars = hl.plugin.hyprbars
if type(bars) ~= "table" then hl.window_rule({ match = { class = ".*" }, tag = "+skerry-no-bar" })
elseif o and o.self_framed_apps then
  hl.window_rule({ match = { class = o.self_framed_apps }, tag = "+skerry-no-bar" })
  if bars.skerry and o.chromium_browsers then hl.window_rule({ match = { class = o.chromium_browsers }, tag = "-skerry-no-bar" }) end
end
hl.window_rule({ match = { class = "^WebcamOverlay-(small|medium|large)$" }, tag = "+skerry-no-bar" })
-- The windows of the islands have the three buttons inside, on their own glass.
local OURS = "^skerry-(settings|tasks|files|wallpapers)$"
hl.window_rule({ match = { class = OURS }, tag = "+skerry-no-bar" })
if type(hl.plugin.hyprbars) == "table" then hl.window_rule({ match = { class = OURS }, ["hyprbars:no_bar"] = true }) end
local function bar(window)
  if (window.fullscreen or 0) >= 2 then return 0 end
  for _, t in pairs(type(window.tags) == "table" and window.tags or { window.tags }) do
    local name = tostring(t):gsub("%*$", "")
    if name == "skerry-no-bar" or name == "pip" then return 0 end
  end
  return 30
end

-- With the window in use minimized, the keyboard goes to the one left in front, and not to the last one used, which may be covered.
local function first_one(space)
  local found
  for _, w in ipairs(hl.get_windows()) do if w.mapped and not w.hidden and not w.pinned and w.workspace and w.workspace.id == space.id then found = w end end
  return found
end
local function in_front(window) local w = window.workspace and first_one(window.workspace); return w ~= nil and w.address == window.address end
local function next_one(space)
  local w = first_one(space)
  if not w then return end
  hl.dispatch(hl.dsp.focus({ window = "address:" .. w.address }))
  settle("address:" .. w.address)
end
local function hide(window)
  if kept(window) then return end
  -- Being in front counts too: the pointer gives the keyboard to each window it crosses on its way to the dock.
  local in_use = window.active or in_front(window)
  calls[window.address] = nil
  full[window.address] = ({ "maximized", "fullscreen", "fullscreen" })[window.fullscreen or 0]
  local from = window.workspace
  still(window, function(target) hl.dispatch(hl.dsp.window.move({ workspace = KEPT, follow = false, window = target })) end)
  if in_use and from then next_one(from) end
  -- A special workspace left empty does not stay open over the screen.
  if from and from.special then
    local name = from.name
    hl.timer(function()
      local space = hl.get_workspace(name)
      if space and space.visible and space.is_empty then hl.dispatch(hl.dsp.workspace.toggle_special((name:gsub("^special:", "")))) end
    end, { timeout = 30, type = "oneshot" })
  end
end

-- The bar draws the window going into its icon and puts it away; if it does not answer, that happens here.
function minimize(window)
  if not window or not window.monitor then return end
  if kept(window) then
    local open = hl.get_workspace(KEPT)
    if open and open.visible then close() end
    if calls[window.address] then undone[window.address] = true end
    return
  end
  local target, b, m = "address:" .. window.address, bar(window), window.monitor
  hl.dispatch(hl.dsp.event(string.format("skerry:minimize:%s:%d:%d:%d:%d:%s", window.address, math.floor(window.at.x - m.x), math.floor(window.at.y - m.y - b), math.floor(window.size.x), math.floor(window.size.y + b), m.name)))
  hl.timer(function() local w = hl.get_window(target); if w then hide(w) end end, { timeout = 700, type = "oneshot" })
end

local function bring(window)
  if not window then return end
  local target = "address:" .. window.address
  if kept(window) then call(window); return end
  if rise(window) then return end
  hl.dispatch(hl.dsp.focus({ window = target }))
  hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = target }))
  come_forward(hl.get_window(target))
  settle(target)
end

-- In view on that screen, with less than a third of it under the windows above.
local function in_view(window, screen)
  local m, space = window.monitor, window.workspace
  if not m or not space or not space.visible or (m.name ~= screen and not window.active) then return false end
  local passed = false
  for _, w in ipairs(hl.get_windows()) do
    if w.address == window.address then passed = true
    elseif passed and w.mapped and not w.hidden and w.workspace and w.workspace.id == space.id then
      local x = math.min(w.at.x + w.size.x, window.at.x + window.size.x) - math.max(w.at.x, window.at.x)
      local y = math.min(w.at.y + w.size.y, window.at.y + window.size.y) - math.max(w.at.y, window.at.y) + 30
      if x > 0 and y > 30 and x * y > window.size.x * window.size.y / 3 then return false end
    end
  end
  return passed
end

-- When a window closes, its picture shows the part of the bar that the corners hide; without corners there is no such part. The windows
-- that draw their own buttons have no such bar and leave round.
hl.window_rule({ match = { tag = "skerry-leaving" }, rounding = 0 })
hl.on("window.close", function(window) if window and bar(window) > 0 then hl.dispatch(hl.dsp.window.tag({ tag = "+skerry-leaving", window = window })) end end)

-- For the bar and for the `skerry` command: hyprctl dispatch 'skerry_windows.minimize("0x…")'.
local function ready() return hl.dsp.no_op() end
-- The veil of a wallpaper change stays above any background, even one that is born after it.
hl.layer_rule({ match = { namespace = "^skerry-veil$" }, order = -10, no_anim = true })
-- The layer of notifications is as tall as the screen and mostly empty. The bar turns its blur off until one arrives.
local quiet = hl.layer_rule({ match = { namespace = "^omarchy-notifications$" }, blur = false, enabled = false })
local fine, paper = pcall(dofile, os.getenv("HOME") .. "/.config/omarchy/skerry/paper.lua")
if not fine then paper = nil end
skerry_windows = {
  still = still,
  bar = bar,
  minimize = function(e) minimize(which(e)); return ready() end,
  hide = function(e) local w = which(e); if w then hide(w) end; return ready() end,
  recede = function(e) recede(tostring(e), true); return ready() end,
  give_back = function(e) local w = which(e); if w then give_back("address:" .. w.address) end; return ready() end,
  bring = function(e) bring(which(e)); return ready() end,
  notices = function(yes) pcall(function() quiet:set_enabled(not yes) end); return ready() end,
  paper = function() if paper then paper() end; return ready() end,
  icon = function(e, screen) local w = which(e); if w then if in_view(w, screen) then minimize(w) else bring(w) end end; return ready() end,
}

dofile(os.getenv("HOME") .. "/.config/omarchy/skerry/snap.lua")

-- Omarchy only tiles the windows it floated itself. The ones that opened floating, ours, and the ones that snapping floated go along;
-- dialogs, pinned windows and the ones somebody floated on purpose still stay out.
local arrange = o and o.workspace_mode
if arrange then
  o.workspace_mode = function(spec)
    if spec.workspace and spec.mode ~= "floating" then
      pcall(function()
        for _, w in ipairs(hl.get_workspace_windows(tostring(spec.workspace))) do
          local ours = o.has_tag(w, "skerry-loose") or o.has_tag(w, "omarchy-mode-opened") or tostring(w.class or ""):find("^skerry%-")
          if w.floating and not w.pinned and ours then hl.dispatch(hl.dsp.window.tag({ tag = "+omarchy-mode-floated", window = w })) end
          if ours then hl.dispatch(hl.dsp.window.tag({ tag = "-skerry-loose", window = w })) end
        end
      end)
    end
    return arrange(spec)
  end
end

-- Colours of the screens count at once. They and the performance level are worked out again when a screen comes or goes.
pcall(dofile, os.getenv("HOME") .. "/.config/omarchy/skerry/colors.lua")
local function again() hl.dispatch(hl.dsp.exec_cmd(os.getenv("HOME") .. "/.local/bin/skerry level")) end
hl.on("monitor.added", again)
-- A new screen makes the player start over; checks that the graphics card still reads the video.
local turn = 0
hl.on("monitor.added", function() turn = turn + 1; local mine = turn; hl.timer(function() if mine == turn then hl.dispatch(hl.dsp.exec_cmd(os.getenv("HOME") .. "/.local/bin/skerry paper alive")) end end, { timeout = 6000, type = "oneshot" }) end)
hl.on("monitor.removed", again)

-- A screen that leaves or comes back marks the hidden workspace as shown, and with a maximized window among the kept ones
-- Hyprland goes on drawing the floating ones. Left empty the workspace goes away, and the one that takes its place is hidden.
local function renew()
  local space = hl.get_workspace(KEPT)
  if not space or space.visible then return end
  local all = {}
  for _, w in ipairs(hl.get_windows()) do if kept(w) then all[#all + 1] = w end end
  for _, name in ipairs({ KEPT .. "-moving", KEPT }) do
    for _, w in ipairs(all) do still(w, function(target) hl.dispatch(hl.dsp.window.move({ workspace = name, follow = false, window = target })) end) end
  end
end
local moves = 0
local function moved()
  moves = moves + 1
  local mine = moves
  hl.timer(function() if mine == moves then renew() end end, { timeout = 250, type = "oneshot" })
end
for _, e in ipairs({ "monitor.added", "monitor.removed", "workspace.move_to_monitor" }) do hl.on(e, moved) end
moved()
hl.timer(again, { timeout = 1500, type = "oneshot" })
