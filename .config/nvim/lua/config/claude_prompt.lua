-- Claude Code's Ctrl-G runs $EDITOR on a prompt file and waits for it to exit.
-- When claude runs in a terminal of this Neovim, that nested nvim hands the file
-- to this one and waits until the buffer is closed here.
local M = {}

-- Runs in the parent. `child` is the nested nvim's channel, `tty` the rdev of its terminal.
function M.open(path, child, tty)
  local term
  for _, chan in ipairs(vim.api.nvim_list_chans()) do
    local pty = chan.buf and chan.pty and vim.uv.fs_stat(chan.pty)
    if pty and pty.rdev == tty then
      term = chan.buf
      break
    end
  end
  local win = term and vim.fn.bufwinid(term) or -1
  if win == -1 then
    return false
  end

  vim.api.nvim_set_current_win(win)
  local height = math.max(1, math.min(6, math.floor(vim.api.nvim_win_get_height(win) / 3)))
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

  vim.api.nvim_create_autocmd("BufWipeout", {
    buffer = buf,
    once = true,
    callback = function()
      local focused = vim.api.nvim_get_current_buf() == buf
      pcall(vim.fn.chanclose, child)
      vim.schedule(function()
        local term_win = vim.fn.bufwinid(term)
        if focused and term_win ~= -1 then
          vim.api.nvim_set_current_win(term_win)
          vim.cmd.startinsert()
        end
      end)
    end,
  })
  return true
end

-- Runs in the nested nvim, before any plugin loads.
function M.redirect()
  if not vim.env.NVIM or vim.fn.argc() ~= 1 then
    return
  end
  local path = vim.fn.argv(0)
  if not vim.fs.basename(path):match("^claude%-prompt%-.+%.md$") then
    return
  end

  local tty = vim.uv.fs_fstat(0)
  local connected, parent = pcall(vim.fn.sockconnect, "pipe", vim.env.NVIM, { rpc = true })
  if not (tty and connected and parent ~= 0) then
    return
  end
  local sent, opened = pcall(function()
    local child = vim.rpcrequest(parent, "nvim_get_chan_info", 0).id
    return vim.rpcrequest(parent, "nvim_exec_lua", "return require('config.claude_prompt').open(...)",
      { vim.fn.fnamemodify(path, ":p"), child, tty.rdev })
  end)
  if not (sent and opened) then
    vim.fn.chanclose(parent)
    return
  end

  -- The parent closes the channel when the buffer is wiped, or by exiting.
  vim.wait(math.huge, function()
    return vim.api.nvim_get_chan_info(parent).id == nil
  end)
  vim.cmd.qall({ bang = true })
end

return M
