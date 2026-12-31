-- Colours worked out on the graphics card for the panel of each screen. The program is written by `skerry colors`.
local dir = os.getenv("HOME") .. "/.cache/skerry/colors/"
local f = io.open(dir .. "now")
local file = f and f:read("l") or ""
if f then f:close() end
local g = file ~= "" and io.open(file)
if g then g:close() else file = "" end
hl.config({
  decoration = { screen_shader = file },
  -- The glass is added up in floating point: no steps in the blur.
  render = { use_fp16 = file ~= "" and 1 or 2 },
})
