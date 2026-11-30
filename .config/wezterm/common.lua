local wezterm = require 'wezterm'
local act = wezterm.action

local M = {}

function M.decorate(config)
  config.window_decorations = 'RESIZE'
  config.hide_tab_bar_if_only_one_tab = true
  config.font = wezterm.font('PlemolJP Console NF', { weight = 'Medium' })
  config.font_size = 12.0
  config.line_height = 1.1
  config.cell_width = 1.05
  config.macos_forward_to_ime_modifier_mask = "SHIFT|CTRL"

  config.keys = {
    { key = "q", mods = "CTRL", action = act.SendKey({ key = "q", mods = "CTRL" }) },
    { key = "w", mods = "SUPER", action = act.CloseCurrentPane({ confirm = true }) },
  }
end

return M
