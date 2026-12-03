require("config.lazy")
require("config.commands")
require("config.autocmds")
require("config.resize_mode")
require("config.tab_move_mode")
require("config.agent")
require("config.yank_ref")

--
-- Base Configuration
--
vim.o.mouse = ""

vim.o.ignorecase = true
vim.o.smartcase = true
vim.o.wildignorecase = true

vim.o.splitbelow = true
vim.o.splitright = true
vim.o.splitkeep = "screen"

vim.o.tabstop = 2
vim.o.shiftwidth = 2
vim.o.expandtab = true

vim.o.shortmess = vim.o.shortmess .. 'I'
vim.o.signcolumn = "yes"
vim.opt.diffopt:append('iwhite,algorithm:histogram,linematch:60,inline:word,vertical')

vim.o.undofile = true

-- Experimental: new messages/cmdline UI (Neovim 0.12+)
require('vim._core.ui2').enable({})

--
-- Appearance
--
-- GUI only. Matches WezTerm's 14x32 px cells: PlemolJP Console NF Medium 12pt, cell_width 1.05, line_height 1.1.
vim.o.guifont = "PlemolJP Console NF Medium:h12:w7"
vim.o.linespace = 2

vim.diagnostic.config({
  signs = {
    text = {
      [vim.diagnostic.severity.ERROR] = "",
      [vim.diagnostic.severity.WARN] = "",
      [vim.diagnostic.severity.INFO] = "",
      [vim.diagnostic.severity.HINT] = "",
    },
  },
  jump = {
    on_jump = function(_, bufnr)
      vim.diagnostic.open_float({ bufnr = bufnr, scope = "cursor", focus = false })
    end,
  },
})

--
-- Keymaps
--
-- Single key mappings
vim.keymap.set("n", "Q", "@q")
vim.keymap.set({"n", "x"}, "Y", '"+y')
vim.keymap.set("n", "-", "<CMD>Oil<CR>", { desc = "Open parent directory" })
vim.keymap.set({"n", "x"}, "_", "@:", { desc = "Repeat last command" })

-- Single key mappings with leader
local function toggle_git_status()
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local buf = vim.api.nvim_win_get_buf(win)
    if vim.bo[buf].filetype == "fugitive" then
      vim.api.nvim_win_close(win, false)
      return
    end
  end

  vim.cmd("vert G")
end

vim.keymap.set("n", "<leader>s", function() require('fzf-lua').lsp_document_symbols() end, { desc = "FZF document symbols" })
vim.keymap.set("n", "<leader>q", function() require("quicker").toggle() end, { desc = "Toggle quickfix" })
vim.keymap.set("n", "<leader>l", function() require("quicker").toggle({ loclist = true }) end, { desc = "Toggle loclist" })
vim.keymap.set("n", "<leader>g", toggle_git_status, { desc = "Toggle git status" })
vim.keymap.set("n", "<leader>r", "<cmd>OverseerRun<cr>", { desc = "Run task" })
vim.keymap.set("n", "<leader>:", function() require('fzf-lua').commands() end, { desc = 'FZF commands' })
vim.keymap.set("n", "<leader>?", function() require('fzf-lua').keymaps({ query = "<Space>" }) end, { desc = "FZF leader key mappings" })
vim.keymap.set("n", "<localleader>?", function() require('fzf-lua').keymaps({ query = "\\" }) end, { desc = "FZF localleader key mappings" })

-- Fzf shortcuts
vim.keymap.set('n', '<leader>f', '<cmd>FzfFiles<cr>', { desc = 'FZF files' })
vim.keymap.set("n", "<leader>/", '<cmd>FzfGrepCurbuf<cr>', { desc = "FZF grep current buffer" })
vim.keymap.set("n", "<leader>h", '<cmd>FzfMru<cr>', { desc = "FZF MRU history" })

-- Windows
local function vnew() vim.cmd((vim.v.count > 0 and vim.v.count or "") .. "vnew") end
vim.keymap.set("n", "<C-w>n", vnew, { desc = "Open new window to the right" })
vim.keymap.set("n", "<C-w><C-n>", vnew, { desc = "Open new window to the right" })

-- Terminals keep Cmd for themselves, so these only fire from a GUI client.
local gui_modes = { "n", "i", "t" }
vim.keymap.set(gui_modes, "<D-n>", "<cmd>vnew<cr>", { desc = "Open new window to the right" })
vim.keymap.set(gui_modes, "<D-N>", "<cmd>new<cr>", { desc = "Open new window below" })
vim.keymap.set(gui_modes, "<D-t>", "<cmd>tabnew<cr>", { desc = "Open new tab" })
vim.keymap.set(gui_modes, "<D-}>", "<cmd>tabnext<cr>", { desc = "Next tab" })
vim.keymap.set(gui_modes, "<D-{>", "<cmd>tabprevious<cr>", { desc = "Previous tab" })
for n = 1, 8 do
  vim.keymap.set(gui_modes, "<D-" .. n .. ">", function()
    if n <= #vim.api.nvim_list_tabpages() then vim.cmd.tabnext(n) end
  end, { desc = "Go to tab " .. n })
end
vim.keymap.set(gui_modes, "<D-9>", "<cmd>tablast<cr>", { desc = "Go to last tab" })
vim.keymap.set(gui_modes, "<D-w>", "<cmd>quit<cr>", { desc = "Quit window" })
vim.keymap.set({ "n", "i", "v" }, "<D-s>", "<cmd>write<cr>", { desc = "Save current buffer" })
-- nvim_paste goes through vim.paste, as a terminal's bracketed paste does.
vim.keymap.set({ "n", "v", "i", "c", "t" }, "<D-v>", function()
  vim.api.nvim_paste(vim.fn.getreg("+"), true, -1)
end, { desc = "Paste from clipboard" })

-- Terminal
vim.keymap.set('t', '<C-\\>', '<C-\\><C-n>')
vim.keymap.set('n', '<C-.>', '<cmd>term<cr>i', { desc = 'Open terminal in current window' })

