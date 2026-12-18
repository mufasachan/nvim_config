-- Where text goes: the agent's input. An adapter (config `sink`) runs it:
--
---@class claude_send.Sink
---@field running fun(): boolean                       the agent runs
---@field launch fun()                                 start it (shown)
---@field ready fun(): boolean                         it accepts input (e.g. connected)
---@field paste fun(text: string, submit: boolean): boolean  put text in its input
---@field focus fun()                                  show it and focus its input
---@field cwd? fun(): string?                          its cwd, for relative @-mentions
--
-- "claudecode" (sinks/claudecode.lua) is claudecode.nvim's terminal.
local config = require("claude_send.config")

local M = {}

---@return claude_send.Sink
function M.adapter()
  local s = config.options.sink
  if type(s) == "string" then return require("claude_send.sinks." .. s) end
  return s
end

---The agent's cwd, if the adapter knows it.
---@return string?
function M.cwd()
  local a = M.adapter()
  local ok, cwd = pcall(function() return a.cwd and a.cwd() end)
  return ok and cwd or nil
end

---Paste `text` into the input of the terminal job `chan`, and submit it if
---`submit`. Always a bracketed paste, even for one line: typed, an @-mention
---would open Claude's file completion, and Enter would then pick a completion.
function M.terminal_paste(chan, text, submit)
  local payload = "\27[200~" .. text:gsub("\r\n?", "\n") .. "\27[201~"
  local ok, written = pcall(vim.fn.chansend, chan, payload)
  if not ok or written == 0 then return false end
  if submit then
    -- separate write: a CR in the same read may be taken as part of the paste
    vim.defer_fn(function() pcall(vim.fn.chansend, chan, "\r") end, 50)
  end
  return true
end

local function notify(msg)
  vim.notify(msg, vim.log.levels.WARN, { title = "claude_send" })
end

---Send `text` to the agent's input and focus it; launch the agent if it isn't running.
---@param opts { submit?: boolean, wait?: boolean }? wait: the agent was just
---  (re)started: wait for it to be ready even though it runs
function M.send(text, opts)
  opts = opts or {}
  local a = M.adapter()
  local function deliver()
    if a.paste(text, opts.submit or false) then a.focus() else notify("Could not send to the agent") end
  end
  if a.running() and not opts.wait then return deliver() end
  if not a.running() then a.launch() end
  local start = vim.uv.now()
  local timer = assert(vim.uv.new_timer())
  timer:start(200, 200, vim.schedule_wrap(function()
    local elapsed = vim.uv.now() - start
    local running = a.running()
    if running and (a.ready() or elapsed > config.options.ready_fallback_ms) then
      timer:stop()
      timer:close()
      -- ready before its prompt is drawn: give the TUI a moment
      vim.defer_fn(deliver, 500)
    elseif not running or elapsed > config.options.launch_timeout_ms then
      timer:stop()
      timer:close()
      notify("The agent did not start: text not sent")
    end
  end))
end

return M
