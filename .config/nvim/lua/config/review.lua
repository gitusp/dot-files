-- :CodeReview takes :CodeDiff's revision arguments and opens the change in its own review worktree, whose index holds
-- review progress. The worktree's HEAD is the change's base and its files are the change's head. So in CodeDiff, Changes
-- lists what is not reviewed yet, Staged what is, and `-` marks lines, hunks, or files as reviewed.
--   pr <n> [--remote <r>] [--base <b>]   merge-base of the PR's base and head .. the PR's head
--   A...B                                merge-base(A, B) .. B
--   A...                                 merge-base(A, HEAD) .. the working tree
--   A                                    A .. the working tree
--   A B                                  A .. B
-- --repo/-C, --inline, --side-by-side, and `-- <pathspec>` work as in :CodeDiff.
-- The parser, completion, and PR fetch are CodeDiff internals, so a CodeDiff update can break this file.
local ap = require("codediff.core.argparse")
local commands = require("codediff.commands")

local M = {}

local USAGE = "usage: :CodeReview pr <n> [--remote <r>] [--base <b>] | A...B | A... | A | A B"
  .. " [--repo <path>] [--inline | --side-by-side] [-- <pathspec>]"

-- :CodeDiff's grammar without what a review cannot show: --staged, --cached, --exit-on-close, and the other subcommands.
local app = ap.Command.new("CodeReview")
  :arg(ap.Arg.flag("inline"):long("--inline"):global(true))
  :arg(ap.Arg.flag("side_by_side"):long("--side-by-side"):global(true))
  :arg(ap.Arg.new("repo"):long("--repo"):short("-C"):global(true))
  :arg(ap.Arg.new("rev1"))
  :arg(ap.Arg.new("rev2"))
  :subcommand(ap.Command.new("pr")
    :arg(ap.Arg.new("number"))
    :arg(ap.Arg.new("remote"):long("--remote"))
    :arg(ap.Arg.new("base"):long("--base")))

-- stdout without trailing whitespace. A failure raises its stderr, which `open` shows.
local function run(cmd, opts)
  local res = vim.system(cmd, vim.tbl_extend("force", { text = true }, opts or {})):wait()
  if res.code ~= 0 then
    local err = vim.trim(res.stderr)
    error(err ~= "" and err or table.concat(cmd, " ") .. " failed", 0)
  end
  return (res.stdout:gsub("%s+$", ""))
end

-- Review worktrees live in tmp, so the OS cleans them up. Their files are the change's head, which every sync writes
-- again, and the review progress is the worktree's index, which git keeps in the source repo's .git/worktrees.
local function review_dir()
  local dir = vim.uv.os_tmpdir() .. "/nvim-codereview"
  vim.fn.mkdir(dir, "p")
  -- git records a worktree by its real path, so build paths from the real one.
  return vim.uv.fs_realpath(dir)
end

-- The repo to review, found as CodeDiff finds it: --repo, else the current file's repo, else the cwd's. Inside one of
-- our review worktrees, as when :CodeReview runs again from its diff, that is the worktree's source repo.
local function source_root(repo)
  local name = vim.api.nvim_buf_get_name(0)
  local seed = repo and vim.fn.expand(repo) or vim.bo.buftype == "" and name ~= "" and name or vim.fn.getcwd()
  local dir = vim.fn.isdirectory(seed) == 1 and seed or vim.fs.dirname(seed)
  local root = run({ "git", "-C", dir, "rev-parse", "--show-toplevel" })
  if vim.startswith(root, review_dir() .. "/") then
    root = run({ "git", "worktree", "list", "--porcelain" }, { cwd = root }):match("^worktree ([^\n]+)")
  end
  return root
end

-- The source repo's working tree with untracked files, as a tree. `git add -A` runs on a copy of the index, so the
-- real one is never touched.
local function snapshot(root)
  local index = run({ "git", "rev-parse", "--path-format=absolute", "--git-path", "index" }, { cwd = root })
  local opts = { cwd = root, env = { GIT_INDEX_FILE = vim.fn.tempname() } }
  vim.uv.fs_copyfile(index, opts.env.GIT_INDEX_FILE)
  run({ "git", "add", "-A" }, opts)
  local tree = run({ "git", "write-tree" }, opts)
  os.remove(opts.env.GIT_INDEX_FILE)
  return tree
end

-- The review's base commit, its head (a commit, or a tree for the working tree), and the worktree's id.
local function resolve(root, m)
  local function git(...) return run({ "git", ... }, { cwd = root }) end
  local function commit(rev)
    local ok, sha = pcall(git, "rev-parse", "--verify", "--quiet", "--end-of-options", rev .. "^{commit}")
    if not ok then error(rev .. " is not a commit, and a review worktree starts from one", 0) end
    return sha
  end
  local name, pr = m:subcommand()
  if name == "pr" then
    local n = pr:get_one("number")
    if not (n and n:match("^[1-9]%d*$")) then error(USAGE, 0) end
    -- CodeDiff's own PR fetch finds GitHub, GitLab, and Azure DevOps refs and keeps them under its private refs.
    local done, err, revs = false, nil, nil
    local opts = { remote = pr:get_one("remote"), base = pr:get_one("base") }
    require("codediff.core.pull_request").fetch(tonumber(n), root, opts, function(e, r) done, err, revs = true, e, r end)
    if not vim.wait(300000, function() return done end) then error("fetching pull request #" .. n .. " stopped", 0) end
    if err then error(err, 0) end
    return git("merge-base", revs.base_revision, revs.head_revision), revs.head_revision, "pr-" .. n
  end

  local a, b = m:get_one("rev1"), m:get_one("rev2")
  if not a or vim.tbl_contains(commands.SUBCOMMANDS, a) then error(USAGE, 0) end
  local id = (table.concat({ a, b }, "_"):gsub("[^%w._-]", "-"))
  local from, to = a:match("^(.+)%.%.%.(.*)$")
  if from then
    if b then error(USAGE, 0) end
    to = to ~= "" and commit(to) or nil
    return git("merge-base", commit(from), to or commit("HEAD")), to or snapshot(root), id
  end
  return commit(a), b and commit(b) or snapshot(root), id
