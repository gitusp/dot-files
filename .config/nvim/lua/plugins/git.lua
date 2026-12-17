-- The commit hash on GitGraph row `row`. A connector row belongs to the commit row above it.
local function row_hash(row)
  if row % 2 == 0 then row = row - 1 end
  return vim.api.nvim_buf_get_lines(0, row - 1, row, false)[1]:match("%x%x%x%x%x%x%x+")
end

-- Opens the command line with `text` after the cursor, so the command name is typed in front of it. <C-u> drops the
-- '<,'> that `:` inserts from Visual mode. The keys go before any typeahead, so a name typed right after `.` lands there.
local function cmdline_with(text)
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(":<C-u> " .. text .. "<Home>", true, false, true), "ni", false)
end

return {
  {
    "tpope/vim-fugitive",
    config = function()
      -- Fugitive opens the file git edits (a commit message, a rebase todo) in a split, then fires FugitiveEditor. Git
      -- resumes when that buffer is deleted, in whatever window it is, so the split gives its buffer to a float. A split
      -- that is its tab's only window (:tab Git commit) stays, since closing it would close the tab, float and all.
      vim.api.nvim_create_autocmd("User", {
        pattern = "FugitiveEditor",
        callback = function()
          local split = vim.api.nvim_get_current_win()
          local tiled = vim.tbl_filter(function(win) return vim.api.nvim_win_get_config(win).relative == "" end,
            vim.api.nvim_tabpage_list_wins(0))
          if #tiled == 1 then return end
          local width = math.min(100, math.floor(vim.o.columns * 0.8))
          local height = math.floor(vim.o.lines * 0.6)
          vim.api.nvim_open_win(0, true, {
            relative = "editor",
            width = width,
            height = height,
            row = math.floor((vim.o.lines - height) / 2),
            col = math.floor((vim.o.columns - width) / 2),
            border = "rounded",
            title = " " .. vim.fn.expand("%:t") .. " ",
          })
          vim.api.nvim_win_close(split, false)
        end,
      })
    end,
  },
  {
    "esmuellert/codediff.nvim",
    cmd = "CodeDiff",
    -- Build the diff library locally and keep the file watcher on polling, so no prebuilt binary is downloaded.
    build = "./build.sh",
    init = function()
      vim.env.CODEDIFF_WATCHER_NO_AUTO_INSTALL = "1"
      vim.api.nvim_create_user_command("D", "CodeDiff <args>", { nargs = "*", desc = "CodeDiff" })
      vim.api.nvim_create_user_command("CodeReview", function(o) require("config.review").open(o.fargs) end, {
        nargs = "+",
        complete = function(...) return require("config.review").complete(...) end,
        desc = "Review a change in its own worktree, with :CodeDiff's arguments",
      })
    end,
    -- `-` stages hunks and selections (config.codediff_stage), so the file toggle moves to a key that `-` calls from the explorer.
    opts = { keymaps = { view = { toggle_stage = "<Plug>(CodeDiffToggleStage)" } } },
    config = function(_, opts)
      require("codediff").setup(opts)
      require("config.codediff_stage")
    end,
  },
  {
    "isakbm/gitgraph.nvim",
    lazy = true,
    cmd = "GitGraph",
    opts = {
      hooks = {
        on_select_commit = function(commit)
          vim.cmd(":vert Git show " .. commit.hash)
        end,
        on_select_range_commit = function(from, to)
          vim.cmd(":vert Git diff " .. from.hash .. " " .. to.hash)
        end,
      },
    },
    config = function(_, opts)
      require("gitgraph").setup(opts)
      vim.api.nvim_create_user_command("GitGraph", function()
        require("gitgraph").draw({}, { all = true, max_count = 5000 })
      end, {})
      vim.api.nvim_create_autocmd("FileType", {
        pattern = "gitgraph",
        callback = function(ev)
          vim.keymap.set("n", ".", function()
            local row, col = unpack(vim.api.nvim_win_get_cursor(0))
            local line = vim.api.nvim_get_current_line()
            -- Only a commit row lists refs, in its last (...).
            local paren = row % 2 == 1 and line:match(".*(%b())")
            local ps = paren and line:find(paren, 1, true)
            local in_parens = ps and col >= ps - 1 and col <= ps - 2 + #paren
            local target = in_parens and vim.fn.expand("<cWORD>"):gsub("[()]", "") or row_hash(row)
            if target and target ~= "" then cmdline_with(target) end
          end, { buffer = ev.buf, desc = "Command line with ref" })
          -- The selection's bottom row is the older end. Like git's ranges it is the base, so its own changes are left out.
          vim.keymap.set("x", ".", function()
            local top, bottom = vim.fn.line("v"), vim.fn.line(".")
            if top > bottom then top, bottom = bottom, top end
            local newest, oldest = row_hash(top), row_hash(bottom)
            if newest and oldest then cmdline_with(oldest .. "..." .. newest) end
          end, { buffer = ev.buf, desc = "Command line with commit range" })
        end,
      })
    end,
  },
}
