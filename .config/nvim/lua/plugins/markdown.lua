return {
  {
    "davidmh/mdx.nvim",
    dependencies = {"nvim-treesitter/nvim-treesitter"}
  },
  { "gitusp/markdown-style.nvim", main = "markdown_style", opts = {} },
  -- Also draws image files that are opened on their own.
  { "gitusp/image-preview.nvim", main = "image_preview", opts = {} },
}
