return {
  {
    'haya14busa/vim-edgemotion',
    keys = {
      { "<C-j>", "<Plug>(edgemotion-j)", mode = { "n", "x", "o" }, desc = "Move to edge below" },
      { "<C-k>", "<Plug>(edgemotion-k)", mode = { "n", "x", "o" }, desc = "Move to edge above" },
    },
  },
  {
    'stevearc/oil.nvim',
    dependencies = { "nvim-tree/nvim-web-devicons" },
    lazy = false,
    opts = {
      delete_to_trash = true,
      skip_confirm_for_simple_edits = true,
      view_options = {
        show_hidden = true,
      },
      keymaps = {
        ["cd"] = { "actions.cd", opts = { scope = "win" }, mode = "n" },
        ["."] = { "actions.open_cmdline", opts = { shorten_path = true } },
        ["gy"] = { "actions.yank_entry", opts = { modify = ":~:." } },
        ["_"] = false,
        ["<C-p>"] = false,
        ["K"] = "actions.preview",
      },
    },
  },
  {
    'stevearc/aerial.nvim',
    dependencies = {
      "nvim-treesitter/nvim-treesitter",
      "nvim-tree/nvim-web-devicons",
    },
    keys = {
      { "<leader>o", "<cmd>AerialToggle!<CR>", desc = "Toggle outline (aerial)" },
    },
    opts = {},
  },
  {
    'stevearc/quicker.nvim',
    event = "FileType qf",
    ---@module "quicker"
    ---@type quicker.SetupOptions
    opts = {
      keys = {
        {
          ">",
          function()
            require("quicker").expand({ before = 2, after = 2, add_to_existing = true })
          end,
          desc = "Expand quickfix context",
        },
        {
          "<",
          function()
            require("quicker").collapse()
          end,
          desc = "Collapse quickfix context",
        },
      },
    },
  },
}
