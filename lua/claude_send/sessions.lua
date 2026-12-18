-- Claude Code session picker, for the claudecode sink (claudecode.nvim). Linux:
-- the running Claude's config dir and cwd are read from /proc.
--
-- claudecode.nvim manages a single Claude terminal. Instead of restarting it to
-- change conversation, this types `/clear` (new conversation) or `/resume <id>`
-- (an old one) into the running Claude: the process, its terminal and its IDE
-- (websocket) connection stay, so diffs and @-mentions keep working. When no
-- Claude runs, it starts one with `--resume <id>`.
--
-- Sessions are read from Claude's own transcripts (not a public format):
--   <config dir>/projects/<cwd with every non-alphanumeric char as "-">/<id>.jsonl
local context = require("claude_send.context")
local pickers = require("claude_send.pickers")
local read_file = require("claude_send.process").read_file
local sink = require("claude_send.sink")

local M = {}

local NEW = "new"

-- How long to wait, after typing /clear or /resume into the running Claude,
-- before sending the selection.
local NEW_DELAY_MS, RESUME_DELAY_MS = 500, 1500

local function claude()
  return require("claude_send.sinks.claudecode")
end

local function default_config_dir()
  return vim.env.CLAUDE_CONFIG_DIR or vim.fs.joinpath(vim.env.HOME, ".claude")
end

---Where Claude keeps the transcripts of all projects, and the cwd it would run
---in (so whose project `/resume` lists): the running Claude's, else opts' and Neovim's.
---@param opts { config_dir?: string }?
local function claude_dirs(opts)
  local p = claude().process()
  local config_dir = (p and p.env.CLAUDE_CONFIG_DIR) or (opts and opts.config_dir) or default_config_dir()
  local cwd = p and p.cwd or vim.fn.getcwd()
  return vim.fs.joinpath(vim.fs.normalize(config_dir), "projects"), cwd
end

---Directory of the transcripts of the project whose cwd is `cwd`.
local function project_dir(projects, cwd)
  return vim.fs.joinpath(projects, (cwd:gsub("[^%w]", "-")))
end

