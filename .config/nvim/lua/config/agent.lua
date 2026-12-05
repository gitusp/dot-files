-- :Claude / :Codex: 今のウィンドウで新しい agent を開く (同じタブでもいくつでも開ける)

local function open_agent(cmd)
  local buf = vim.api.nvim_create_buf(true, false)
  vim.api.nvim_win_set_buf(0, buf)
  vim.fn.jobstart(cmd, {
    term = true,
    -- Ctrl-G で開くプロンプトを、この nvim の split で編集する
    env = cmd == "claude" and { VISUAL = vim.fn.stdpath("config") .. "/bin/parent-nvim-gedit" } or nil,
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
  vim.cmd.startinsert()
end

vim.api.nvim_create_user_command("Claude", function() open_agent("claude") end,
  { desc = "Open Claude in current window" })
vim.api.nvim_create_user_command("Codex", function() open_agent("codex") end,
  { desc = "Open Codex in current window" })
