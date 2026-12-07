vim.api.nvim_create_augroup('base', {})

vim.api.nvim_create_autocmd('TextYankPost', {
  group = 'base',
  callback = function()
    vim.hl.on_yank()
  end
})

-- Autosave plain file buffers only: writing an oil buffer would apply its pending filesystem edits.
local function autosave(buf)
  if vim.bo[buf].buftype ~= '' or not vim.bo[buf].modified or vim.api.nvim_buf_get_name(buf) == '' then return end
  vim.api.nvim_buf_call(buf, function() vim.cmd('silent! update') end)
end

vim.api.nvim_create_autocmd({ 'InsertLeave', 'TextChanged', 'BufLeave' }, {
  group = 'base',
  callback = function(ev) autosave(ev.buf) end
})

-- Edits that land in buffers other than the current one (:cdo, LSP rename) fire no TextChanged there.
vim.api.nvim_create_autocmd('FocusLost', {
  group = 'base',
  callback = function()
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do autosave(buf) end
  end
})

-- Like zoxide's shell hook: record every cd (oil's cd, :Z, :lcd). Entering a window or tab that has its own cwd
-- also fires DirChanged, but that is not a visit.
vim.api.nvim_create_autocmd('DirChanged', {
  group = 'base',
  callback = function()
    if vim.v.event.changed_window then return end
    vim.system({ 'zoxide', 'add', '--', vim.v.event.cwd })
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
