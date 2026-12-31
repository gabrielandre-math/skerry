-- Title bar like the Mac's: close, minimize and maximize as red, yellow and green dots on the left,
-- with their symbols only under the pointer. Minimize goes to `skerry minimize`, because Omarchy's
-- own asks its dock, which is off with the islands on.
-- Loaded by hypr/hyprland.lua before Omarchy's defaults, because they are what adds the buttons.
local BUTTONS = {
  { shape = "close", color = "rgba(ff5f57ff)" },
  { shape = "minimize", color = "rgba(febc2eff)", action = os.getenv("HOME") .. "/.local/bin/skerry minimize %WINDOW%" },
  { shape = "maximize", color = "rgba(28c840ff)" },
}

local function mine()
  local bars = hl.plugin.hyprbars
  if type(bars) ~= "table" or bars.skerry then return end
  local add = bars.add_button
  local given = {}
  bars.skerry = true
  bars.add_button = function(button)
    given[button.shape or ""] = button
    -- Omarchy adds minimize last; from there on the order and the look are ours.
    if button.shape ~= "minimize" then return end
    for _, b in ipairs(BUTTONS) do
      local from = given[b.shape]
      if from then
        add({ bg_color = b.color, fg_color = "rgba(000000a6)", size = 13, icon = from.icon, shape = b.shape, action = b.action or from.action })
      end
    end
    hl.config({ plugin = { hyprbars = {
      -- With no tag to look for, windows arranged side by side get the bar too.
      workspace_tag = "",
      bar_buttons_alignment = "left",
      bar_padding = 12,
      bar_button_padding = 8,
      button_rounding = -1,
      icon_on_hover = true,
      inactive_button_color = "rgba(8f95a499)",
      bar_app_icon = false,
      bar_title_enabled = true,
      bar_text_align = "center",
      bar_text_font = "Inter",
    } } })
    -- Browsers that draw their own frame have no buttons in it here, so they get the bar as well.
    if o and o.chromium_browsers then hl.window_rule({ match = { class = o.chromium_browsers }, ["hyprbars:no_bar"] = false }) end
  end
end

local load = hl.plugin.load
hl.plugin.load = function(...)
  local result = load(...)
  mine()
  return result
end
mine()
