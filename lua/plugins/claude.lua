-- Commands <leader>at cycles through; the first one is the default.
-- claudecode.nvim reads terminal.defaults.terminal_cmd at every launch, so
-- switching it only affects the next session started (not one already open).
-- claudecode.nvim runs terminal_cmd directly (argv, no shell), so each entry
-- must be an executable on PATH (c2 is one, from home-manager), not a shell function.
-- config_dir: where its sessions live, for the session picker while no Claude
-- runs (c2 = `claude-as 2`, i.e. CLAUDE_CONFIG_DIR=~/.config/claude-2).
local claude_cmds = {
  { cmd = "claude" }, -- inherits CLAUDE_CONFIG_DIR
  { cmd = "c2", config_dir = vim.fs.joinpath(vim.env.XDG_CONFIG_HOME or "~/.config", "claude-2") },
}
local claude_cmd_idx = 1

local function toggle_claude_cmd()
  claude_cmd_idx = claude_cmd_idx % #claude_cmds + 1
  local cmd = claude_cmds[claude_cmd_idx].cmd
  require("claudecode.terminal").defaults.terminal_cmd = cmd
  vim.notify("Claude command: " .. cmd, vim.log.levels.INFO, { title = "claudecode" })
end

-- Session switching without restarting Claude (lua/claude_send/sessions.lua):
-- <leader>ap picks a session of this project and types `/resume <id>` into the
-- running Claude; <leader>an types `/clear`. In visual mode both then send the
-- selection to that session. With no Claude running they launch it.
-- In the picker, <C-g> toggles between this project's sessions and all projects'
-- (one of another project restarts Claude in that project's directory).
local function pick_claude_session()
  require("claude_send").sessions.pick({ config_dir = claude_cmds[claude_cmd_idx].config_dir })
end

local function new_claude_session()
  require("claude_send").sessions.new_session()
end

-- Zoom: move Claude to its own tab, and back to the side split.
-- The split is closed because Neovim sizes a terminal for its widest window, so
-- a split left open would be cut off. <C-PageUp>/<C-PageDown> change tabs.
-- t:claude_zoom, in the zoom tab, is the tab it was zoomed from.

---The tab Claude is zoomed in, or nil.
local function claude_zoom_tab()
  for _, tab in ipairs(vim.api.nvim_list_tabpages()) do
    if vim.t[tab].claude_zoom then return tab end
  end
end

---Close the zoom tab (Claude keeps running, hidden) and go back to the tab it
---was zoomed from: a bare :tabclose would go to the next one.
---@return boolean closed false when Claude isn't zoomed
local function close_claude_zoom()
  local tab = claude_zoom_tab()
  if not tab then return false end
  local origin = vim.t[tab].claude_zoom
  if vim.api.nvim_tabpage_is_valid(origin) then
    vim.api.nvim_set_current_tabpage(origin)
  elseif #vim.api.nvim_list_tabpages() == 1 then
    vim.cmd.tabnew() -- the last tab can't be closed
  end
  vim.cmd.tabclose(vim.api.nvim_tabpage_get_number(tab))
  return true
end

local function toggle_claude_zoom()
  if vim.t.claude_zoom then
    close_claude_zoom()
    vim.cmd.ClaudeCodeOpen()
  elseif #vim.api.nvim_tabpage_list_wins(0) > 1 then
    local split = vim.api.nvim_get_current_win()
    local origin = vim.api.nvim_get_current_tabpage()
    vim.cmd("tab split")
    vim.t.claude_zoom = origin
    vim.api.nvim_win_close(split, false)
    vim.cmd.startinsert()
  end
end

-- Show/hide Claude; zoomed, hiding it closes its tab. claudecode.nvim doesn't
-- know the zoom window: its own toggle would add a split.
local function toggle_claude()
  if close_claude_zoom() then return end
  -- Leave terminal mode first: wiping the terminal buffer while still in
  -- terminal mode segfaults Neovim 0.12.
  vim.api.nvim_feedkeys(vim.keycode([[<C-\><C-n><cmd>ClaudeCode<cr>]]), "n", false)
end

-- Focus Claude, or hide it when focused, like :ClaudeCodeFocus, which would
-- also add a split when zoomed.
local function focus_claude()
  if vim.t.claude_zoom and vim.bo.filetype == "claudecode" then
    close_claude_zoom()
  elseif claude_zoom_tab() then
    require("claude_send.sinks.claudecode").focus()
  else
    vim.cmd.ClaudeCodeFocus()
  end
end

-- send menu and pickers (lua/claude_send): see the keys below and :ClaudeSend
local function send(fn)
  return function() require("claude_send")[fn]() end
end

---@type LazySpec
local M = {
  "coder/claudecode.nvim",
  dependencies = { "folke/snacks.nvim" },
  config = function(_, opts)
    require("claudecode").setup(opts)
    require("claude_send").setup({ picker = "fzf", sink = "claudecode" })
  end,
  ---@type PartialClaudeCodeConfig
  opts = {
    terminal_cmd = claude_cmds[1].cmd,
    terminal = { split_width_percentage = 0.45 },
    -- No "In <file>" / "N lines selected" in Claude: context is sent explicitly
    -- (lua/claude_send). Tracking also reported fzf-lua's picker terminal as the
    -- current file ("In sh") after <M-s>. Diffs and diagnostics still go over the IDE link.
    track_selection = false,
    -- TMUX/TERM_PROGRAM are inherited from the tmux Neovim runs in: Claude then
    -- wraps its terminal queries (OSC 11 background color) in tmux DCS
    -- passthrough, which Neovim's :terminal doesn't understand and prints as
    -- `11;?`. Its real terminal is Neovim, so hide tmux from it.
    -- VISUAL: Ctrl-G edits the prompt in a nested Neovim running only mini.lua
    -- (--clean: otherwise this config's plugin/ and ftplugin/ would still load).
    env = {
      TMUX = "",
      TERM_PROGRAM = "",
      VISUAL = "nvim --clean -u " .. vim.fs.joinpath(vim.fn.stdpath("config"), "mini.lua"),
    },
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
    "ClaudeSend",
  },
  keys = {
    { "<leader>a",  nil,                              desc = "AI/Claude Code" },
    { "<leader>ac", toggle_claude,                    desc = "Toggle Claude" },
    { "<leader>af", focus_claude,                     desc = "Focus Claude" },
    { "<leader>ar", "<cmd>ClaudeCode --resume<cr>",   desc = "Resume Claude" },
    { "<leader>aC", "<cmd>ClaudeCode --continue<cr>", desc = "Continue Claude" },
    { "<leader>am", "<cmd>ClaudeCodeSelectModel<cr>", desc = "Select Claude model" },
    { "<leader>at", toggle_claude_cmd,                desc = "Toggle Claude launch command" },
    { "<leader>ab", "<cmd>ClaudeCodeAdd %<cr>",       desc = "Add current buffer" },
    -- send menu: cursor/selection, the buffer's functions, files…, prompts
    { "<leader>as", send("menu"),                     mode = { "n", "v" },                  desc = "Send to Claude (menu)" },
    { "<leader>aF", send("files"),                    desc = "Send files to Claude" },
    -- the same while typing in Claude: lists what's in the window beside it, pastes at Claude's cursor
    { "<M-s>",      [[<C-\><C-n><cmd>lua require("claude_send").menu()<cr>]], mode = "t", ft = "claudecode", desc = "Send to Claude (menu)" },
    { "<leader>ap", pick_claude_session,              mode = { "n", "v" },                  desc = "Pick Claude session (send selection)" },
    { "<leader>an", new_claude_session,               mode = { "n", "v" },                  desc = "New Claude session (send selection)" },
    { "<leader>aS", new_claude_session,               mode = "v",                           desc = "Send to new Claude session" },
    -- prompt templates with {this}, {function}, {diagnostics}... (lua/claude_send/context.lua)
    { "<leader>ai", send("prompts"),                  mode = { "n", "v" },                  desc = "Claude prompt template" },
    {
      "<leader>as",
      "<cmd>ClaudeCodeTreeAdd<cr>",
      desc = "Add file",
      ft = { "NvimTree", "neo-tree", "oil", "minifiles", "netrw", "snacks_picker_list" },
    },
    -- Diff management
    { "<leader>aa", "<cmd>ClaudeCodeDiffAccept<cr>",        desc = "Accept diff" },
    { "<leader>ad", "<cmd>ClaudeCodeDiffDeny<cr>",          desc = "Deny diff" },
    { "<M-h>",      toggle_claude,                          mode = "t",          desc = "Hide Claude (closes its zoom tab)" },
    { "<C-]>",      toggle_claude_zoom,                     mode = { "n", "t" }, desc = "Zoom Claude in a tab",       ft = "claudecode" },
    { "<M-q>",      [[<C-\><C-n><cmd>ClaudeCodeClose<cr>]], mode = "t",          desc = "Close claude from terminal", ft = "claudecode" },
  },
}

return M
