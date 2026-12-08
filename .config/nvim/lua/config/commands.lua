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
  require('oil').open(cwd)
  vim.api.nvim_echo({ { vim.fn.fnamemodify(cwd, ':~') } }, false, {})
end, { nargs = '*', complete = 'dir', desc = 'zoxide jump (:lcd) + oil' })

-- neovim-gui は .app を作ったコミットを client info の version.commit で渡す
vim.api.nvim_create_user_command('NeovimGuiVersion', function()
  for _, chan in ipairs(vim.api.nvim_list_chans()) do
    if chan.client and chan.client.name == 'neovim-gui' then
      local commit = chan.client.version.commit
      if commit then
        vim.api.nvim_echo({ { commit } }, false, {})
      else
        vim.notify('neovim-gui has no commit: built without bundle.py', vim.log.levels.WARN)
      end
      return
    end
  end
  vim.notify('not in neovim-gui', vim.log.levels.WARN)
end, { desc = 'Show the neovim-gui build' })
