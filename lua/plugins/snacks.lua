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

-- Registered with treesitter-textobjects' repeatable_move so `;`/`,` repeat it
-- (`;` = next reference, `,` = previous, like after `f`).
local function words_jump(forward)
  return function()
    local rm = require("nvim-treesitter-textobjects.repeatable_move")
    rm.make_repeatable_move(function(opts)
      Snacks.words.jump(opts.forward and vim.v.count1 or -vim.v.count1)
    end)({ forward = forward })
  end
end

M.keys = {
  { "]]", words_jump(true),  desc = "Next reference" },
  { "[[", words_jump(false), desc = "Prev reference" },
}

return M
