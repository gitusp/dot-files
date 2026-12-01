-- Move the current window to another tab, one tab per key. The window leaves its tab when the mode ends.
local submode = require("config.submode")

local offsets = { ["<D-{>"] = -1, ["<D-}>"] = 1 }

local function tab_move_mode(first_offset)
  if vim.api.nvim_win_get_config(0).relative ~= "" or #vim.api.nvim_list_tabpages() == 1 then return end
  local origin = vim.api.nvim_get_current_win()
  local buf = vim.api.nvim_win_get_buf(origin)
  local view = vim.fn.winsaveview()
  local visit

  local function step(offset)
    if visit then
      vim.api.nvim_win_hide(visit.win)
      vim.cmd(visit.sizes)
      vim.api.nvim_set_current_win(visit.back)
      visit = nil
    end
    local tabs = vim.api.nvim_list_tabpages()
    local target = tabs[(vim.fn.tabpagenr() - 1 + offset) % #tabs + 1]
    vim.api.nvim_set_current_tabpage(target)
    if target == vim.api.nvim_win_get_tabpage(origin) then
      vim.api.nvim_set_current_win(origin)
      return
    end
    visit = { back = vim.api.nvim_get_current_win(), sizes = vim.fn.winrestcmd() }
    visit.win = vim.api.nvim_open_win(buf, true, { win = -1, split = "right" })
    vim.fn.winrestview(view)
  end

  local keys = {}
  for lhs, offset in pairs(offsets) do
    keys[lhs] = function() step(offset) end
  end
  step(first_offset)
  submode("MOVE", keys)
  if visit then vim.api.nvim_win_hide(origin) end
end

for lhs, offset in pairs(offsets) do
  vim.keymap.set("n", "<C-w>" .. lhs, function() tab_move_mode(offset) end, { desc = "Move window to tab" })
end
