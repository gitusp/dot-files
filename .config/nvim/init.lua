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
vim.o.mouse = "a"

vim.o.ignorecase = true
vim.o.smartcase = true
vim.o.wildignorecase = true
vim.o.wildmode = "full:lastused"
vim.opt.wildoptions:append("fuzzy")

vim.o.splitbelow = true
vim.o.splitright = true
vim.o.splitkeep = "screen"
vim.o.tabclose = "left"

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
-- At 12pt the GUI matches WezTerm's 14x32 px cells.
local base_font_size = 12
local font_size
local function set_gui_font(size)
  font_size = math.max(1, math.min(500, size))
  local scale = font_size / base_font_size
  vim.o.guifont = ("PlemolJP Console NF Medium:h%d:w%g"):format(font_size, math.max(1, 7 * scale))
  vim.o.linespace = math.floor(2 * scale + 0.5)
end
set_gui_font(base_font_size)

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
vim.keymap.set({"n", "x"}, "Y", '"+y')
vim.keymap.set("n", "-", "<CMD>Oil<CR>", { desc = "Open parent directory" })

-- Windows
local function vnew() vim.cmd((vim.v.count > 0 and vim.v.count or "") .. "vnew") end
vim.keymap.set("n", "<C-w>n", vnew, { desc = "Open new window to the right" })
vim.keymap.set("n", "<C-w><C-n>", vnew, { desc = "Open new window to the right" })

-- Terminals keep Cmd for themselves, so these only fire from a GUI client.
local gui_modes = { "n", "v", "i", "c", "t" }
vim.keymap.set(gui_modes, "<D-->", function() set_gui_font(font_size - 1) end, { desc = "Zoom out" })
-- Cmd+= is the unshifted key; Cmd++ also arrives when Shift is held.
for _, lhs in ipairs({ "<D-=>", "<D-+>" }) do
  vim.keymap.set(gui_modes, lhs, function() set_gui_font(font_size + 1) end, { desc = "Zoom in" })
end
vim.keymap.set(gui_modes, "<D-0>", function() set_gui_font(base_font_size) end, { desc = "Reset zoom" })
-- Cmd keys that open, close or go to a window or tab, or move a window, end Insert, Visual and Cmdline mode first, as
-- reaching <C-w> would. Terminal mode stays when the window moves. Nvim ends it when the window is left, and
-- autocmds.lua resumes it when the window is entered again.
local function map_window_key(lhs, rhs, desc)
  vim.keymap.set({ "n", "t" }, lhs, rhs, { desc = desc })
  vim.keymap.set({ "v", "i", "c" }, lhs, "<C-\\><C-n>" .. rhs, { desc = desc })
end
map_window_key("<D-n>", "<cmd>vnew<cr>", "Open new window to the right")
map_window_key("<D-N>", "<cmd>new<cr>", "Open new window below")
local window_keys = {
  h = "Go to window left", j = "Go to window below", k = "Go to window above", l = "Go to window right",
  H = "Move window to far left", J = "Move window to very bottom", K = "Move window to very top",
  L = "Move window to far right",
}
for key, desc in pairs(window_keys) do
  map_window_key("<D-" .. key .. ">", "<cmd>wincmd " .. key .. "<cr>", desc)
end
map_window_key("<D-t>", "<cmd>tabnew<cr>", "Open new tab")
map_window_key("<D-}>", "<cmd>tabnext<cr>", "Next tab")
map_window_key("<D-{>", "<cmd>tabprevious<cr>", "Previous tab")
vim.keymap.set(gui_modes, "<C-D-}>", "<cmd>silent! +tabmove<cr>", { desc = "Move tab right" })
vim.keymap.set(gui_modes, "<C-D-{>", "<cmd>silent! -tabmove<cr>", { desc = "Move tab left" })
for n = 1, 8 do
  map_window_key("<D-" .. n .. ">", "<cmd>silent! " .. n .. "tabnext<cr>", "Go to tab " .. n)
end
map_window_key("<D-9>", "<cmd>tablast<cr>", "Go to last tab")
map_window_key("<D-w>", "<cmd>quit<cr>", "Quit window")
-- nvim_paste goes through vim.paste, as a terminal's bracketed paste does.
vim.keymap.set(gui_modes, "<D-v>", function()
  vim.api.nvim_paste(vim.fn.getreg("+"), true, -1)
end, { desc = "Paste from clipboard" })
-- Cmd+click opens the link under the pointer. neovim-gui answers neovim_gui_url with the url of the cell, the only way
-- to read an OSC 8 link in :terminal, and Terminal mode stays. Without a url, gx looks for one in Normal mode.
local function gui_channel()
  for _, ui in ipairs(vim.api.nvim_list_uis()) do
    local client = vim.api.nvim_get_chan_info(ui.chan).client
    if client and client.name == "neovim-gui" then return ui.chan end
  end
end
vim.keymap.set({ "n", "t" }, "<D-LeftMouse>", function()
  local pos = vim.fn.getmousepos()
  local chan = gui_channel()
  local url = chan and vim.rpcrequest(chan, "neovim_gui_url", pos.screenrow - 1, pos.screencol - 1)
  if url and url ~= vim.NIL then
    vim.ui.open(url)
    return
  end
  local keys = vim.api.nvim_get_mode().mode == "t" and "<C-\\><C-n><LeftMouse>gx" or "<LeftMouse>gx"
  vim.api.nvim_feedkeys(vim.keycode(keys), "m", false)
end, { desc = "Open the link under the pointer" })
-- Without these, :terminal passes the rest of the click to its job as a pointer move. Claude Code then shows the link's
-- url above it, and the popup stays because later moves are not sent.
vim.keymap.set({ "n", "t" }, "<D-LeftDrag>", "<Nop>")
vim.keymap.set({ "n", "t" }, "<D-LeftRelease>", "<Nop>")

-- Terminal
vim.keymap.set('t', '<C-\\>', '<C-\\><C-n>')
-- Esc itself goes to the job (Claude and Codex use it), so Shift+Esc leaves Terminal mode. Most terminals send Shift+Esc
-- as Esc, so it fires from a GUI client.
vim.keymap.set('t', '<S-Esc>', '<C-\\><C-n>', { desc = "Leave Terminal mode" })

