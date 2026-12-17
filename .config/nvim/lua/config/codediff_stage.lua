-- `-` in a CodeDiff pane stages the hunk under the cursor, or the selected lines, like fugitive's status window.
-- In the staged view it unstages them. In the explorer it runs CodeDiff's own file toggle.
-- It splices the picked lines into the index copy of the file and writes the result as a new blob. Pane line numbers
-- address that copy only while the panes show exactly the index and the other side, so every press checks that first.
local api = require("codediff.api")

-- The parts of each change that pane lines l1..l2 touch, cut the way VS Code's "Stage Selected Ranges" cuts them.
-- Each part is a line range per side: { first line, line after the last }.
local function pieces(changes, pane, l1, l2)
  local other = pane == "original" and "modified" or "original"
  local out = {}
  for _, change in ipairs(changes) do
    local p, q = change[pane], change[other]
    local empty = p.start_line == p.end_line
    local touched = empty and l1 <= p.start_line and p.start_line <= l2 or not empty and l1 < p.end_line and l2 >= p.start_line
    if touched then
      local piece = { [pane] = { p.start_line, p.end_line }, [other] = { q.start_line, q.end_line } }
      if not empty then
        local s, e = math.max(l1, p.start_line), math.min(l2 + 1, p.end_line)
        piece[pane] = { s, e }
        -- Equal-size changes pair up line by line. Otherwise there is no pairing, so the other side goes whole.
        if p.end_line - p.start_line == q.end_line - q.start_line then
          piece[other] = { q.start_line + s - p.start_line, q.start_line + e - p.start_line }
        end
      end
      table.insert(out, piece)
    end
  end
  return out
end

-- A file's bytes as lines, plus whether the last line ends in a newline. As in CodeDiff, a 0-byte file is one empty line.
local function parse(bytes)
  local lines = vim.split(bytes, "\n", { plain = true })
  local eol = bytes:sub(-1) == "\n"
  if eol then table.remove(lines) end
  return { lines = lines, eol = eol, empty = bytes == "" }
end

