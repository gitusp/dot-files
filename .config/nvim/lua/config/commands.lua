vim.api.nvim_create_user_command('DailyScrum', function(opts)
  local days = tonumber(opts.args) or 0
  local filename = vim.fn.strftime("%Y-%m-%d", vim.fn.localtime() + days * 86400)
  vim.cmd('e ~/vaults/scrums/' .. filename .. '.md')
end, { bang = true, nargs = '?' })

vim.api.nvim_create_user_command('Journal', function()
  vim.cmd('e ~/vaults/journal/' .. vim.fn.strftime("%Y%m%dT%H%M%S") .. '.md')
end, { desc = 'Journal' })


-- zoxide の z を oil の cd と同じ窓ローカル (:lcd) scope で
vim.api.nvim_create_user_command('Z', function(opts)
  local args = opts.fargs
  local dir
  if #args == 0 then
    dir = vim.env.HOME
  elseif #args == 1 and args[1] == '-' then
    dir = '-'
  elseif #args == 1 and vim.fn.isdirectory(vim.fn.expand(args[1])) == 1 then
    dir = vim.fn.expand(args[1])
  else
    local res = vim.system(vim.list_extend({ 'zoxide', 'query', '--exclude', vim.fn.getcwd(), '--' }, args), { text = true }):wait()
    if res.code ~= 0 then
      vim.notify(vim.trim(res.stderr), vim.log.levels.WARN)
      return
    end
    dir = vim.trim(res.stdout)
  end

  -- 手入力の :lcd は新しい cwd を自前で echo するので黙らせ、下の ~ 表記だけを出す
  vim.cmd({ cmd = 'lcd', args = { dir }, magic = { file = false }, mods = { silent = true } })
  local cwd = vim.fn.getcwd()
  vim.system({ 'zoxide', 'add', '--', cwd })
  require('oil').open(cwd)
  vim.api.nvim_echo({ { vim.fn.fnamemodify(cwd, ':~') } }, false, {})
end, { nargs = '*', complete = 'dir', desc = 'zoxide jump (:lcd) + oil' })
