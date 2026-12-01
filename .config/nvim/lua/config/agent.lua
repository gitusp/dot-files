-- <C-'>: 今のウィンドウで新しい Claude を開く (同じタブでもいくつでも開ける)
--        count 付き (例: 1<C-'>) なら Codex を開く

local function open_agent()
  local cmd = vim.v.count > 0 and "codex" or "claude"
  local buf = vim.api.nvim_create_buf(true, false)
  vim.api.nvim_win_set_buf(0, buf)
  vim.fn.jobstart(cmd, {
    term = true,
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

vim.keymap.set("n", "<C-'>", open_agent, { desc = "Open Claude (Codex with count) in current window" })
