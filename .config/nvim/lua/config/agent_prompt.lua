-- Parent side of bin/parent-nvim-gedit. Opens the file below the agent terminal where
-- Ctrl-G was pressed, and releases the waiting `child` channel once the buffer is wiped.
local M = {}

function M.open(path, child)
  local term = vim.api.nvim_get_current_buf()
  local height = math.max(1, math.min(6, math.floor(vim.api.nvim_win_get_height(0) / 3)))
  vim.cmd.split({
    path,
    range = { height },
    mods = { split = "belowright", noswapfile = true },
    magic = { file = false },
  })
  local buf = vim.api.nvim_get_current_buf()
  vim.bo[buf].bufhidden = "wipe"
  -- Each prompt has a fresh name, so an undo file would be left behind for every one.
  vim.bo[buf].undofile = false
  -- Set after :split so it replaces markdown-list's checkbox toggle on a *.md prompt.
  vim.keymap.set("n", "<CR>", "ZZ", { buffer = buf, desc = "Save prompt and return to agent" })

  vim.api.nvim_create_autocmd("BufWipeout", {
    buf = buf,
    once = true,
    callback = function()
      local focused = vim.api.nvim_get_current_buf() == buf
      pcall(vim.fn.chanclose, child)
      vim.schedule(function()
        local win = vim.fn.bufwinid(term)
        if focused and win ~= -1 then
          vim.api.nvim_set_current_win(win)
          vim.cmd.startinsert()
        end
      end)
    end,
  })
end

return M
