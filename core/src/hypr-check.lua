-- Loads the person's own configuration with everything that acts on the session left out, so only mistakes come up.
local keep = {}
for n in ("animation bind config curve define_submap device dsp env gesture layer_rule layout monitor permission unbind version window_rule workspace_rule"):gmatch("%S+") do keep[n] = true end
local quiet
quiet = setmetatable({}, { __index = function() return quiet end, __call = function() return quiet end })
for k in pairs(hl) do
  if not keep[k] then pcall(function() hl[k] = k:match("^get_.*s$") and function() return {} end or quiet end) end
end
dofile(os.getenv("HOME") .. "/.config/hypr/hyprland.lua")
