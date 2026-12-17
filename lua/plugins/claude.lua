-- Commands <leader>at cycles through; the first one is the default.
-- claudecode.nvim reads terminal.defaults.terminal_cmd at every launch, so
-- switching it only affects the next session started (not one already open).
-- claudecode.nvim runs terminal_cmd directly (argv, no shell), so each entry
-- must be an executable on PATH (c2 is one, from home-manager), not a shell function.
local claude_cmds = { "claude", "c2" }
local claude_cmd_idx = 1

local function toggle_claude_cmd()
  claude_cmd_idx = claude_cmd_idx % #claude_cmds + 1
  local cmd = claude_cmds[claude_cmd_idx]
  require("claudecode.terminal").defaults.terminal_cmd = cmd
  vim.notify("Claude command: " .. cmd, vim.log.levels.INFO, { title = "claudecode" })
end

---@type LazySpec
local M = {
  "coder/claudecode.nvim",
  dependencies = { "folke/snacks.nvim" },
  config = true,
  ---@type PartialClaudeCodeConfig
  opts = {
    terminal_cmd = claude_cmds[1],
    terminal = { split_width_percentage = 0.45 },
    -- Ctrl-G opens the prompt in this Neovim (flatten.nvim) and blocks until closed
    env = { CLAUDE_FLATTEN_WAIT = "1" },
  },
  cmd = {
    "ClaudeCode",
    "ClaudeCodeFocus",
    "ClaudeCodeSelectModel",
    "ClaudeCodeAdd",
    "ClaudeCodeSend",
    "ClaudeCodeTreeAdd",
    "ClaudeCodeStatus",
    "ClaudeCodeStart",
    "ClaudeCodeStop",
    "ClaudeCodeOpen",
    "ClaudeCodeClose",
    "ClaudeCodeDiffAccept",
    "ClaudeCodeDiffDeny",
    "ClaudeCodeCloseAllDiffs",
  },
  keys = {
    { "<leader>a",  nil,                              desc = "AI/Claude Code" },
    { "<leader>ac", "<cmd>ClaudeCode<cr>",            desc = "Toggle Claude" },
    { "<leader>af", "<cmd>ClaudeCodeFocus<cr>",       desc = "Focus Claude" },
    { "<leader>ar", "<cmd>ClaudeCode --resume<cr>",   desc = "Resume Claude" },
    { "<leader>aC", "<cmd>ClaudeCode --continue<cr>", desc = "Continue Claude" },
    { "<leader>am", "<cmd>ClaudeCodeSelectModel<cr>", desc = "Select Claude model" },
    { "<leader>at", toggle_claude_cmd,                desc = "Toggle Claude launch command" },
    { "<leader>ab", "<cmd>ClaudeCodeAdd %<cr>",       desc = "Add current buffer" },
    { "<leader>as", "<cmd>ClaudeCodeSend<cr>",        mode = "v",                           desc = "Send to Claude" },
    {
      "<leader>as",
      "<cmd>ClaudeCodeTreeAdd<cr>",
      desc = "Add file",
      ft = { "NvimTree", "neo-tree", "oil", "minifiles", "netrw", "snacks_picker_list" },
    },
    -- Diff management
    { "<leader>aa", "<cmd>ClaudeCodeDiffAccept<cr>",        desc = "Accept diff" },
    { "<leader>ad", "<cmd>ClaudeCodeDiffDeny<cr>",          desc = "Deny diff" },
    -- Leave terminal mode first: wiping the terminal buffer while still in
    -- terminal mode (a bare <cmd> tmap) segfaults Neovim 0.12.
    { "<M-h>",      [[<C-\><C-n><cmd>ClaudeCode<cr>]],      mode = "t" },
    { "<M-S-h>",    [[<C-\><C-n><C-w><C-w>]],               mode = "t" },
    { "<M-q>",      [[<C-\><C-n><cmd>ClaudeCodeClose<cr>]], mode = "t",          desc = "Close claude from terminal", ft = "claudecode" },
  },
}

return M
