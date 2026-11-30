local M = {}

-- Marker fold sits at this level; treesitter heading folds inside markers
-- are shifted by this amount so they nest deeper than the marker itself.
local MARKER_LEVEL = 11
local START = '^%s*<!%-%- fold %-%->%s*$'
local END = '^%s*<!%-%- /fold %-%->%s*$'

local cache = {}

local function marker_states(buf)
  local tick = vim.api.nvim_buf_get_changedtick(buf)
  if cache.buf ~= buf or cache.tick ~= tick then
    local states, inside = {}, false
    for i, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
      if line:match(START) then
        states[i], inside = 'start', true
      elseif line:match(END) then
        states[i], inside = 'end', false
      elseif inside then
        states[i] = 'inside'
      end
    end
    cache = { buf = buf, tick = tick, states = states }
  end
  return cache.states
end

function M.foldtext()
  local start = vim.v.foldstart
  local line = vim.fn.getline(start)
  if not line:match(START) then
    return vim.fn.foldtext()
  end
  local last = vim.fn.line('$')
  for lnum = start + 1, math.min(start + 10, last) do
    local l = vim.fn.getline(lnum)
    if l:match('%S') then
      line = l
      break
    end
  end
  local count = vim.v.foldend - vim.v.foldstart + 1
  return ('▸ %s  (%d lines)'):format(line:gsub('^%s+', ''), count)
end

function M.foldexpr()
  local state = marker_states(vim.api.nvim_get_current_buf())[vim.v.lnum]
  if state == 'start' then
    return '>' .. MARKER_LEVEL
  elseif state == 'end' then
    return '<' .. MARKER_LEVEL
  end
  local ts = vim.treesitter.foldexpr()
  if state == 'inside' then
    local prefix, num = ts:match('^([<>]?)(%d+)$')
    if num then
      return prefix .. (tonumber(num) + MARKER_LEVEL)
    end
  end
  return ts
end

return M
