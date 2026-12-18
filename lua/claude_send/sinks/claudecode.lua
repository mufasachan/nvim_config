-- Sink: the Claude Code terminal of claudecode.nvim (native or snacks provider).
local M = {}

local function term() return require("claudecode.terminal") end

---The running Claude terminal's job channel, or nil.
function M.channel()
  local ok, t = pcall(term)
  if not ok then return nil end
  local buf = t.get_active_terminal_bufnr()
  if not buf or not vim.api.nvim_buf_is_valid(buf) then return nil end
  local chan = vim.bo[buf].channel
  if not chan or chan == 0 or vim.fn.jobwait({ chan }, 0)[1] ~= -1 then return nil end
  return chan
end

function M.running()
  return M.channel() ~= nil
end

---@param args string? arguments for claude (`--resume <id>`)
---@param cwd string? where to run it (default: claudecode's)
function M.launch(args, cwd)
  local t = term()
  -- open() drops a `cwd` override (it only takes keys whose default is non-nil),
  -- so set the default for this launch only
  local prev = t.defaults.cwd
  t.defaults.cwd = cwd or prev
  local ok, err = pcall(t.open, {}, args)
  t.defaults.cwd = prev
  if not ok then error(err) end
end

function M.ready()
  local ok, claudecode = pcall(require, "claudecode")
  return ok and claudecode.is_claude_connected() or false
end

function M.paste(text, submit)
  local chan = M.channel()
  return chan ~= nil and require("claude_send.sink").terminal_paste(chan, text, submit)
end

function M.focus()
  term().open()
end

---Type a line (a slash command) into Claude and submit it.
function M.type_line(line)
  return term().send_to_terminal(line, { submit = true, focus = true })
end

function M.close()
  vim.cmd("ClaudeCodeClose")
end

---The running Claude process: { pid, env, cwd } (Linux), or nil.
function M.process()
  return require("claude_send.process").of_channel(M.channel())
end

function M.cwd()
  local p = M.process()
  return p and p.cwd
end

return M
