vim.env.RIPGREP_CONFIG_PATH = vim.fn.stdpath("config") .. "/ripgreprc"
require("mini.pick").setup({
  mappings = {
    scroll_left = "",
    -- Re-feed as <BS> so the built-in delete_char runs and keeps the caret position
    delete_char_ctrl_h = {
      char = "<C-h>",
      func = function() vim.api.nvim_feedkeys(vim.keycode("<BS>"), "n", false) end,
    },
  },
})

function _G.pick_grep_opfunc(type)
  local mode = ({ char = "v", line = "V", block = "\22" })[type]
  local text = vim.trim(table.concat(vim.fn.getregion(vim.fn.getpos("'["), vim.fn.getpos("']"), { type = mode }), "\n"))
  MiniPick.builtin.grep({ pattern = "\\b" .. vim.fn.escape(text, [[\^$.*+?()[]{}|]]) .. "\\b" })
end

local function grep_operator(motion)
  return function()
    vim.o.operatorfunc = "v:lua.pick_grep_opfunc"
    return "g@" .. motion
  end
end

vim.keymap.set("n", "<C-p>", function() MiniPick.builtin.files() end, { desc = "Pick files" })
vim.keymap.set("n", "<Space>", function() require("mini.extra").pickers.commands() end, { desc = "Pick commands" })
vim.keymap.set("n", "s", grep_operator(""), { expr = true, desc = "Grep word (operator)" })
vim.keymap.set("n", "ss", grep_operator("_"), { expr = true, desc = "Grep word (line)" })
vim.api.nvim_create_user_command("Rg", function() MiniPick.builtin.grep({ pattern = "" }) end, { desc = "Grep project" })
vim.keymap.set("x", "s", function()
  local lines = vim.fn.getregion(vim.fn.getpos("v"), vim.fn.getpos("."), { type = vim.fn.mode() })
  MiniPick.builtin.grep({ pattern = table.concat(lines, "\n"), method = "plain" })
end, { desc = "Grep selection" })
