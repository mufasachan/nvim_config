local M = { "folke/snacks.nvim" }
M.priority = 1000
M.lazy = false

---@type snacks.Config
M.opts = {
  input = { enabled = true },
  -- Only used as vim.ui.select (dap configs, code actions, ...; fzf-lua stays the
  -- main picker). The native fallback is inputlist(), which noice renders broken
  -- on nvim >= 0.11: it only merges the first cmdline_show into its confirm view,
  -- so the prompt pops up behind the list once you type a digit.
  picker = { enabled = true, ui_select = true },
  terminal = { enabled = true },
  words = { enabled = true },
}

M.keys = {
  { "]]", function() Snacks.words.jump(vim.v.count1) end,  desc = "Next reference" },
  { "[[", function() Snacks.words.jump(-vim.v.count1) end, desc = "Prev reference" },
}

return M
