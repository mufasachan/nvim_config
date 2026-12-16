---@type LazySpec
local M = {
  {
    "folke/lazydev.nvim",
    ft = "lua",
    opts = {
      library = {
        { path = "${3rd}/luv/library", words = { "vim%.uv" } },
        { path = "lazy.nvim",          words = { "LazySpec" } },
        { path = "snacks.nvim",        words = { "snacks.Config" } },
        { path = "claudecode.nvim",    words = { "PartialClaudeCodeConfig" } }
      }
    }
  },
}
return M
