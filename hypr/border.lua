-- Window border and glass, after the theme in use. Read by start.lua and by `skerry accent`.
local home = os.getenv("HOME")

local function read(path)
  local f = io.open(path)
  if not f then return "" end
  local text = f:read("a")
  f:close()
  return text
end

local colors = read(home .. "/.local/state/omarchy/current/theme/colors.toml")
local function pick(key) return colors:match("\n%s*" .. key .. '%s*=%s*"#(%x%x%x%x%x%x)"') end

local pale = colors:match('mode%s*=%s*"light"') ~= nil

-- One hairline of plain light, as on the glass: brighter on the corner that faces the light and on the one across
-- from it. The accent stays out of it; the window in front is told by its shadow and its buttons.
local lit = pale and "000000" or "ffffff"
local active = { colors = { "rgba(" .. lit .. (pale and "30" or "70") .. ")", "rgba(" .. lit .. (pale and "18" or "26") .. ")", "rgba(" .. lit .. (pale and "28" or "4c") .. ")" }, angle = 60 }
local idle = "rgba(" .. lit .. (pale and "18" or "1e") .. ")"

hl.config({
  general = { border_size = 1, col = { active_border = active, inactive_border = idle } },
  group = { col = { border_active = active, border_inactive = idle } },
})

-- Title bar and window as one piece: solid on programs that are solid, glass on those that are glass.
local back = pick("background") or "101218"
local function deeper(hex, k)
  return (hex:gsub("%x%x", function(v) return string.format("%02x", math.floor(tonumber(v, 16) * k + 0.5)) end))
end
if type(hl.plugin.hyprbars) == "table" then
  local function bar(class, color) hl.window_rule({ match = { class = class }, ["hyprbars:bar_color"] = "rgba(" .. color .. ")" }) end
  hl.config({ plugin = { hyprbars = { bar_color = "rgba(" .. back .. "ff)", bar_blur = true } } })
  bar("^skerry-.*$", back .. (pale and "d9" or "cc"))
  -- The strip of tabs is a step darker than the theme.
  if not pale then bar("^(chromium|google-chrome|brave|microsoft-edge|chrome-|msedge-).*$", deeper(back, 0.9) .. "ff") end
end

-- The level in use (`skerry level`). Below the full one the light along the border stands still, for it alone keeps the
-- graphics card drawing every frame, and the glass takes fewer passes.
local level = read(home .. "/.local/state/skerry/level"):match("%a+") or "full"
local passes, size = 3, 6
if level == "light" then passes, size = 2, 8 elseif level == "low" then passes, size = 1, 8 end
if level ~= "full" then hl.animation({ leaf = "borderangle", enabled = false }) end

-- Strong enough to read over anything; brighter than Omarchy's own, so the glass keeps the light of the wallpaper.
hl.config({ decoration = { blur = { size = size, passes = passes, contrast = 1.0, noise = 0.012, brightness = 1.0, vibrancy = 0.5, vibrancy_darkness = 0.2 } } })
-- Darker than the wallpaper keeps light text readable; under dark text it only makes the glass gray.
if pale then
  hl.config({ decoration = { blur = { brightness = 1.08, vibrancy = 0.35, vibrancy_darkness = 0.0 } } })
end
