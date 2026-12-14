---@type LazySpec
local M = {
  "NeogitOrg/neogit",
  lazy = true,
  dependencies = {
    "esmuellert/codediff.nvim",
    "m00qek/baleia.nvim",
    "ibhagwan/fzf-lua", -- optional
  },
  cmd = "Neogit",
  keys = {
    { "<leader>L", "<cmd>Neogit<cr>", desc = "Show Neogit UI" }
  }
}
return M
