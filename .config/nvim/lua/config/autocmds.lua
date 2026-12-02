vim.api.nvim_create_augroup('base', {})

vim.api.nvim_create_autocmd('TextYankPost', {
  group = 'base',
  callback = function()
    vim.hl.on_yank()
  end
})

-- neovim-gui passes the files that Finder and the Dock open. Without nested, :tabedit would not run BufRead and FileType.
vim.api.nvim_create_autocmd('User', {
  group = 'base',
  pattern = 'NeovimGuiOpen',
  nested = true,
  callback = function(ev)
    for _, path in ipairs(ev.data.paths) do
      vim.cmd('tabedit ' .. vim.fn.fnameescape(path))
    end
  end
})
