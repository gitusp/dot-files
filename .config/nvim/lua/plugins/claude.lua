-- <C-'>: 今のウィンドウで新しい Claude を開く (同じタブでもいくつでも開ける)
-- gy: 今のファイル / 選択行を Claude 用の @参照として yank する (oil では oil 側の gy が優先)

local function open_claude()
  local buf = vim.api.nvim_create_buf(true, false)
  vim.api.nvim_win_set_buf(0, buf)
  vim.fn.jobstart("claude", {
    term = true,
    -- ctrl-g で開く nvim の syncwd が claude に SIGUSR1 を送って落とすのを防ぐ (.zshrc の alias と同じ)
    env = { SYNCWD_DISABLE = "1" },
    -- :terminal で shell を exit したときと同じく、終了したらバッファを消す
    on_exit = function()
      vim.schedule(function()
        if vim.api.nvim_buf_is_valid(buf) then
          vim.api.nvim_buf_delete(buf, { force = true })
        end
      end)
    end,
  })
  vim.cmd.startinsert()
end

local function current_path()
  if vim.bo.buftype ~= "" then return nil end
  local path = vim.fn.expand("%:.")
  return path ~= "" and path or nil
end

local function yank(text)
  vim.fn.setreg(vim.v.register, text)
  vim.api.nvim_echo({ { "Yanked: " .. text } }, false, {})
end

local function yank_file()
  local path = current_path()
  if path then yank("@" .. path) end
end

local function yank_selection()
  local sl, el = vim.fn.line("v"), vim.fn.line(".")
  if sl > el then sl, el = el, sl end
  vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "nx", false)
  local path = current_path()
  if not path then return end
  local range = sl == el and ("#L" .. sl) or ("#L" .. sl .. "-L" .. el)
  yank("@" .. path .. range)
end

return {
  dir = vim.fn.stdpath("config"),
  name = "claude",
  keys = {
    { "<C-'>", open_claude, desc = "Open Claude in current window" },
    { "gy", yank_file, desc = "Yank @ref of current file" },
    { "gy", yank_selection, mode = "x", desc = "Yank @ref of selected lines" },
  },
}
