-- How Hyprland treats the layers and the windows of Skerry. Loaded by start.lua while the bar is on.
-- windows.lua closes the hidden workspace with this curve, with or without look.lua.
hl.curve("away", { type = "bezier", points = { { 0.4, 0 }, { 0.9, 0.5 } } })

-- The panels run their own springs, so the layers have no animation.
local function layer(name, rule)
  rule.match, rule.no_anim = { namespace = "^" .. name .. "$" }, true
  rule.animation = rule.animation or "none"
  hl.layer_rule(rule)
end
layer("skerry", { blur = true, xray = false, ignore_alpha = 0.16 })
-- The gadgets on the wallpaper.
layer("skerry-desk", { blur = true, xray = false, ignore_alpha = 0.16, order = -2 })
-- The files of the desktop cover the whole screen, under the gadgets, which keep their clicks. Both stay over the clear layer
-- that Omarchy puts on a moving wallpaper to take the double click.
layer("skerry-files", { blur = false, order = -1 })
layer("skerry-flight", {})
-- The window that the dock shows whole, under the islands.
layer("skerry-glance", { blur = false, order = 10 })
layer("skerry-shade", { blur = false })
-- The bars of the sound lie over the glass of the pill that holds them.
layer("skerry-beat", { blur = false, order = -2 })
-- The information group. The dock reserves its edge first (order), so it keeps the full width.
layer("skerry-side", { blur = true, xray = false, ignore_alpha = 0.16, order = -1 })
-- The glass here is thinner than the 30% that Omarchy's own glass bar expects.
hl.layer_rule({ match = { namespace = "^omarchy-bar$" }, blur = true, xray = false, ignore_alpha = 0.16 })
-- The volume pill comes out of the information group by itself.
layer("omarchy-osd", { blur = true, xray = false, ignore_alpha = 0.16 })
-- The notices fade while they are pulled away: the glass stays behind them until the end.
hl.layer_rule({ match = { namespace = "^omarchy-notifications$" }, ignore_alpha = 0.16 })
-- The overview of the day covers the screen and blurs the wallpaper by itself.
layer("skerry-day", { blur = false })

-- The windows bring their own glass.
o.window("^skerry-.*$", { opacity = "1.0 override 1.0 override" })
o.window("^skerry-(tasks|settings)$", { float = true, center = true, size = "980 660" })
