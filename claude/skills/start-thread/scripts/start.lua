#!/usr/bin/env -S nvim -l
-- start.lua <Claude|Codex> <prompt-file> [dir]
-- $NVIM の新しいタブで、プロンプトを渡して :Claude か :Codex を開き、数秒後の画面を出す。
-- 見ているタブは変えない。ユーザーの打鍵が新しい入力欄に入らないようにするため。
local agent = arg[1]
assert(agent == "Claude" or agent == "Codex", "1つ目の引数は Claude か Codex")
local prompt = vim.trim(table.concat(vim.fn.readfile(arg[2]), "\n"))
assert(prompt ~= "", "プロンプトが空")

local parent = vim.fn.sockconnect("pipe", assert(vim.env.NVIM, "$NVIM がない"), { rpc = true })
local function remote(code, ...)
  return vim.rpcrequest(parent, "nvim_exec_lua", code, { ... })
end

local opened = remote([[
  local agent, prompt, dir = ...
  local tab, mode = vim.api.nvim_get_current_tabpage(), vim.api.nvim_get_mode().mode
  vim.cmd.tabnew()
  if dir ~= "" then vim.cmd.tcd(vim.fn.fnameescape(dir)) end
  vim.api.nvim_cmd({ cmd = agent, args = { prompt } }, {})
  local opened = { buf = vim.api.nvim_get_current_buf(), tab = vim.api.nvim_tabpage_get_number(0) }
  vim.api.nvim_set_current_tabpage(tab)
  -- 開いたときの startinsert が、元のウィンドウに効かないようにする
  if mode ~= "t" then vim.cmd.stopinsert() end
  return opened
]], agent, prompt, arg[3] and vim.fn.fnamemodify(arg[3], ":p") or "")

print(("タブ %d で開いた。6秒後の画面:"):format(opened.tab))
vim.wait(6000)
for _, line in ipairs(remote("return vim.api.nvim_buf_get_lines(..., 0, -1, false)", opened.buf)) do
  if line:find("%S") then print(line) end
end
