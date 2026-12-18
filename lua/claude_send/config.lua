local M = {}

---@class claude_send.Config
M.defaults = {
  -- "fzf" | "snacks" | "select", or an adapter table (see pickers/init.lua).
  -- nil: fzf-lua if installed, else snacks.nvim's picker, else vim.ui.select.
  picker = nil,
  -- Where text goes: "claudecode" (claudecode.nvim's terminal), or an adapter table (see sink.lua).
  sink = "claudecode",
  -- A send that launches the agent waits this long for it to start, then gives up.
  launch_timeout_ms = 20000,
  -- It pastes once the agent reports it is ready (claudecode: connected), or this
  -- long after launch when it never does.
  ready_fallback_ms = 5000,
  -- Prompt templates, in picker order: { name, template }. See context.lua for the
  -- {placeholders}. Given in setup(), the list replaces this one.
  prompts = {
    { "explain",         "Explain {this}" },
    { "fix",             "Can you fix {this}?" },
    { "diagnostics",     "Can you help me fix the diagnostics in {file}?\n{diagnostics}" },
    { "diagnostics_all", "Can you help me fix these diagnostics?\n{diagnostics_all}" },
    { "review",          "Can you review {file} for any issues or improvements?" },
    { "changes",         "Can you review my changes?" },
    { "document",        "Add documentation to {function|line}" },
    { "optimize",        "How can {this} be optimized?" },
    { "tests",           "Can you write tests for {this}?" },
  },
}

---@type claude_send.Config
M.options = vim.deepcopy(M.defaults)

---@param opts claude_send.Config?
function M.setup(opts)
  opts = opts or {}
  M.options = vim.tbl_deep_extend("force", vim.deepcopy(M.defaults), opts)
  -- lists are replaced, not merged by index
  M.options.prompts = opts.prompts or vim.deepcopy(M.defaults.prompts)
end

return M
