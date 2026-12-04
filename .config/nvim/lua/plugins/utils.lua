return {
  {
    'haya14busa/vim-edgemotion',
    keys = {
      { "<C-j>", "<Plug>(edgemotion-j)", mode = { "n", "x", "o" }, desc = "Move to edge below" },
      { "<C-k>", "<Plug>(edgemotion-k)", mode = { "n", "x", "o" }, desc = "Move to edge above" },
    },
  },
  { 'tpope/vim-dadbod' },
  { 'tpope/vim-dotenv',
      config = function()
        vim.cmd("try | Dotenv .env.local | catch | endtry")
      end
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
        ["g~"] = {
          callback = function() require("oil").open("~") end,
          desc = "Open home directory",
        },
        ["gw"] = "actions.open_cwd",
        ["_"] = false,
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
  {
    'stevearc/overseer.nvim',
    event = "VeryLazy",
    opts = {},
  },
}
