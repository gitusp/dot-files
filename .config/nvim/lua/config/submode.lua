-- Run `actions[key]` for each key typed while it has one. Any other key ends the mode and is replayed.
return function(label, actions)
  while true do
    vim.api.nvim_echo({ { "-- " .. label .. " --", "ModeMsg" } }, false, {})
    vim.cmd("redraw")
    local ok, key = pcall(vim.fn.getcharstr)
    if not ok then break end
    local action = actions[vim.fn.keytrans(key)]
    if not action then
      vim.api.nvim_feedkeys(key, "im", true)
      break
    end
    action()
  end
  vim.api.nvim_echo({ { "", "" } }, false, {})
end
