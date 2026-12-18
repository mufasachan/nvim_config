-- :checkhealth claude_send
local M = {}

function M.check()
  local h = vim.health
  local options = require("claude_send.config").options

  h.start("claude_send")
  if vim.fn.has("nvim-0.11") == 1 then h.ok("Neovim >= 0.11") else h.error("Neovim >= 0.11 required") end

  local picker = options.picker
  local found = {
    fzf = pcall(require, "fzf-lua"),
    snacks = (function()
      local ok, s = pcall(require, "snacks")
      return ok and s.picker ~= nil
    end)(),
  }
  if type(picker) == "table" then
    h.ok("picker: custom adapter")
  elseif picker and picker ~= "select" and not found[picker] then
    h.error(("picker = %q but it is not installed"):format(picker))
  else
    h.ok("picker: " .. (picker or (found.fzf and "fzf (auto)") or (found.snacks and "snacks (auto)") or "select (auto)"))
  end

  if options.sink == "claudecode" then
    if pcall(require, "claudecode") then h.ok("sink: claudecode.nvim") else h.error("sink: claudecode.nvim is not installed") end
  else
    h.ok("sink: " .. (type(options.sink) == "table" and "custom adapter" or tostring(options.sink)))
  end

  if pcall(require, "nvim-treesitter-textobjects") then
    h.ok("nvim-treesitter-textobjects: functions found without LSP")
  else
    h.warn("nvim-treesitter-textobjects not installed: without a language server, no functions are listed")
  end

  if vim.uv.fs_stat("/proc/self/environ") then
    h.ok("/proc: the agent's cwd and the Claude sessions are found")
  else
    h.warn("no /proc (not Linux): @-mentions are relative to Neovim's cwd, and the session picker does not work")
  end
end

return M
