return {
  {
    'projekt0n/github-nvim-theme',
      name = 'github-theme',
      lazy = false,
      priority = 1000,
      config = function()
        local theme = 'github_light'
        local spec = require('github-theme.spec').load(theme)
        local Color = require('github-theme.lib.color')
        local is_light = spec.palette.meta.light
        local dim_bg = Color(spec.bg1):shade(is_light and -0.05 or 0.06):to_css()
        local opts = {
          DiffAdd = { bg = spec.diff.add },
          DiffChange = { bg = spec.diff.change },
          DiffDelete = { bg = spec.diff.delete },
          NormalNC = { bg = dim_bg },
        }

        require('github-theme').setup({
          groups = {
            github_light = opts,
            github_dark = opts,
            github_dark_dimmed = opts,
          },
        })

        -- github-theme links @markup.link.label to Special, which drops the underline that nvim's
        -- default colorscheme gives markdown link text. Add it back, for markdown only.
        vim.api.nvim_create_autocmd('ColorScheme', {
          callback = function()
            local hl = vim.api.nvim_get_hl(0, { name = '@markup.link.label', link = false })
            hl.underline = true
            vim.api.nvim_set_hl(0, '@markup.link.label.markdown_inline', hl)
          end,
        })

        vim.cmd('colorscheme ' .. theme)
      end,
  },
  {
    'nvim-lualine/lualine.nvim',
      dependencies = {
        'nvim-tree/nvim-web-devicons',
        'gitusp/gh-run-status.nvim',
      },
      config = function()
        local get_gh_run_status = require('gh-run-status').create_getter()
        local function gh_run_status()
          local status, conclusion = get_gh_run_status(vim.fn.getcwd())
          if not status then
            return ""
          end

          -- See https://docs.github.com/en/pull-requests/collaborating-with-pull-requests/collaborating-on-repositories-with-code-quality-features/about-status-checks#check-statuses-and-conclusions
          if status == "completed" then
            if conclusion == "success" or conclusion == "neutral" or conclusion == "skipped" then
              return "✓"
            else
              return "✗"
            end
          elseif status == "expected" or status == "in_progress" or status == "pending" or status == "queued" or status == "requested" or status == "waiting" then
            return "⏱"
          else
            return "✗"
          end
        end

        local agent_icons = {
          claude = '\u{F06C4}', -- nf-md-asterisk
          codex = '\u{F02D9}',  -- nf-md-hexagon_outline
        }

        -- A tab is labelled after its active window, so prefix the label with that window's cwd
        -- (:lcd, else :tcd, else global).
        local function tab_label(name, tab)
          local dir = vim.fn.getcwd(vim.fn.tabpagewinnr(tab.tabnr), tab.tabnr)
          if tab.buftype == 'terminal' and agent_icons[name] then
            name = agent_icons[name] .. ' ' .. name
          end
          return vim.fn.fnamemodify(dir, ':~:t'):gsub('%%', '%%%%') .. ': ' .. name
        end

        require('lualine').setup({
          options = {
            -- Keep Neovim's default: show the tabline only when there are 2+ tabs.
            always_show_tabline = false,
          },
          sections = {
            lualine_b = { 'branch', gh_run_status, 'diff', 'diagnostics' },
          },
          tabline = {
            lualine_a = {
              {
                'tabs',
                mode = 2,
                fmt = tab_label,
                -- Tabs are alone on the tabline, so let them use the full width (default: 1/3).
                max_length = function() return vim.o.columns end,
              },
            },
          },
        })
      end,
  },
}