-- The base with each piece's range on the base's side (b) replaced by its range on the other side (o), as bytes.
-- Only a side's last line can lack a newline, so the result ends in one unless its last line was a side's last line and
-- lacked it there.
local function splice(base, other, list, b, o)
  local out, eol, at = {}, false, 1
  local function take(side, from, to)
    -- A 0-byte side's one line only stands in for the empty file in the pane. It is not text to carry over.
    if side.empty then return end
    for i = from, to do table.insert(out, side.lines[i]) end
    if from <= to then eol = to < #side.lines or side.eol end
  end
  for _, pc in ipairs(list) do
    take(base, at, pc[b][1] - 1)
    take(other, pc[o][1], pc[o][2] - 1)
    at = pc[b][2]
  end
  take(base, at, #base.lines)
  return table.concat(out, "\n") .. (eol and "\n" or "")
end

local function warn(msg) vim.notify(msg, vim.log.levels.WARN) end

-- Without `text`, stdout keeps its exact bytes. Text mode would rewrite \r\n.
local function git(root, args, stdin)
  local res = vim.system(vim.list_extend({ "git" }, args), { cwd = root, stdin = stdin }):wait()
  if res.code ~= 0 then return vim.notify(res.stderr, vim.log.levels.ERROR) end
  return res.stdout
end

local function stage(tabpage)
  local l1, l2
  if vim.fn.mode():find("^[vV\22]") then
    l1, l2 = vim.fn.line("v"), vim.fn.line(".")
    if l1 > l2 then l1, l2 = l2, l1 end
    vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "nx", false)
  end

  local snap = api.get_session(tabpage)
  if not snap then return end
  -- Only Status Mode (:CodeDiff with no revision) compares the index with HEAD and with the working tree, so only there
  -- does `-` mean stage or unstage. Everywhere else even CodeDiff's file toggle would `git add` what the view does not
  -- show. CodeDiff checks the same for its own staged-view toggle. The public snapshot does not say which revisions a
  -- view compares, so this reads CodeDiff's internal panel state.
  local panel = require("codediff.ui.lifecycle").get_session(tabpage).panel
  if not (panel and panel.name == "explorer" and not panel.data.base_revision and not panel.data.target_revision) then
    return warn("- only works on working-tree and staged views")
  end
  local unstage = snap.modified.revision == ":0"
  local buf = vim.api.nvim_get_current_buf()
  local pane = buf == snap.original.bufnr and "original" or buf == snap.modified.bufnr and "modified" or nil
  -- The explorer, and files CodeDiff shows no hunks for (added, untracked, deleted), take CodeDiff's whole-file toggle.
  if snap.explorer and buf == snap.explorer.bufnr or pane and #snap.changes == 0 then
    vim.api.nvim_feedkeys(vim.keycode("<Plug>(CodeDiffToggleStage)"), "m", false)
    return
  end
  if not pane then return end

  -- A change after the last line sits at line count + 1, out of the cursor's reach, so the last line stands in for it.
  local count = vim.api.nvim_buf_line_count(buf)
  if not l1 then
    local line = vim.fn.line(".")
    for _, change in ipairs(snap.changes) do
      local r = change[pane]
      if line >= r.start_line and line < r.end_line or r.start_line == r.end_line and line == math.min(r.start_line, count) then
        l1, l2 = r.start_line, math.max(r.start_line, r.end_line - 1)
        break
      end
    end
    if not l1 then return warn("No hunk at cursor") end
  elseif l2 == count then
    l2 = count + 1
  end

  local list = pieces(snap.changes, pane, l1, l2)
  if #list == 0 then return warn("No change in selection") end

  -- The index is the base. The other side is the worktree file when staging and the original revision when unstaging.
  -- A pane that does not show its side line for line (another revision, not re-rendered yet, unsaved) misplaces lines.
  local root, path = snap.git_root, snap.modified.path or snap.original.path
  local stale = "- skipped: this view does not show the current index"
  local function shown(side, bytes)
    local content = parse(bytes)
    return vim.deep_equal(content.lines, vim.api.nvim_buf_get_lines(snap[side].bufnr, 0, -1, false)) and content
  end
  local index = git(root, { "show", ":" .. path })
  if not index then return end
  local base = shown(unstage and "modified" or "original", index)
  if not base then return warn(stale) end
  local other
  if unstage then
    local bytes = git(root, { "show", snap.original.revision .. ":" .. snap.original.path })
    if not bytes then return end
    other = shown("original", bytes)
  else
    local ok, bytes = pcall(vim.fn.readblob, root .. "/" .. path)
    other = ok and shown("modified", bytes)
  end
  if not other then
    return warn(unstage and stale or "- skipped: the file on disk does not match the pane (unsaved changes?)")
  end

  local result = splice(base, other, list, unstage and "modified" or "original", unstage and "original" or "modified")
  if result == index then return warn("No change in selection") end
  local entry = git(root, { "ls-files", "-s", "--", path })
  if not entry then return end
  -- One stage-0 entry of a regular file. A conflict has several, and a symlink or submodule is not text to splice.
  local mode = entry:match("^(100%d%d%d) %x+ 0\t[^\n]*\n$")
  if not mode then return warn("- skipped: the index does not hold " .. path .. " as one regular file") end
  local sha = git(root, { "hash-object", "-w", "--stdin" }, result)
  if not sha or not git(root, { "update-index", "--cacheinfo", ("%s,%s,%s"):format(mode, vim.trim(sha), path) }) then
    return
  end

  -- Return only once the panes show the new index, so a `-` typed right after this one acts on fresh hunks. A render
  -- takes about 0.1 s. The 2 s limit only keeps a render that never comes from freezing the editor.
  local rendered = false
  local id = vim.api.nvim_create_autocmd("User", {
    pattern = "CodeDiffRender",
    callback = function(ev)
      rendered = ev.data.tabpage == tabpage
      return rendered
    end,
  })
  api.refresh(tabpage)
  vim.wait(2000, function() return rendered end)
  if not rendered then vim.api.nvim_del_autocmd(id) end
end

vim.api.nvim_create_autocmd("User", {
  pattern = "CodeDiffOpen",
  callback = function(ev)
    local tabpage = ev.data.tabpage
    api.set_keymap(tabpage, { "n", "x" }, "-", function() stage(tabpage) end, { desc = "Stage/unstage hunk or selection" })
  end,
})
