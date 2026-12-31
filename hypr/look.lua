-- Corners, shadow, glass and motion of the windows. Take a line out, or change a number, and reload Hyprland.
hl.config({
  decoration = {
    rounding = 20,
    -- A continuous corner, like the panels of the bar.
    rounding_power = 2.8,
    dim_inactive = true,
    dim_strength = 0.1,
    -- Wide and falling down. The window in use floats higher.
    shadow = { enabled = true, range = 42, render_power = 3, offset = { 0, 12 }, color = "rgba(00000073)", color_inactive = "rgba(00000040)" },
    -- Floating windows blur only the wallpaper (xray), so a terminal over a white page stays readable.
    blur = { enabled = true, size = 8, passes = 3, new_optimizations = true, ignore_opacity = true, xray = true, contrast = 1.0, brightness = 0.85, vibrancy = 0.5, vibrancy_darkness = 0.5 },
  },
  group = { groupbar = { gradient_rounding = 20 } },
})

-- Springs keep their momentum when a move is interrupted by the next one. "glide" settles without passing the target,
-- "arrive" passes it slightly and "swing" a little more.
hl.curve("glide", { type = "spring", mass = 1, stiffness = 520, damping = 43 })
hl.curve("arrive", { type = "spring", mass = 1, stiffness = 520, damping = 36 })
hl.curve("swing", { type = "spring", mass = 1, stiffness = 430, damping = 27 })
hl.curve("away", { type = "bezier", points = { { 0.4, 0 }, { 0.9, 0.5 } } })
hl.curve("settle", { type = "bezier", points = { { 0.23, 1 }, { 0.32, 1 } } })

for leaf, a in pairs({
  windowsIn = { speed = 4.5, spring = "arrive", style = "popin 80%" },
  windowsOut = { speed = 1.7, bezier = "away", style = "popin 84%" },
  windowsMove = { speed = 4, spring = "glide", style = "slide" },
  fadeIn = { speed = 1.8, bezier = "settle" },
  fadeOut = { speed = 1.6, bezier = "away" },
  fadeSwitch = { speed = 2.6, bezier = "settle" },
  fadeDim = { speed = 3.5, bezier = "settle" },
  fadeShadow = { speed = 3.5, bezier = "settle" },
  fadePopupsIn = { speed = 1.3, bezier = "settle" },
  fadePopupsOut = { speed = 1.1, bezier = "away" },
  workspaces = { speed = 4, spring = "glide", style = "slidefade 20%" },
  specialWorkspaceIn = { speed = 4, spring = "arrive", style = "slidefadevert -20%" },
  specialWorkspaceOut = { speed = 2, bezier = "away", style = "slidefadevert -20%" },
  border = { speed = 6, bezier = "settle" },
  borderangle = { speed = 60, bezier = "linear", style = "loop" },
  layersIn = { speed = 4, spring = "swing", style = "popin 94%" },
  layersOut = { speed = 1.5, bezier = "away", style = "popin 96%" },
  fadeLayersIn = { speed = 1.7, bezier = "settle" },
  fadeLayersOut = { speed = 1.4, bezier = "away" },
}) do
  a.leaf, a.enabled = leaf, true
  hl.animation(a)
end

-- Frosted glass behind Omarchy's own cards. ignore_alpha sits above the shade behind a menu: only the card is blurred.
hl.layer_rule({
  match = { namespace = "^omarchy-(menu|dock-apps|emojis|clipboard|keyboard-panel|notifications|osd|polkit|reminders|network-qr)$" },
  blur = true, xray = false, ignore_alpha = 0.45,
})
-- Omarchy keeps its overlays still. These come and go like the panels of the bar.
hl.layer_rule({ match = { namespace = "^omarchy-(menu|clipboard|emojis|reminders|network-qr|dock-apps|polkit)$" }, no_anim = false, animation = "popin 96%" })
hl.layer_rule({ match = { namespace = "^omarchy-image-selector$" }, no_anim = false, animation = "fade" })
