-- Move the window border toward `direction`: the right/bottom border when there is a window
-- beyond it, otherwise the left/top one. Does nothing without a split on that axis.
local function resize(direction, amount)
  local horizontal = direction == "left" or direction == "right"
  local back, forward = unpack(horizontal and { "h", "l" } or { "k", "j" })
  local cur = vim.fn.winnr()
  if vim.api.nvim_win_get_config(0).relative ~= ""
    or (vim.fn.winnr(back) == cur and vim.fn.winnr(forward) == cur) then
    return
  end
  local grow = (vim.fn.winnr(forward) ~= cur) == (direction == "right" or direction == "down")
  vim.cmd(("%sresize %s%d"):format(horizontal and "vertical " or "", grow and "+" or "-", amount))
end

local resize_keys = {}
for key, direction in pairs({ Left = "left", Down = "down", Up = "up", Right = "right" }) do
  resize_keys["<" .. key .. ">"] = function() resize(direction, 1) end
  resize_keys["<S-" .. key .. ">"] = function() resize(direction, 10) end
end

local function resize_mode(first)
  first()
  vim.api.nvim_echo({ { "-- RESIZE --", "ModeMsg" } }, false, {})
  vim.cmd("redraw")
  while true do
    local ok, key = pcall(vim.fn.getcharstr)
    if not ok then break end
    local action = resize_keys[vim.fn.keytrans(key)]
    if not action then
      vim.api.nvim_feedkeys(key, "m", true)
      break
    end
    action()
    vim.cmd("redraw")
  end
  vim.api.nvim_echo({ { "", "" } }, false, {})
end

for lhs, fn in pairs(resize_keys) do
  vim.keymap.set("n", "<C-w>" .. lhs, function() resize_mode(fn) end, { desc = "Resize mode" })
end
