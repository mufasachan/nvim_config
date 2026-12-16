local M = { "igorlfs/nvim-dap-view" }
M.dependencies = { "mfussenegger/nvim-dap" }
M.version = "1.*"
-- Must be loaded before a session starts: its listeners set up the console tab's keymaps
-- (and auto_toggle). Without this, `keys` below would make lazy.nvim defer loading.
M.lazy = false

---@module 'dap-view'
---@type dapview.Config
M.opts = {
  -- open on session start, never auto-close: the console tab (pytest output) stays readable
  auto_toggle = "open",
  winbar = {
    -- "console" merges the terminal into the panel as a tab instead of a separate split
    sections = { "scopes", "watches", "repl", "console", "threads", "breakpoints", "exceptions" },
    default_section = "scopes",
  },
  windows = { position = "right", size = 0.4 },
}

--- Focus a section, opening the panel first if it isn't shown in the current tab.
---@param view string a section name from `winbar.sections`
local function focus(view)
  return function()
    local dapview = require("dap-view")
    local is_open = vim.iter(vim.api.nvim_tabpage_list_wins(0)):any(function(win)
      return vim.w[win].dapview_win == true -- marker dap-view sets on its panel window
    end)
    if not is_open then dapview.open() end
    dapview.jump_to_view(view)
  end
end

M.keys = {
  { "<Leader>duu", function() require("dap-view").toggle() end, desc = "Toggle" },
  { "<Leader>dus", focus("threads"),                            desc = "Focus Stacks" },
  { "<Leader>duv", focus("scopes"),                             desc = "Focus Variables" },
  { "<Leader>duw", focus("watches"),                            desc = "Focus Watches" },
  {
    "<Leader>dur",
    function()
      focus("repl")()
      -- only if the jump succeeded (dap's REPL buffer has filetype "dap-repl"); `!` puts the cursor after the prompt
      if vim.bo.filetype == "dap-repl" then vim.cmd.startinsert({ bang = true }) end
    end,
    desc = "Focus REPL",
  },
  { "<Leader>dut", focus("console"),                                         desc = "Focus Terminal" },
  { "<Leader>dub", focus("breakpoints"),                                     desc = "Focus Breakpoints" },
  { "<Leader>dw",  ":DapViewWatch<CR>",                                      mode = { "n", "x" },         desc = "Watch expression" },
  { "<Leader>dh",  "<CMD>DapViewHover<CR>",                                  desc = "Hover value" },
  { "<Leader>dv",  function() require("dap-view").virtual_text_toggle() end, desc = "Toggle virtual text" },
}

return M
