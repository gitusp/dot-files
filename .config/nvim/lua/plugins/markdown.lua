return {
  {
    "davidmh/mdx.nvim",
    dependencies = {"nvim-treesitter/nvim-treesitter"}
  },
  {
    "gitusp/markdown-style.nvim",
    main = "markdown_style",
    opts = {},
    config = function(_, opts)
      local markdown_style = require("markdown_style")
      markdown_style.setup(opts)
      -- K shows the image under the cursor at its natural size, and is the built-in K elsewhere.
      vim.api.nvim_create_autocmd("FileType", {
        pattern = "markdown",
        callback = function(args)
          vim.keymap.set("n", "K", function()
            if not markdown_style.show_image() then
              vim.cmd("normal! K")
            end
          end, { buffer = args.buf, desc = "Show the image under the cursor" })
        end,
      })
    end,
  },
  -- Also draws image files that are opened on their own.
  { "gitusp/image-preview.nvim", main = "image_preview", opts = {} },
}
