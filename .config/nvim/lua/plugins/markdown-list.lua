local M = {}

local filetypes = { "markdown", "docbase" }

local function parse_line(line)
  local indent = line:match("^(%s*)- %[[ xX]%] .*")
  if indent then
    return { type = "checkbox", indent = indent }
  end

  indent = line:match("^(%s*)- .*")
  if indent then
    return { type = "list", indent = indent }
  end

  local num
  indent, num = line:match("^(%s*)(%d+)%. .*")
  if indent then
    return { type = "numbered", indent = indent, number = tonumber(num) }
  end

  return {}
end

-- テーブル行 (`|` 始まり) をセルに分割して cells, indent を返す。テーブル行でなければ nil
--   末尾の `|` は 1 つ落とし、`\|` では区切らない
local function table_cells(line)
  local indent, rest = line:match("^(%s*)|(.-)%s*$")
  if not indent then return nil end
  if rest:sub(-1) == "|" and rest:sub(-2, -2) ~= "\\" then
    rest = rest:sub(1, -2)
  end
  local cells, start = {}, 1
  if rest == "" then return cells, indent end
  for i = 1, #rest do
    if rest:sub(i, i) == "|" and rest:sub(i - 1, i - 1) ~= "\\" then
      cells[#cells + 1] = rest:sub(start, i - 1)
      start = i + 1
    end
  end
  cells[#cells + 1] = rest:sub(start)
  return cells, indent
end

-- 区切り行 (|---|:--:|) か
local function is_delimiter(cells)
  if not cells or #cells == 0 then return false end
  for _, cell in ipairs(cells) do
    if not vim.trim(cell):match("^:?%-+:?$") then return false end
  end
  return true
end

-- row がテーブルのどこにあるかを返す。テーブル外なら nil
--   header: 先頭行 / delimiter: 2 行目の区切り行 / body: 区切り行より下
--   columns はヘッダの列数、delimited は 2 行目が区切り行か
local function table_context(row)
  local cells, indent = table_cells(vim.fn.getline(row))
  if not cells then return nil end
  local first = row
  while table_cells(vim.fn.getline(first - 1)) do
    first = first - 1
  end
  local header = table_cells(vim.fn.getline(first))
  local delimited = is_delimiter(table_cells(vim.fn.getline(first + 1)))
  local kind
  if row == first and not is_delimiter(header) then
    kind = "header"
  elseif row > first and delimited then
    kind = (row == first + 1) and "delimiter" or "body"
  end
  if not kind or #header == 0 then return nil end
  return { kind = kind, indent = indent, columns = #header, delimited = delimited }
end

-- テーブルに空行を count 行挿入し、最初の追加行の先頭セルにカーソルを置く
--   ヘッダ: 区切り行の後 (区切り行がなければ区切り行も足す)
--   区切り行・本文: below なら下、above なら上
local function open_table_rows(row, ctx, count, direction)
  local at = (direction == "below") and row or (row - 1)
  local lines = {}
  if ctx.kind == "header" and ctx.delimited then
    at = row + 1
  elseif ctx.kind == "header" then
    lines[1] = ctx.indent .. "|" .. ("---|"):rep(ctx.columns)
  end
  for _ = 1, count do
    lines[#lines + 1] = ctx.indent .. "|" .. ("  |"):rep(ctx.columns)
  end
  vim.api.nvim_buf_set_lines(0, at, at, false, lines)
  vim.api.nvim_win_set_cursor(0, { at + #lines - count + 1, #ctx.indent + 2 })
end

local function build_prefix(info, number_delta)
  if info.type == "checkbox" then
    return info.indent .. "- [ ] "
  elseif info.type == "list" then
    return info.indent .. "- "
  elseif info.type == "numbered" then
    return info.indent .. math.max(info.number + number_delta, 1) .. ". "
  end
end

-- i <CR>: リスト行ならカーソル位置で行を分割し、次の行にリスト prefix を継続
--   - [ ] foo → - [ ] foo / - [ ]
--   - foo     → - foo / -
--   1. foo    → 1. foo / 2.
--   内容が空でインデントあり → デデントして prefix 維持
--   内容が空でインデントなし → リスト終了
-- テーブル行なら行を分割せず下に空行を追加 (ヘッダなら区切り行も)
--   最終行の空行 → テーブル終了 / カーソルより前が空白だけ → 通常の <CR>
function M.cr()
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  local line = vim.api.nvim_get_current_line()
  local tbl = table_context(row)
  if tbl and line:sub(1, col):match("%S") then
    if tbl.kind == "body" and line:match("^[%s|]*$") and not table_cells(vim.fn.getline(row + 1)) then
      vim.api.nvim_set_current_line(tbl.indent)
      vim.api.nvim_win_set_cursor(0, { row, #tbl.indent })
    else
      open_table_rows(row, tbl, 1, "below")
    end
    return
  end

  local info = parse_line(line)
  local prefix = build_prefix(info, 1)

  if not prefix then
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<CR>", true, false, true), "n", false)
    return
  end

  local before = line:sub(1, col)
  local after = line:sub(col + 1)

  -- 内容が空（prefix だけ）ならデデントまたはリスト終了
  if after == "" and before == build_prefix(info, 0) then
    local indent = info.indent or ""
    if #indent > 0 then
      -- デデントして同じ種類の prefix を維持
      local sw = vim.bo.shiftwidth
      local new_indent = indent:sub(1, math.max(#indent - sw, 0))
      local new_line = build_prefix({ type = info.type, indent = new_indent, number = 1 }, 0)
      vim.api.nvim_set_current_line(new_line)
      vim.api.nvim_win_set_cursor(0, { row, #new_line })
    else
      -- インデントなし → リスト終了
      vim.api.nvim_set_current_line("")
      vim.api.nvim_win_set_cursor(0, { row, 0 })
    end
    return
  end

  vim.api.nvim_set_current_line(before)
  -- 行分割と行追加を同じ undo エントリにまとめる
  pcall(function() vim.cmd("undojoin") end)
  vim.api.nvim_buf_set_lines(0, row, row, false, { prefix .. after })
  vim.api.nvim_win_set_cursor(0, { row + 1, #prefix })
end

-- i [: `- ` の直後（内容なし）で `[ ] ` を挿入 → `- [ ] ` になる
function M.open_bracket()
  local line = vim.api.nvim_get_current_line()
  local col = vim.api.nvim_win_get_cursor(0)[2]
  local before = line:sub(1, col)
  if before:match("^%s*- $") then
    return "[ ] "
  end
  return "["
end

-- i <BS>/<C-w>: prefix だけの行で prefix を削除
--   `- [ ] ` → `- `  /  `- ` → indent  /  `1. ` → indent
local function delete_prefix(fallback)
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  local line = vim.api.nvim_get_current_line()
  local before = line:sub(1, col)
  local after = line:sub(col + 1)
  -- `- [ ] ` / `- [x] ` → `- ` (カーソル後にテキストがあっても動作)
  if before:match("^%s*- %[[ xX]%] $") then
    local new_before = before:sub(1, -5)
    vim.api.nvim_set_current_line(new_before .. after)
    vim.api.nvim_win_set_cursor(0, { row, col - 4 })
    return
  end
  -- `- ` → indent のみ (カーソル後にテキストがあっても動作)
  local indent = before:match("^(%s*)- $")
  if indent then
    vim.api.nvim_set_current_line(indent .. after)
    vim.api.nvim_win_set_cursor(0, { row, #indent })
    return
  end
  if after == "" then
    -- `1. ` → indent のみ
    local indent2 = before:match("^(%s*)%d+%. $")
    if indent2 then
      vim.api.nvim_set_current_line(indent2)
      vim.api.nvim_win_set_cursor(0, { row, #indent2 })
      return
    end
  end
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(fallback, true, false, true), "n", false)
end

function M.bs() delete_prefix("<BS>") end
function M.cw() delete_prefix("<C-w>") end

-- n/v <CR>: チェックボックスをトグル ([ ] ↔ [x])
-- 範囲内の最初のチェックボックスの状態で方向を統一
function M.toggle_checkbox(line1, line2)
  local dest
  for lnum = line1, line2 do
    local pre, state, post = vim.fn.getline(lnum):match("^(%s*- %[)([ xX])(%].*)$")
    if pre then
      dest = dest or ((state == " ") and "x" or " ")
      vim.fn.setline(lnum, pre .. dest .. post)
    end
  end
end

-- n o/O: リスト行なら prefix 付きの新しい行を挿入して insert mode に入る
--   o: 下に追加 (numbered は N+1)
--   O: 上に追加 (numbered は max(N-1, 1))
-- テーブル行なら空行を N 行追加して先頭セルで insert mode に入る
--   ヘッダ・区切り行の O は表が壊れるので通常の O
local function open_line(direction)
  local count = vim.v.count1
  local line = vim.api.nvim_get_current_line()
  local info = parse_line(line)
  local row = vim.api.nvim_win_get_cursor(0)[1]
  local number_delta = (direction == "below") and 1 or -1
  local prefix = build_prefix(info, number_delta)
  -- <C-o> 経由で insert mode から呼ばれた場合は "ni*"
  local from_ctrl_o = vim.startswith(vim.fn.mode(1), "ni")

  local tbl = table_context(row)
  if tbl and (direction == "below" or tbl.kind == "body") then
    open_table_rows(row, tbl, count, direction)
    -- カーソルは行の途中なので "A" ではなく、その位置から insert mode に入る
    if not from_ctrl_o then
      vim.cmd("startinsert")
    end
    return
  end

  if not prefix then
    local key = (direction == "below") and "o" or "O"
    if from_ctrl_o then
      vim.cmd("normal! " .. count .. key)
    else
      vim.api.nvim_feedkeys(count .. key, "n", false)
    end
    return
  end

  local insert_row = (direction == "below") and row or (row - 1)
  vim.api.nvim_buf_set_lines(0, insert_row, insert_row, false, { prefix })
  local cursor_row = insert_row + 1
  vim.api.nvim_win_set_cursor(0, { cursor_row, #prefix })

  if count > 1 then
    vim.api.nvim_create_autocmd("InsertLeave", {
      once = true,
      callback = function()
        local r = vim.api.nvim_win_get_cursor(0)[1]
        local typed_line = vim.api.nvim_get_current_line()
        local content = typed_line:sub(#prefix + 1)
        local lines = {}
        if direction == "below" then
          for i = 1, count - 1 do
            lines[i] = build_prefix(info, number_delta + i) .. content
          end
        else
          for i = 1, count - 1 do
            lines[i] = build_prefix(info, number_delta - count + i) .. content
          end
        end
        pcall(function() vim.cmd("undojoin") end)
        local insert_at = (direction == "below") and r or (r - 1)
        vim.api.nvim_buf_set_lines(0, insert_at, insert_at, false, lines)
        local last_row = r + count - 1
        local last_line = vim.api.nvim_buf_get_lines(0, last_row - 1, last_row, false)[1]
        vim.api.nvim_win_set_cursor(0, { last_row, math.max(#last_line - 1, 0) })
      end,
    })
  end

  -- <C-o> 経由の場合は自動で insert mode に戻るので "A" は送らない
  -- (送ると insert mode で "A" がリテラル入力されてしまう)
  if not from_ctrl_o then
    vim.api.nvim_feedkeys("A", "n", false)
  end
end

function M.o() open_line("below") end
function M.O() open_line("above") end

local function setup_buffer()
  local opts = { buffer = true, silent = true }

  vim.keymap.set("i", "<CR>", M.cr, opts)
  vim.keymap.set("i", "[", M.open_bracket, { buffer = true, silent = true, expr = true })
  vim.keymap.set("i", "<BS>", M.bs, opts)
  vim.keymap.set("i", "<C-h>", M.bs, opts)
  vim.keymap.set("i", "<C-w>", M.cw, opts)
  vim.keymap.set("n", "<CR>", function()
    M.toggle_checkbox(vim.fn.line("."), vim.fn.line("."))
  end, opts)
  vim.keymap.set("v", "<CR>", function()
    local l1, l2 = vim.fn.line("v"), vim.fn.line(".")
    if l1 > l2 then l1, l2 = l2, l1 end
    M.toggle_checkbox(l1, l2)
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "n", false)
  end, opts)
  vim.keymap.set("n", "o", M.o, opts)
  vim.keymap.set("n", "O", M.O, opts)

  -- J (fo の j フラグ) でリスト prefix ごと削除して join させる
  -- (デフォルトの comments は fb:- しか無く、チェックボックスの [ ] が残る)
  local comments = { "fb:- [ ]", "fb:- [x]", "fb:- [X]", "fb:*", "fb:-", "fb:+" }
  for i = 1, 9 do
    comments[#comments + 1] = "fb:" .. i .. "."
  end
  comments[#comments + 1] = "n:>"
  vim.opt_local.formatoptions:append("j")
  vim.opt_local.comments = comments
end

return {
  {
    dir = "markdown-list",
    virtual = true,
    ft = filetypes,
    config = function()
      vim.api.nvim_create_autocmd("FileType", {
        pattern = filetypes,
        callback = function(args)
          if vim.bo[args.buf].filetype == "docbase" then
            local first_line = vim.api.nvim_buf_get_lines(args.buf, 0, 1, false)[1] or ""
            if first_line:match("^metarw") then return end
          end
          setup_buffer()
        end,
      })
    end,
  },
}
