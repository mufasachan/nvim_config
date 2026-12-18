local M = { "MeanderingProgrammer/render-markdown.nvim" }
M.name = "render-markdown"

M.dependencies = { "treesitter", "nvim-tree/nvim-web-devicons" }
M.opts = {
  latex = { position = "above" },
  completions = { lsp = { enabled = true } },
  file_types = { "markdown" },
  html = { enabled = true, comment = { conceal = false } },
}

return M
