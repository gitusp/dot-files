-- gy: 今のファイル / 選択行を Claude 用の @参照として yank する (oil では oil 側の gy が優先)

local function current_path()
  if vim.bo.buftype ~= "" then return nil end
  local path = vim.fn.expand("%:p")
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

vim.keymap.set("n", "gy", yank_file, { desc = "Yank @ref of current file" })
vim.keymap.set("x", "gy", yank_selection, { desc = "Yank @ref of selected lines" })
