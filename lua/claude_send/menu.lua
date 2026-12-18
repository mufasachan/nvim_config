-- The send flows: the menu and its sub-pickers.
local config = require("claude_send.config")
local context = require("claude_send.context")
local pickers = require("claude_send.pickers")
local sink = require("claude_send.sink")
local symbols = require("claude_send.symbols")

local M = {}

local HL = {
  cursor = "Keyword",
  context = "DiagnosticInfo",
  pick = "String",
  prompt = "Constant",
  ["function"] = "Function",
  method = "Function",
  constructor = "Function",
}

---After a picker opened from the agent's terminal closes without a pick, go
---back to typing in the agent.
local function on_abort(ctx)
  return function()
    if ctx.from_term then sink.adapter().focus() end
  end
end

---Send the texts of `items`: several are joined by spaces, or newlines when one
---has several lines. A trailing space after mentions, to go on typing.
local function send_items(items, submit)
  local texts, multiline = {}, false
  for _, item in ipairs(items) do
    if item.text then
      texts[#texts + 1] = item.text
      multiline = multiline or item.text:find("\n") ~= nil
    end
  end
  if #texts == 0 then return end
  local text = table.concat(texts, multiline and "\n" or " ")
  if not multiline and text:sub(1, 1) == "@" then text = text .. " " end
  sink.send(text, { submit = submit })
end

---Paste and submit actions for items; an item with `open` opens its sub-picker.
---@return claude_send.Action[]
local function send_actions()
  local function act(submit)
    return function(items)
      for _, item in ipairs(items) do
        if item.open then return item.open() end
      end
      send_items(items, submit)
    end
  end
  return {
    { key = "enter", desc = "paste", fn = act(false) },
    { key = "ctrl-s", desc = "submit", fn = act(true) },
  }
end

---Items of the functions of `buf` (whose file is `file`).
---@return claude_send.Item[]
local function symbol_items(ctx, buf, file)
  local items = {}
  for _, s in ipairs(symbols.get(buf)) do
    items[#items + 1] = {
      tag = s.kind == "function" and "fn" or s.kind,
      hl = HL[s.kind] or "Type",
      label = s.name,
      detail = ("L%d-%d"):format(s.l1, s.l2),
      text = context.mention(ctx, file, s.l1, s.l2),
      preview = { buf = buf, l1 = s.l1, l2 = s.l2 },
    }
  end
  return items
end

---Pick functions of `file` (default: the context's) and send them.
---@param ctx claude_send.Context?
function M.functions(file, ctx)
  ctx = ctx or context.capture()
  file = file or ctx.file
  if not file then return vim.notify("No file", vim.log.levels.WARN, { title = "claude_send" }) end
  local buf = file == ctx.file and ctx.buf or symbols.file_buf(file)
  local items = symbol_items(ctx, buf, file)
  if #items == 0 then
    return vim.notify("No functions found in " .. vim.fs.basename(file), vim.log.levels.WARN, { title = "claude_send" })
  end
  pickers.pick(items, { title = "Functions of " .. vim.fs.basename(file), actions = send_actions() }, on_abort(ctx))
end

---@param locs claude_send.Location[]
local function send_locations(ctx, locs, submit)
  send_items(vim.tbl_map(function(l) return { text = context.mention(ctx, l.file, l.l1, l.l2) } end, locs), submit)
end

local TITLES = { files = "files", dirs = "directories", buffers = "buffers", git_changes = "git changes" }
-- files and directories: <M-d> switches between them, keeping the query
local TOGGLE = { files = "dirs", dirs = "files" }

---Pick files (or directories) of `source` and send them as @-mentions.
---@param query string? initial query
local function pick_files(source, ctx, query)
  ctx = ctx or context.capture()
  local actions = {
    { key = "enter", desc = "paste", fn = function(locs) send_locations(ctx, locs, false) end },
    { key = "ctrl-s", desc = "submit", fn = function(locs) send_locations(ctx, locs, true) end },
  }
  if source ~= "dirs" then
    actions[#actions + 1] = { key = "alt-l", desc = "its functions",
      fn = function(locs) if locs[1] then M.functions(locs[1].file, ctx) end end }
  end
  local other = TOGGLE[source]
  if other then
    actions[#actions + 1] = { key = "alt-d", desc = TITLES[other],
      fn = function(_, state) pick_files(other, ctx, state and state.query) end }
  end
  pickers.locations(source, {
    title = "Send to Claude: " .. TITLES[source],
    query = query,
    actions = actions,
  }, on_abort(ctx))
end

function M.files(ctx) pick_files("files", ctx) end
function M.dirs(ctx) pick_files("dirs", ctx) end
function M.buffers(ctx) pick_files("buffers", ctx) end
function M.git_changes(ctx) pick_files("git_changes", ctx) end

---Workspace symbols (LSP): each is sent as the @-mention of the whole
---function/class it starts, found in its file.
function M.workspace_symbols(ctx)
  ctx = ctx or context.capture()
  local function send(submit)
    return function(locs)
      for _, l in ipairs(locs) do
        l.l1, l.l2 = l.line, l.line
        local s = l.line and symbols.at(symbols.get(symbols.file_buf(l.file)), l.line)
        if s then l.l1, l.l2 = s.l1, s.l2 end
      end
      send_locations(ctx, locs, submit)
    end
  end
  pickers.locations("workspace_symbols", {
    title = "Send to Claude: workspace symbols",
    actions = {
      { key = "enter", desc = "paste", fn = send(false) },
      { key = "ctrl-s", desc = "submit", fn = send(true) },
    },
  }, on_abort(ctx))
end

---Items of the prompt templates that render here.
local function prompt_items(ctx, skip_context_only)
  local items = {}
  for _, p in ipairs(config.options.prompts) do
    if not (skip_context_only and p[2]:match("^{[%w_|]+}$")) then
      local text = context.render(p[2], ctx)
      if text then
        items[#items + 1] = { tag = "prompt", hl = HL.prompt, label = p[1], detail = (p[2]:gsub("\n.*", " …")), text = text }
      end
    end
  end
  return items
end

---Pick a prompt template, rendered here, and send it.
function M.prompts(ctx)
  ctx = ctx or context.capture()
  pickers.pick(prompt_items(ctx, false), {
    title = ctx.range and "Claude prompt (selection)" or "Claude prompt",
    multi = false,
    actions = send_actions(),
  }, on_abort(ctx))
end

---Items of what's at the cursor: selection, function, class, line, file.
local function cursor_items(ctx, syms)
  local items = {}
  local function add(label, l1, l2, preview)
    items[#items + 1] = {
      tag = "cursor", hl = HL.cursor, label = label,
      detail = l1 and (l2 and l2 ~= l1 and ("L%d-%d"):format(l1, l2) or ("L" .. l1)) or vim.fn.fnamemodify(ctx.file, ":~:."),
      text = context.mention(ctx, ctx.file, l1, l2),
      preview = preview or { buf = ctx.buf, l1 = l1, l2 = l2 },
    }
  end
  local line = ctx.cursor[1]
  if ctx.range then add("selection", ctx.range[1], ctx.range[2]) end
  local fn = symbols.at(syms, line, { ["function"] = true, method = true, constructor = true })
  if fn then
    add("function " .. fn.name, fn.l1, fn.l2)
  else
    local f1, f2 = context.textobject(ctx, "function")
    if f1 then add("function", f1, f2) end
  end
  local cls = symbols.at(syms, line, { class = true, struct = true, interface = true, enum = true })
  if cls then add(cls.kind .. " " .. cls.name, cls.l1, cls.l2) end
  add("line", line, line)
  add("file", nil, nil, { buf = ctx.buf, l1 = 1 })
  return items
end

---The menu: what's at the cursor, context, the buffer's functions, sub-pickers
---and prompt templates.
---@param opts { range?: integer[] }?
function M.menu(opts)
  local ctx = context.capture(opts)
  local items = {}
  local function add_all(list) vim.list_extend(items, list) end

  local syms = ctx.file and symbols.get(ctx.buf) or {}
  if ctx.file then add_all(cursor_items(ctx, syms)) end

  for _, c in ipairs({
    { "diagnostics", ctx.range and "diagnostics of the selection" or "diagnostics of the buffer" },
    { "diagnostics_all", "diagnostics of every buffer" },
    { "quickfix", "quickfix list" },
    { "buffers", "every open buffer" },
  }) do
    local text = context.render("{" .. c[1] .. "}", ctx)
    if text then items[#items + 1] = { tag = "context", hl = HL.context, label = c[2], text = text } end
  end

  if ctx.file then add_all(symbol_items(ctx, ctx.buf, ctx.file)) end

  local actions = send_actions()
  for _, p in ipairs({
    { "files…", "alt-f", M.files, "project files (<M-d>: directories)" },
    { "directories…", "alt-d", M.dirs, "project directories (<M-d>: files)" },
    { "buffers…", "alt-b", M.buffers, "open buffers" },
    { "git changes…", "alt-g", M.git_changes, "changed files (git status)" },
    { "workspace symbols…", "alt-w", M.workspace_symbols, "functions of the whole project (LSP)" },
  }) do
    local open = function() p[3](ctx) end
    items[#items + 1] = { tag = "pick", hl = HL.pick, label = p[1], detail = "<" .. p[2]:gsub("^alt%-", "M-") .. ">",
      open = open, preview = p[4] }
    actions[#actions + 1] = { key = p[2], desc = (p[1]:gsub("…", "")), fn = open }
  end

  add_all(prompt_items(ctx, true))

  local where = ctx.file and vim.fs.basename(ctx.file) or "no file"
  pickers.pick(items, {
    title = "Send to Claude: " .. where .. (ctx.range and " (selection)" or ""),
    actions = actions,
  }, on_abort(ctx))
end

return M