end

-- Makes `path` a working worktree of `root`. When tmp cleaning took all or part of it, git still keeps its HEAD and index
-- in the source repo, and `worktree repair` links a new directory to them, so the review progress comes back. The files
-- come back with the sync.
local function attach(root, path, base)
  local function linked()
    return vim.uv.fs_stat(path .. "/.git") and vim.system({ "git", "-C", path, "rev-parse" }):wait().code == 0
  end
  if linked() then return end
  vim.fn.delete(path, "rf")
  vim.fn.mkdir(path, "p")
  -- repair's exit status covers every worktree of the repo, so only this one's link is checked.
  vim.system({ "git", "worktree", "repair" }, { cwd = root }):wait()
  if not linked() then run({ "git", "worktree", "add", "-q", "--detach", path, base }, { cwd = root }) end
end

-- Brings the worktree at `path` to `base` and `head`, from whatever state an earlier run left.
local function sync(root, path, base, head)
  attach(root, path, base)
  local function git(args, stdin)
    return run(vim.list_extend({ "git", "--literal-pathspecs" }, args), { cwd = path, stdin = stdin })
  end
  -- No rename pairs, so a reviewed rename's deleted side is a path with its own progress.
  local function diff(...)
    return vim.split(git({ "diff", "--no-renames", "--name-only", "-z", ... }), "\0", { plain = true, trimempty = true })
  end
  -- Review progress is an index entry that differs from the old base (HEAD), on a path the change still touches and the
  -- base left alone. Every other entry follows the new base, so neither base-branch changes nor files a push dropped
  -- show up as unreviewed. A reviewed file the base did change starts over, because its entry holds the old base's lines.
  local keep, reviewed = {}, {}
  for _, p in ipairs(diff(base, head)) do keep[p] = true end
  for _, p in ipairs(diff("HEAD", base)) do keep[p] = nil end
  for _, p in ipairs(diff("--cached")) do reviewed[p] = keep[p] end
  local stale = vim.tbl_filter(function(p) return not reviewed[p] end, diff("--cached", base))
  if #stale > 0 then
    git({ "reset", "-q", base, "--pathspec-from-file=-", "--pathspec-file-nul" }, table.concat(stale, "\0"))
  end
  git({ "reset", "-q", "--soft", base })
  -- restore leaves untracked files, such as an added file a push dropped, so clean them first. The worktree is ours.
  git({ "clean", "-fdq" })
  git({ "restore", "--source=" .. head, "--worktree", "--", "." })
end

local function open(fargs)
  local m, perr = app:parse(fargs)
  if perr then error(tostring(perr) .. "\n" .. USAGE, 0) end
  local root = source_root(m:get_one("repo"))
  local base, head, id = resolve(root, m)
  -- The hash of the repo's path keeps two repos with the same name apart.
  local path = ("%s/%s-%s-%s"):format(review_dir(), vim.fs.basename(root), vim.fn.sha256(root):sub(1, 8), id)
  local ok, err = pcall(sync, root, path, base, head)
  if not ok then
    local partial = vim.uv.fs_stat(path .. "/.git") and "\n" .. path .. " is partly synced. :CodeReview again finishes it."
    error(err .. (partial or ""), 0)
  end

  local _, sub = m:subcommand()
  local pathspec = (sub or m):trailing()
  local status = run(vim.list_extend({ "git", "status", "--porcelain", "-uall", "--" }, pathspec), { cwd = path })
  local n = 0
  for line in vim.gsplit(status, "\n") do
    if line:sub(2, 2) ~= " " and line ~= "" then n = n + 1 end
  end
  -- --repo makes the worktree CodeDiff's git_root, so `-` writes to the worktree's index.
  local args = { "--repo", path }
  if m:get_flag("inline") then table.insert(args, "--inline") end
  if m:get_flag("side_by_side") then table.insert(args, "--side-by-side") end
  if #pathspec > 0 then vim.list_extend(vim.list_extend(args, { "--" }), pathspec) end
  vim.cmd.CodeDiff({ args = args })
  local msg = ("CodeReview %s: %d unreviewed file%s"):format(table.concat(fargs, " "), n, n == 1 and "" or "s")
  vim.api.nvim_echo({ { msg } }, true, {})
end

function M.open(fargs)
  local ok, err = pcall(open, fargs)
  if not ok then vim.notify("CodeReview: " .. err, vim.log.levels.ERROR) end
end

-- :CodeDiff's completion, less what :CodeReview rejects.
local REJECTED = { ["--staged"] = true, ["--cached"] = true, ["--exit-on-close"] = true, clean = true }
for _, s in ipairs(commands.SUBCOMMANDS) do REJECTED[s] = s ~= "pr" end

function M.complete(arg_lead, cmd_line)
  return vim.tbl_filter(function(c) return not REJECTED[c] end,
    commands.complete(arg_lead, (cmd_line:gsub("^%s*%S+", "CodeDiff"))))
end

return M
