-- Everything Skerry adds to Hyprland, in order. One marked line at the end of hyprland.lua loads this file.
-- A piece that was not installed is simply not here, and one that fails does not take the others along.
local dir = os.getenv("HOME") .. "/.config/omarchy/skerry/"

local function read(path)
  local f = io.open(path)
  if not f then return nil end
  local text = f:read("a")
  f:close()
  return text
end
local function load(name)
  if not read(dir .. name) then return end
  local fine, why = pcall(dofile, dir .. name)
  if not fine then print("skerry: " .. name .. ": " .. tostring(why)) end
end

-- Zensphere OS brings the cover of its boot screen, in a folder that goes before the one of Omarchy.
local ours = "/usr/lib/zensphere-os/bin"
if read(ours .. "/omarchy-launch-shell") then
  local theirs = (os.getenv("OMARCHY_PATH") or "/usr/share/omarchy") .. "/bin"
  local path = { ours, theirs }
  for folder in (os.getenv("PATH") or "/usr/local/bin:/usr/bin"):gmatch("[^:]+") do
    if folder ~= ours and folder ~= theirs then table.insert(path, folder) end
  end
  hl.env("PATH", table.concat(path, ":"))
end

load("look.lua")
-- The bar is on when it has a place in the layout. The other plugins have longer names, so the quotes matter.
if (read(os.getenv("HOME") .. "/.config/omarchy/shell.json") or ""):find('"io.github.gabrielandre-math.skerry"', 1, true) then
  load("layers.lua")
  load("keys.lua")
  load("windows.lua")
  load("bindings.lua")
end
-- Last, because Omarchy's own glass sets the blur again.
load("border.lua")
