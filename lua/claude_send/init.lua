-- claude_send: send editor context to Claude Code (or another terminal agent)
-- as @-mentions and prompts, from one menu.
--
--   require("claude_send").setup({ picker = "fzf", sink = "claudecode", prompts = {...} })
--
-- Everything is pasted into the agent's input at its cursor, without
-- submitting (unless <C-s>), so it can be used mid-sentence.
--
--   menu()               what's at the cursor (selection, function, class, line, file),
--                        diagnostics/quickfix/buffers, every function of the buffer,
--                        the sub-pickers below, and the prompt templates
--   functions(file?)     the functions of a file (default: this one)
--   files() buffers() git_changes()   files as @-mentions (<M-l>: their functions)
--   dirs()               directories as @-mentions (<M-d> toggles files/directories)
--   workspace_symbols()  LSP workspace symbols, each as its whole function
--   prompts()            prompt templates only
--   send(text, opts?)    send text (launching the agent if needed)
--   sessions.pick() / sessions.new_session()   switch Claude session (claudecode sink, Linux)
--
-- Called from the agent's terminal, the context is the window beside it,
-- or the last tab's when it is alone in its tab.
-- In pickers: <CR> paste, <Tab> mark several, <C-s> paste and submit.
--
-- Layout: config, context (placeholders, mentions), symbols (LSP/treesitter),
-- menu (the flows), pickers/ (fzf, snacks, select adapters), sink + sinks/
-- (where text goes), sessions + process (claudecode-specific), health.
local M = {}

---@param opts claude_send.Config?
function M.setup(opts)
  require("claude_send.config").setup(opts)
  M.create_command()
end

local function menu() return require("claude_send.menu") end

---@param opts { range?: integer[] }?
function M.menu(opts) menu().menu(opts) end
function M.functions(file) menu().functions(file) end
function M.files() menu().files() end
function M.dirs() menu().dirs() end
function M.buffers() menu().buffers() end
function M.git_changes() menu().git_changes() end
function M.workspace_symbols() menu().workspace_symbols() end
function M.prompts() menu().prompts() end

---@param opts { submit?: boolean }?
function M.send(text, opts) require("claude_send.sink").send(text, opts) end

M.sessions = setmetatable({}, { __index = function(_, k) return require("claude_send.sessions")[k] end })

local SUBCOMMANDS = {
  menu = function(range) M.menu({ range = range }) end,
  functions = function() M.functions() end,
  files = M.files,
  dirs = M.dirs,
  buffers = M.buffers,
  git = M.git_changes,
  symbols = M.workspace_symbols,
  prompts = M.prompts,
  sessions = function() M.sessions.pick() end,
  new = function() M.sessions.new_session() end,
}

---:ClaudeSend [menu|functions|files|dirs|buffers|git|symbols|prompts|sessions|new]
---With a range (:'<,'>ClaudeSend), the menu's context is those lines.
function M.create_command()
  vim.api.nvim_create_user_command("ClaudeSend", function(cmd)
    local name = cmd.fargs[1] or "menu"
    local fn = SUBCOMMANDS[name]
    if not fn then
      return vim.notify("ClaudeSend: unknown subcommand " .. name, vim.log.levels.ERROR, { title = "claude_send" })
    end
    fn(cmd.range == 2 and { cmd.line1, cmd.line2 } or nil)
  end, {
    nargs = "?",
    range = true,
    desc = "Send context to Claude",
    complete = function(lead)
      return vim.tbl_filter(function(n) return vim.startswith(n, lead) end, vim.tbl_keys(SUBCOMMANDS))
    end,
  })
end

return M
