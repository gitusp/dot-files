local Config = require("lazy.core.config")
local Git = require("lazy.manage.git")
local Lock = require("lazy.manage.lock")

local function fail(title, lines)
  if #lines > 0 then
    error(title .. ":\n" .. table.concat(lines, "\n"), 0)
  end
end

local function check_lock(title)
  local wrong = {}
  for name, plugin in pairs(Config.plugins) do
    local lock, head = Lock.get(plugin), plugin._.installed and Git.info(plugin.dir)
    if lock and head and lock.commit ~= head.commit then
      wrong[#wrong + 1] = ("%s: lockfile %s, installed %s"):format(name, lock.commit, head.commit)
    end
  end
  fail(title, wrong)
end

local function check_tasks(title)
  local failed = {}
  for name, plugin in pairs(Config.plugins) do
    for _, task in ipairs(plugin._.tasks or {}) do
      if task:has_errors() then
        failed[#failed + 1] = ("%s %s: %s"):format(name, task.name, task:status() or "")
      end
    end
  end
  fail(title, failed)
end

local function read_updates(path)
  local updates = {}
  for line in io.lines(path) do
    local u = vim.json.decode(line)
    updates[u.name] = u
  end
  return updates
end

-- Build hooks that return before their work ends. Headless Nvim quits as soon as restore returns and cuts them off, so
-- apply skips them in restore and runs these instead, which block until the work ends.
local blocking_builds = {
  ["nvim-treesitter"] = function()
    assert(require("nvim-treesitter").update():wait(10 * 60 * 1000), "parser update did not finish")
  end,
}

local ops = {}

function ops.fetch()
  check_lock("installed plugins differ from " .. Config.options.lockfile)
  require("lazy.manage").check({ wait = true, show = false })
  check_tasks("fetch failed")
  local names = vim.tbl_keys(Config.plugins)
  table.sort(names)
  local lines = {}
  for _, name in ipairs(names) do
    local plugin = Config.plugins[name]
    local head = plugin.url and plugin._.installed and not plugin._.is_local and Git.info(plugin.dir)
    if head then
      lines[#lines + 1] = vim.json.encode({
        name = name,
        dir = plugin.dir,
        url = plugin.url,
        from = head.commit,
        to = plugin._.updates and plugin._.updates.to.commit or head.commit,
        build = plugin.build ~= nil and vim.inspect(plugin.build) or vim.NIL,
      })
    end
  end
  local f = assert(io.open(vim.env.OUT, "w"))
  f:write(table.concat(lines, "\n"), #lines > 0 and "\n" or "")
  f:close()
end

function ops.apply()
  local updates = read_updates(vim.env.UPDATES)
  local names = vim.split(vim.env.NAMES, " ", { trimempty = true })
  check_lock("installed plugins differ from " .. Config.options.lockfile)
  Lock.load()
  for _, name in ipairs(names) do
    local u = assert(updates[name], name .. " is not in " .. vim.env.UPDATES)
    local lock = assert(Lock.lock[name], name .. " is not in the lockfile")
    assert(lock.commit == u.from or lock.commit == u.to, name .. " is at neither reviewed commit: " .. lock.commit)
    lock.commit = u.to
  end
  -- Restore ends by rewriting Lock from the installed commits, so the check after it compares against this copy.
  local want = {}
  for name, plugin in pairs(Config.plugins) do
    want[name] = Lock.get(plugin) and Lock.get(plugin).commit
  end
  for _, name in ipairs(names) do
    if blocking_builds[name] then
      Config.plugins[name].build = false
    end
  end
  -- Restore reads the lockfile through Lock, which now holds the reviewed commits in memory.
  require("lazy").restore({ wait = true, show = false, plugins = names })
  check_tasks("restore failed")
  local wrong = {}
  for name, commit in pairs(want) do
    local plugin = Config.plugins[name]
    local head = plugin._.installed and Git.info(plugin.dir)
    if head and head.commit ~= commit then
      wrong[#wrong + 1] = ("%s: want %s, installed %s"):format(name, commit, head.commit)
    end
  end
  fail("installed plugins differ from the reviewed commits", wrong)
  for _, name in ipairs(names) do
    if blocking_builds[name] then
      blocking_builds[name]()
    end
  end
end

assert(ops[vim.env.OP or ""], "OP must be fetch or apply")()
