local M = { "folke/snacks.nvim" }
M.priority = 1000
M.lazy = false

---@type snacks.Config
M.opts = {
  input = { enabled = true },
  terminal = { enabled = true },
}

return M
