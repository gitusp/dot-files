-- :Claude [プロンプト] / :Codex [プロンプト]: 今のウィンドウで新しい agent を開く (同じタブでもいくつでも開ける)

-- どちらの agent も alternate screen に描くので、nvim の scrollback には会話が残らない。
-- 代わりに normal mode の vim のスクロールキーを agent 自身のスクロールとして送る。
local PAGE_UP, PAGE_DOWN = "\27[5~", "\27[6~"
local TOP, BOTTOM = "\27[1;5H", "\27[1;5F" -- Ctrl+Home / Ctrl+End
-- どちらもホイール 1 ノッチで 1 行動く
local WHEEL_UP, WHEEL_DOWN = "\27[<64;1;1M", "\27[<65;1;1M"
local function half_page(seq)
  return function() return seq:rep(math.floor(vim.api.nvim_win_get_height(0) / 2)) end
end
local scroll_keys = {
  -- Claude の PageUp/Down は半ページ
  claude = {
    ["<C-u>"] = PAGE_UP, ["<C-d>"] = PAGE_DOWN,
    ["<C-b>"] = PAGE_UP:rep(2), ["<C-f>"] = PAGE_DOWN:rep(2),
  },
  -- Codex の PageUp/Down は全ページで、半ページのキーは無い
  codex = {
    ["<C-u>"] = half_page(WHEEL_UP), ["<C-d>"] = half_page(WHEEL_DOWN),
    ["<C-b>"] = PAGE_UP, ["<C-f>"] = PAGE_DOWN,
  },
}
for _, keys in pairs(scroll_keys) do
  keys["<C-y>"], keys["<C-e>"] = WHEEL_UP, WHEEL_DOWN
  keys.gg, keys.G = TOP, BOTTOM
end

local function open_agent(cmd, prompt)
  local buf = vim.api.nvim_create_buf(true, false)
  vim.api.nvim_win_set_buf(0, buf)
  local job = vim.fn.jobstart(prompt and { cmd, "--", prompt } or cmd, {
    term = true,
    -- Ctrl-G で開くプロンプトを、この nvim の split で編集する
    env = { VISUAL = vim.fn.stdpath("config") .. "/bin/parent-nvim-gedit" },
    -- :terminal で shell を exit したときと同じく、終了したらバッファを消す
    on_exit = function()
      vim.schedule(function()
        if vim.api.nvim_buf_is_valid(buf) then
          vim.api.nvim_buf_delete(buf, { force = true })
        end
      end)
    end,
  })
  if cmd == "codex" then
    vim.keymap.set("t", "<C-m>", "<CR>", { buffer = buf })
    vim.keymap.set("t", "<C-i>", "<Tab>", { buffer = buf })
  end
  for lhs, seq in pairs(scroll_keys[cmd]) do
    vim.keymap.set("n", lhs, function()
      local keys = type(seq) == "function" and seq() or seq
      vim.api.nvim_chan_send(job, keys:rep(vim.v.count1))
    end, { buffer = buf })
  end
  vim.cmd.startinsert()
end

for name, cmd in pairs({ Claude = "claude", Codex = "codex" }) do
  vim.api.nvim_create_user_command(name, function(opts)
    open_agent(cmd, opts.args ~= "" and opts.args or nil)
  end, { nargs = "?", desc = "Open " .. name .. " in current window, optionally with a first prompt" })
end
