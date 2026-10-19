-- Self-contained Claude/Codex floating terminal, one per tab.

local state = {} -- [tabpage] = { buf, chan, cmd }

local function tabid()
  return vim.api.nvim_get_current_tabpage()
end

local function cleanup(id)
  local s = state[id]
  if not s then
    return
  end

  state[id] = nil
  if s.chan then
    pcall(vim.fn.jobstop, s.chan)
  end

  vim.schedule(function()
    if s.buf and vim.api.nvim_buf_is_valid(s.buf) then
      pcall(vim.api.nvim_buf_delete, s.buf, { force = true })
    end
  end)
end

local function find_win(buf)
  if not buf or not vim.api.nvim_buf_is_valid(buf) then
    return nil
  end
  for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.api.nvim_win_get_buf(w) == buf then
      return w
    end
  end
end

local function open_right(buf)
  vim.cmd("botright vsplit")
  local win = vim.api.nvim_get_current_win()
  vim.api.nvim_win_set_buf(win, buf)
  vim.api.nvim_win_set_width(win, math.floor(vim.o.columns * 0.4))
  return win
end

local function cmd_from_count()
  return vim.v.count > 0 and "codex" or "claude"
end

local function spawn(cmd, on_ready)
  local id = tabid()
  local buf = vim.api.nvim_create_buf(false, true)
  open_right(buf)

  local pending = on_ready
  local seq = 0
  local function fire()
    if not pending then return end
    local cb = pending
    pending = nil
    if state[id] and state[id].buf == buf then
      cb(state[id])
    end
  end
  local function debounce(ms)
    seq = seq + 1
    local my_seq = seq
    vim.defer_fn(function()
      if my_seq == seq then fire() end
    end, ms)
  end

  local chan = vim.api.nvim_buf_call(buf, function()
    return vim.fn.termopen(cmd, {
      -- ctrl-g で開く nvim の syncwd が claude に SIGUSR1 を送って落とすのを防ぐ (.zshrc の alias と同じ)
      env = { SYNCWD_DISABLE = "1" },
      on_stdout = function()
        if pending then debounce(500) end
      end,
      on_exit = function()
        local s = state[id]
        if s and s.buf == buf then
          state[id] = nil
        end
        if vim.api.nvim_buf_is_valid(buf) then
          pcall(vim.api.nvim_buf_delete, buf, { force = true })
        end
      end,
    })
  end)
  state[id] = { buf = buf, chan = chan, cmd = cmd }
  vim.cmd("startinsert")
  if on_ready then
    vim.defer_fn(function()
      if pending then fire() end
    end, 5000)
  end
end

local function show()
  local s = state[tabid()]
  if not (s and vim.api.nvim_buf_is_valid(s.buf)) then
    return false
  end
  local win = find_win(s.buf) or open_right(s.buf)
  vim.api.nvim_set_current_win(win)
  vim.cmd("startinsert")
  return true
end

local function ensure(cb, cmd)
  if show() then
    if cb then cb(state[tabid()]) end
    return
  end
  spawn(cmd, cb)
end

local function toggle()
  local cmd = cmd_from_count()
  local s = state[tabid()]
  if s and vim.api.nvim_buf_is_valid(s.buf) then
    local win = find_win(s.buf)
    if win then
      vim.api.nvim_win_close(win, false)
      return
    end
  end
  ensure(nil, cmd)
end

local function send(text)
  local cmd = cmd_from_count()
  ensure(function(s)
    vim.fn.chansend(s.chan, text)
  end, cmd)
end

local function add_path(path)
  if not path or path == "" then return end
  send("@" .. path .. " ")
end

local function add_paths(paths)
  local refs = {}
  for _, path in ipairs(paths) do
    if path and path ~= "" then
      table.insert(refs, "@" .. path)
    end
  end
  if #refs == 0 then return end
  send(table.concat(refs, " ") .. " ")
end

local function add_current()
  add_path(vim.fn.expand("%:."))
end

local function visual_line_range()
  local sl = vim.fn.getpos("v")[2]
  local el = vim.fn.getpos(".")[2]
  if sl > el then sl, el = el, sl end
  return sl, el
end

local function send_selection()
  local path = vim.fn.expand("%:.")
  if path == "" then return end
  local sl, el = visual_line_range()
  local ref = sl == el and ("@" .. path .. "#L" .. sl)
    or ("@" .. path .. "#L" .. sl .. "-L" .. el)
  send(ref .. " ")
end

local function oil_paths(start_line, end_line)
  local ok, oil = pcall(require, "oil")
  if not ok then return {} end
  local dir = oil.get_current_dir()
  if not dir then return {} end

  local paths = {}
  for lnum = start_line, end_line do
    local entry = oil.get_entry_on_line(0, lnum)
    if entry and entry.name then
      table.insert(paths, vim.fn.fnamemodify(dir .. entry.name, ":."))
    end
  end
  return paths
end

local function add_oil()
  local lnum = vim.api.nvim_win_get_cursor(0)[1]
  add_paths(oil_paths(lnum, lnum))
end

local function add_oil_selection()
  local sl, el = visual_line_range()
  add_paths(oil_paths(sl, el))
end

return {
  dir = vim.fn.stdpath("config"),
  name = "codex-claude",
  init = function()
    local group = vim.api.nvim_create_augroup("codex_claude_terminal", { clear = true })
    vim.api.nvim_create_autocmd("TabClosedPre", {
      group = group,
      callback = function()
        cleanup(tabid())
      end,
    })
  end,
  keys = {
    { "<C-'>", toggle, desc = "Toggle Claude (count: Codex)" },
    { "<C-.>", add_current, desc = "Add current buffer to Claude (count: Codex)" },
    { "<C-.>", send_selection, mode = "x", desc = "Send selection ref to Claude/Codex" },
    {
      "<C-.>",
      add_oil,
      desc = "Add file under cursor to Claude (count: Codex)",
      ft = "oil",
    },
    {
      "<C-.>",
      add_oil_selection,
      mode = "x",
      desc = "Add selected files to Claude/Codex",
      ft = "oil",
    },
  },
}
