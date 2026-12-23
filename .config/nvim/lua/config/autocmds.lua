vim.api.nvim_create_augroup('base', {})

vim.api.nvim_create_autocmd({ 'TextYankPost', 'TextPutPost' }, {
  group = 'base',
  callback = function()
    vim.hl.hl_op()
  end
})

-- Autosave plain file buffers only: writing an oil buffer would apply its pending filesystem edits.
local function autosave(buf)
  if vim.bo[buf].buftype ~= '' or not vim.bo[buf].modified or vim.api.nvim_buf_get_name(buf) == '' then return end
  vim.api.nvim_buf_call(buf, function() vim.cmd('silent! lockmarks update') end)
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

-- Nvim ends Terminal mode when its window loses focus. Resume it on return, so that passing through a terminal
-- window keeps the mode it was left in.
vim.api.nvim_create_autocmd('WinLeave', {
  group = 'base',
  callback = function()
    if vim.bo.buftype == 'terminal' then vim.w.resume_terminal = vim.api.nvim_get_mode().mode == 't' end
  end
})

vim.api.nvim_create_autocmd('WinEnter', {
  group = 'base',
  callback = function()
    if vim.bo.buftype == 'terminal' and vim.w.resume_terminal then vim.cmd.startinsert() end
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

-- neovim-gui passes the files that Finder and the Dock open (NeovimGuiOpen) and the files dropped on the window
-- (NeovimGuiDrop). A drop in Terminal mode pastes the paths for the job, each quoted as one shell argument. Anything else
-- opens each file in a new tab. Without nested, :tabedit would not run BufRead and FileType.
vim.api.nvim_create_autocmd('User', {
  group = 'base',
  pattern = { 'NeovimGuiOpen', 'NeovimGuiDrop' },
  nested = true,
  callback = function(ev)
    if ev.match == 'NeovimGuiDrop' and vim.api.nvim_get_mode().mode == 't' then
      local quoted = vim.tbl_map(vim.fn.shellescape, ev.data.paths)
      vim.api.nvim_paste(table.concat(quoted, ' '), false, -1)
      return
    end
    for _, path in ipairs(ev.data.paths) do
      vim.cmd('tabedit ' .. vim.fn.fnameescape(path))
    end
  end
})
