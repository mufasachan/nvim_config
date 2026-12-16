-- Open files from :terminal buffers (Claude Code's Ctrl-G, git commit, ...) in
-- this Neovim instead of a nested one, so completion sees every open buffer.
-- Must not be lazy-loaded: the nested (guest) nvim needs it at startup.

-- Window the guest was opened from (the Claude terminal), restored on close.
local origin_win

---@type LazySpec
local M = {
  "willothy/flatten.nvim",
  lazy = false,
  priority = 1001,
  ---@type Flatten.PartialConfig
  opts = {
    window = {
      -- split the window we are in (the Claude terminal), so `:wq` closes
      -- only the prompt and leaves the layout untouched
      open = "split",
    },
    -- a bare `nvim` typed in a terminal still starts a nested instance
    nest_if_no_args = true,
    hooks = {
      -- runs in the guest; CLAUDE_FLATTEN_WAIT is set for the Claude terminal
      -- only (see plugins/claude.lua), so Claude waits until you close the prompt
      should_block = function()
        return vim.env.CLAUDE_FLATTEN_WAIT == "1"
      end,
      post_open = function(ctx)
        origin_win = ctx.is_blocking and vim.fn.win_getid(vim.fn.winnr("#")) or nil
      end,
      -- back to the Claude terminal, in terminal mode, once the prompt is closed
      block_end = function()
        local win = origin_win
        origin_win = nil
        vim.schedule(function()
          if win and vim.api.nvim_win_is_valid(win) then
            vim.api.nvim_set_current_win(win)
            if vim.bo[vim.api.nvim_win_get_buf(win)].buftype == "terminal" then
              vim.cmd.startinsert()
            end
          end
        end)
      end,
    },
  },
}

return M
