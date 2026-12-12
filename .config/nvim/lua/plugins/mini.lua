return {
  {
    "nvim-mini/mini.nvim",
    -- Load before any buffer: mini.pairs skips its <BS>/<CR> maps when a buffer map (markdown-list) already exists
    lazy = false,
    config = function()
      require("mini.pairs").setup()
      require("mini.operators").setup({
        exchange = { prefix = "cx" },
        evaluate = { prefix = "g=" },
        multiply = { prefix = "" },
        replace  = { prefix = "" },
        sort     = { prefix = "" },
      })
      vim.keymap.del("x", "cx")
      vim.keymap.set("x", "X", "<cmd>lua MiniOperators.exchange('visual')<cr>")
      require("mini.surround").setup({
        mappings = {
          add = 'ys',
          delete = 'ds',
          find = '',
          find_left = '',
          highlight = '',
          replace = 'cs',
          update_n_lines = '',
          suffix_last = '',
          suffix_next = '',
        },
      })
      vim.keymap.del('x', 'ys')
      vim.keymap.set('x', 'S', [[:<C-u>lua MiniSurround.add('visual')<CR>]], { silent = true, desc = 'Surround visual' })
      local gen_ai_spec = require("mini.extra").gen_ai_spec
      require("mini.ai").setup({
        custom_textobjects = {
          g = gen_ai_spec.buffer(),
        },
      })
      require("mini.indentscope").setup()
      -- No default maps: gh/gH would shadow Select mode, and ]c/[c below cover hunk navigation.
      require("mini.diff").setup({
        mappings = { apply = "", reset = "", textobject = "", goto_first = "", goto_prev = "", goto_next = "", goto_last = "" },
      })
      for key, direction in pairs({ ["]c"] = "next", ["[c"] = "prev" }) do
        vim.keymap.set("n", key, function()
          if vim.wo.diff or not MiniDiff.get_buf_data() then
            vim.cmd.normal({ vim.v.count1 .. key, bang = true })
          else
            MiniDiff.goto_hunk(direction)
          end
        end, { desc = "Git " .. direction .. " hunk" })
      end
      require("config.pick")
    end,
  },
}