---Every record of a transcript (`data` starting with "\n") whose line starts with
---`{"type":"<type>"`. Only those lines are JSON-decoded, which keeps it fast.
local function records(data, type_)
  local marker = '\n{"type":"' .. type_ .. '"'
  local out, init = {}, 1
  while true do
    local s = data:find(marker, init, true)
    if not s then break end
    local e = data:find("\n", s + 1, true) or (#data + 1)
    local ok, rec = pcall(vim.json.decode, data:sub(s + 1, e - 1))
    if ok and type(rec) == "table" then out[#out + 1] = rec end
    init = e
  end
  return out
end

local function last(list) return list[#list] end

---Title, prompts and cwd of a transcript; false when it holds no prompt yet.
local function parse_session(path)
  local data = read_file(path)
  if not data then return false end
  data = "\n" .. data
  local prompts = {}
  for _, rec in ipairs(records(data, "last-prompt")) do
    local p = rec.lastPrompt
    if type(p) == "string" and p ~= "" and p ~= prompts[#prompts] then prompts[#prompts + 1] = p end
  end
  local custom, ai = last(records(data, "custom-title")), last(records(data, "ai-title"))
  local title = (custom and custom.customTitle ~= "" and custom.customTitle) or (ai and ai.aiTitle)
  if not title and #prompts == 0 then return false end
  -- the cwd Claude ran in: the project dir name is lossy, so it can't be read back
  local ok, cwd = pcall(vim.json.decode, data:match('"cwd":("[^"]*")') or "null")
  return { title = title or prompts[1], prompts = prompts, cwd = ok and type(cwd) == "string" and cwd or nil }
end

-- path -> { mtime, size, info }: listing all projects reads every transcript
local cache = {}

local function read_session(path, stat)
  local c = cache[path]
  if not (c and c.mtime == stat.mtime.sec and c.size == stat.size) then
    c = { mtime = stat.mtime.sec, size = stat.size, info = parse_session(path) }
    cache[path] = c
  end
  return c.info and vim.deepcopy(c.info) or nil
end

local function one_line(s, max)
  s = s:gsub("%s+", " ")
  if vim.fn.strchars(s) > max then s = vim.fn.strcharpart(s, 0, max - 1) .. "…" end
  return s
end

---Append the sessions of the project in `dir` to `sessions`.
local function add_sessions(sessions, dir)
  if not vim.uv.fs_stat(dir) then return end
  for name, kind in vim.fs.dir(dir) do
    local id = name:match("^(.+)%.jsonl$")
    if id and kind == "file" then
      local path = vim.fs.joinpath(dir, name)
      local stat = vim.uv.fs_stat(path)
      local info = stat and read_session(path, stat)
      if info then
        info.id, info.path, info.dir, info.mtime = id, path, dir, stat.mtime.sec
        sessions[#sessions + 1] = info
      end
    end
  end
end

---Sessions of the project of `cwd`, or of every project when `all`; most recent first.
local function list_sessions(projects, cwd, all)
  local sessions = {}
  if all then
    if vim.uv.fs_stat(projects) then
      for name, kind in vim.fs.dir(projects) do
        if kind == "directory" then add_sessions(sessions, vim.fs.joinpath(projects, name)) end
      end
    end
  else
    add_sessions(sessions, project_dir(projects, cwd))
  end
  table.sort(sessions, function(a, b) return a.mtime > b.mtime end)
  return sessions
end

---The visual selection as an @-mention, leaving visual mode; nil in other modes.
local function capture_selection()
  if not vim.fn.mode():match("^[vV\22]") then return nil end
  local ctx = context.capture()
  if not ctx.file then
    vim.notify("Buffer has no file: selection not sent", vim.log.levels.WARN, { title = "claude_send" })
    return nil
  end
  return context.mention(ctx, ctx.file, ctx.range[1], ctx.range[2])
end

---Restart Claude on session `id` in a new process (`--resume`), in `cwd` if
---given: for when the running one cannot `/resume` it. Then send `text`.
local function restart_on(id, text, cwd)
  local c = claude()
  if c.running() then
    c.close()
    -- wait for the old client's websocket to drop, or the new one would look ready
    vim.wait(3000, function() return not c.ready() end, 50)
  end
  c.launch(id ~= NEW and ("--resume " .. id) or nil, cwd)
  if text then sink.send(text .. " ", { wait = true }) end
end

---Switch Claude to session `id` (or NEW), then send `text` to it if given.
---`cwd`: the session's, when it belongs to another project than the running
---Claude's: `/resume` can't change project, so Claude restarts there.
local function switch(id, text, cwd)
  local c = claude()
  if cwd or not c.running() then return restart_on(id, text, cwd) end
  if not c.type_line(id == NEW and "/clear" or ("/resume " .. id)) then return end
  if text then
    -- the slash command runs in the same process: wait for it before pasting
    vim.defer_fn(function() sink.send(text .. " ") end, id == NEW and NEW_DELAY_MS or RESUME_DELAY_MS)
  end
end

---Start a new conversation in the running Claude (`/clear`), or launch Claude.
---In visual mode, send the selection to it.
function M.new_session()
  switch(NEW, capture_selection())
end

local function preview(session)
  local lines = {
    session.title,
    "",
    "project:  " .. (session.cwd and vim.fn.fnamemodify(session.cwd, ":~") or "?"),
    "id:       " .. session.id,
    "modified: " .. os.date("%Y-%m-%d %H:%M", session.mtime),
    "prompts:  " .. #session.prompts,
    "",
    "── prompts, newest first ──",
  }
  for i = #session.prompts, math.max(1, #session.prompts - 19), -1 do
    lines[#lines + 1] = ""
    lines[#lines + 1] = "▶ " .. vim.trim(session.prompts[i]):sub(1, 600)
  end
  return table.concat(lines, "\n")
end

---Pick a Claude session of the current project (or of all projects) and switch to it.
---In visual mode, the selection is sent to the session picked.
---  <CR>    switch the running Claude to it (/resume or /clear), or launch Claude;
---          a session of another project restarts Claude in that project's cwd
---  <C-r>   restart Claude in a new process on it (claude --resume <id>)
---  <C-g>   toggle between this project's sessions and every project's
---@param opts { config_dir?: string, all?: boolean }? config_dir: where sessions are when no Claude runs; all: list every project's sessions
---@param text string? internal: the selection captured when the picker first opened
function M.pick(opts, text)
  opts = opts or {}
  text = text or capture_selection()
  local projects, cwd = claude_dirs(opts)
  local here = project_dir(projects, cwd)
  local items = { {
    tag = "+", hl = "String", label = "New session",
    preview = "Start a new conversation in the running Claude (/clear).", data = { id = NEW },
  } }
  for _, s in ipairs(list_sessions(projects, cwd, opts.all)) do
    local project
    if opts.all then
      project = s.dir == here and "(this project)" or s.cwd and vim.fn.fnamemodify(s.cwd, ":~") or vim.fs.basename(s.dir)
    end
    items[#items + 1] = {
      tag = os.date("%m-%d %H:%M", s.mtime),
      hl = "Comment",
      label = one_line(s.title, 100),
      detail = project and one_line(project, 40),
      preview = preview(s),
      data = s,
    }
  end

  ---The session's cwd when it belongs to another project than `cwd`, else nil.
  local function other_cwd(s)
    if s.id == NEW or s.dir == here then return nil end
    if not s.cwd then
      vim.notify("Session's project dir unknown: resuming it here", vim.log.levels.WARN, { title = "claude_send" })
    end
    return s.cwd
  end
  local function on(fn)
    return function(picked)
      local s = picked[1] and picked[1].data
      if s then fn(s) end
    end
  end

  local scope = opts.all and "all projects" or vim.fn.fnamemodify(cwd, ":~")
  pickers.pick(items, {
    title = "Claude sessions: " .. scope .. (text and "  (sends selection)" or ""),
    multi = false,
    actions = {
      { key = "enter", desc = "switch", fn = on(function(s) switch(s.id, text, other_cwd(s)) end) },
      { key = "ctrl-r", desc = "restart Claude on it", fn = on(function(s) restart_on(s.id, text, other_cwd(s)) end) },
      {
        key = "ctrl-g",
        desc = opts.all and "this project only" or "all projects",
        fn = function() M.pick(vim.tbl_extend("force", opts, { all = not opts.all }), text) end,
      },
    },
  })
end

return M
