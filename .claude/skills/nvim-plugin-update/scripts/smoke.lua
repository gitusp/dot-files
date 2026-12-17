vim.cmd("Lazy! load all")
for _, file in ipairs(vim.split(vim.env.FILES, "\n", { trimempty = true })) do
  vim.cmd.edit(vim.fn.fnameescape(file))
end

for _, name in ipairs(require("lazy.core.config").options.performance.rtp.disabled_plugins) do
  if #vim.fn.globpath(vim.env.VIMRUNTIME, "plugin/" .. name .. ".*", false, true) == 0 then
    io.stderr:write(("Warning: lazy.nvim disabled_plugins entry %q names no file in $VIMRUNTIME/plugin\n"):format(name))
  end
end

local maps = {}
for _, mode in ipairs({ "n", "x", "s", "o", "i", "c", "t" }) do
  for _, map in ipairs(vim.api.nvim_get_keymap(mode)) do
    maps[#maps + 1] = ("%s %s %s"):format(mode, map.lhs, map.desc or map.rhs or "<Lua function>")
  end
end
table.sort(maps)
vim.fn.writefile(maps, vim.env.OUT .. "/maps.txt")
-- Headless Nvim prints :checkhealth's progress messages to stderr, where they would bury real errors.
local echo = vim.api.nvim_echo
vim.api.nvim_echo = function(chunks, history, opts)
  if not (opts and opts.kind == "progress") then
    return echo(chunks, history, opts)
  end
end
-- :checkhealth fills its buffer asynchronously and sets 'filetype' to checkhealth when the last check ends.
vim.cmd("checkhealth")
assert(vim.wait(5 * 60 * 1000, function() return vim.bo.filetype == "checkhealth" end, 100), "checkhealth did not finish")
vim.cmd.write({ vim.env.OUT .. "/health.txt", bang = true, mods = { silent = true } })
vim.fn.writefile(vim.split(vim.fn.execute("messages"), "\n"), vim.env.OUT .. "/messages.txt")
