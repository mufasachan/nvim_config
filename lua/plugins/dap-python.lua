local M = { "mfussenegger/nvim-dap-python" }
M.dependencies = { "mfussenegger/nvim-dap" }
M.ft = "python"

-- Step into library/stdlib code too, not only the project's own code.
local explore = { config = { justMyCode = false } }

M.keys = {
  { "<Leader>dt", function() require("dap-python").test_method(explore) end, ft = "python", desc = "Debug nearest test" },
  { "<Leader>dC", function() require("dap-python").test_class(explore) end,  ft = "python", desc = "Debug test class" },
  { "<Leader>ds", function() require("dap-python").debug_selection() end,    ft = "python", mode = "x", desc = "Debug selection" },
}

M.config = function()
  local dap_python = require("dap-python")
  -- `debugpy-adapter` comes from home-manager (dotfiles/home/neovim.nix). The debuggee
  -- python is resolved from $VIRTUAL_ENV or ./.venv, so projects don't need debugpy.
  dap_python.setup("debugpy-adapter")
  dap_python.test_runner = "pytest"

  for _, config in ipairs(require("dap").configurations.python) do
    config.justMyCode = false
  end
end

return M
