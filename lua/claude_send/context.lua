-- Editor context: the state captured when a picker opens, @-mentions, and the
-- {placeholders} of prompt templates:
--   {this}            the visual selection, else the cursor line   @file#L3-9
--   {selection}       the visual selection only                    @file#L3-9
--   {file}            the current file                             @file
--   {line}            the cursor line                              @file#L12
--   {function}        the function around the cursor (treesitter)  @file#L10-40
--   {class}           the class around the cursor (treesitter)     @file#L5-90
--   {diagnostics}     this buffer's diagnostics (within the selection if any)
--   {diagnostics_all} the diagnostics of every buffer
--   {quickfix}        the quickfix list
--   {buffers}         every listed file buffer, as @-mentions
-- `{function|line}` takes the first that exists. File references use Claude
-- Code's `@path#L1-9` syntax, relative to the agent's cwd.
local M = {}

---@class claude_send.Context
---@field buf integer        the buffer the context is from
---@field win integer        its window
---@field from_term boolean  captured from the agent's terminal (buf is the window beside it, or in the last tab)
---@field cwd string         what @-mentions are relative to
---@field cursor integer[]   {1-based row, 0-based col}
---@field file string?       the buffer's file, when it is one
---@field range integer[]?   {first, last} selected lines

function M.is_file_buf(buf)
  local name = vim.api.nvim_buf_get_name(buf)
  return vim.bo[buf].buflisted and vim.bo[buf].buftype == "" and name ~= "" and vim.uv.fs_stat(name) ~= nil
end

---Path of `file` for an @-mention: relative to `cwd` when inside it, with a
---trailing / for a directory. Quoted when it has characters an @-mention would
---stop at.
local function ref_path(file, cwd)
  file = file:gsub("(.)/+$", "%1")
  local rel = vim.fs.relpath(cwd, file)
  local path = (rel and rel ~= ".") and rel or file
  if vim.fn.isdirectory(file) == 1 and path:sub(-1) ~= "/" then path = path .. "/" end
  return path:find("[^%w/_%.%-]") and ('"' .. path .. '"') or path
end

---`@file`, `@file#L3` or `@file#L3-9`.
---@param ctx claude_send.Context
---@param l1 integer? 1-based
---@param l2 integer? 1-based
function M.mention(ctx, file, l1, l2)
  local ref = "@" .. ref_path(file, ctx.cwd)
  if not l1 then return ref end
  if l2 and l2 ~= l1 then return ("%s#L%d-%d"):format(ref, l1, l2) end
  return ("%s#L%d"):format(ref, l1)
end

---Lines (1-based) of the treesitter textobject `kind` ("function", "class") around the cursor.
---@return integer?, integer?
function M.textobject(ctx, kind)
  local ok, shared = pcall(require, "nvim-treesitter-textobjects.shared")
  if ok then
    local found, range = pcall(shared.textobject_at_point, "@" .. kind .. ".outer", "textobjects", ctx.buf, ctx.cursor)
    if found and range then return range[1] + 1, range[4] + 1 end
  end
  -- without textobject queries: the nearest enclosing node whose type names it
  local okn, node = pcall(vim.treesitter.get_node, { bufnr = ctx.buf, pos = { ctx.cursor[1] - 1, ctx.cursor[2] } })
  node = okn and node or nil
  while node do
    local t = node:type()
    if t:find(kind) or (kind == "function" and t:find("method")) then
      local r1, _, r2 = node:range()
      return r1 + 1, r2 + 1
    end
    node = node:parent()
  end
end

local function format_diagnostics(ctx, diags, with_file)
  table.sort(diags, function(a, b)
    if a.bufnr ~= b.bufnr then return a.bufnr < b.bufnr end
    if a.lnum ~= b.lnum then return a.lnum < b.lnum end
    return a.col < b.col
  end)
  local out, last_buf = {}, nil
  for _, d in ipairs(diags) do
    if with_file and d.bufnr ~= last_buf then
      last_buf = d.bufnr
      out[#out + 1] = M.mention(ctx, vim.api.nvim_buf_get_name(d.bufnr))
    end
    local msg = (d.message or ""):gsub("%s*\n%s*", " ")
    local extra = d.source and (" (" .. d.source .. (d.code and (" " .. tostring(d.code)) or "") .. ")") or ""
    out[#out + 1] = ("- L%d:%d [%s] %s%s"):format(d.lnum + 1, d.col + 1,
      vim.diagnostic.severity[d.severity] or "?", msg, extra)
  end
  return #out > 0 and table.concat(out, "\n") or nil
end

-- name -> function(ctx): the placeholder's text, or nil when it doesn't apply.
-- Add your own: require("claude_send.context").placeholders.foo = function(ctx) ... end
---@type table<string, fun(ctx: claude_send.Context): string?>
M.placeholders = {}
local P = M.placeholders

function P.file(ctx)
  return ctx.file and M.mention(ctx, ctx.file)
end

function P.selection(ctx)
  return ctx.file and ctx.range and M.mention(ctx, ctx.file, ctx.range[1], ctx.range[2])
end

function P.line(ctx)
  return ctx.file and M.mention(ctx, ctx.file, ctx.cursor[1])
end

function P.this(ctx)
  return P.selection(ctx) or P.line(ctx)
end

P["function"] = function(ctx)
  if not ctx.file then return nil end
  local l1, l2 = M.textobject(ctx, "function")
  return l1 and M.mention(ctx, ctx.file, l1, l2)
end

function P.class(ctx)
  if not ctx.file then return nil end
  local l1, l2 = M.textobject(ctx, "class")
  return l1 and M.mention(ctx, ctx.file, l1, l2)
end

function P.diagnostics(ctx)
  local diags = vim.tbl_filter(function(d)
    return not ctx.range or (d.lnum + 1 >= ctx.range[1] and d.lnum + 1 <= ctx.range[2])
  end, vim.diagnostic.get(ctx.buf))
  return format_diagnostics(ctx, diags, false)
end

function P.diagnostics_all(ctx)
  local diags = vim.tbl_filter(function(d)
    return vim.api.nvim_buf_is_valid(d.bufnr) and vim.api.nvim_buf_get_name(d.bufnr) ~= ""
  end, vim.diagnostic.get())
  return format_diagnostics(ctx, diags, true)
end

function P.quickfix(ctx)
  local out = {}
  for _, item in ipairs(vim.fn.getqflist()) do
    if item.valid == 1 then
      local name = item.bufnr > 0 and vim.api.nvim_buf_get_name(item.bufnr) or ""
      local where = name ~= "" and ("%s:%d"):format(ref_path(name, ctx.cwd), item.lnum) or ""
      out[#out + 1] = ("- %s: %s"):format(where, vim.trim(item.text or ""))
    end
  end
  return #out > 0 and table.concat(out, "\n") or nil
end

function P.buffers(ctx)
  local out = {}
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if M.is_file_buf(buf) then out[#out + 1] = M.mention(ctx, vim.api.nvim_buf_get_name(buf)) end
  end
  return #out > 0 and table.concat(out, " ") or nil
end

---Render `template` in `ctx`; nil and the missing placeholder when one is unavailable.
---@return string?, string?
function M.render(template, ctx)
  local missing
  local text = template:gsub("{([%w_|]+)}", function(spec)
    for name in spec:gmatch("[^|]+") do
      local fn = P[name]
      local value = fn and fn(ctx)
      if value then return value end
    end
    missing = missing or spec
    return ""
  end)
  if missing then return nil, missing end
  return text
end

---The window whose buffer is the context: the current one, unless it is a
---terminal (the agent's): then the previous window, or any with a file in this
---tab, or in the tab we came from (the agent zoomed in a tab of its own).
local function source_win()
  local cur = vim.api.nvim_get_current_win()
  local function normal(w)
    return w ~= 0 and vim.api.nvim_win_is_valid(w) and vim.bo[vim.api.nvim_win_get_buf(w)].buftype == ""
  end
  if normal(cur) or vim.bo.buftype ~= "terminal" then return cur, false end
  local prev = vim.fn.win_getid(vim.fn.winnr("#"))
  if normal(prev) then return prev, true end
  local last_tab = vim.api.nvim_list_tabpages()[vim.fn.tabpagenr("#")] -- nil when none
  for _, tab in ipairs({ vim.api.nvim_get_current_tabpage(), last_tab }) do
    local tab_win = vim.api.nvim_tabpage_get_win(tab)
    if normal(tab_win) then return tab_win, true end
    for _, w in ipairs(vim.api.nvim_tabpage_list_wins(tab)) do
      if normal(w) then return w, true end
    end
  end
  return cur, true
end

---The editor state, captured before a picker opens; leaves visual mode.
---@param opts { range?: integer[] }? range: selected lines (from a command's range)
---@return claude_send.Context
function M.capture(opts)
  opts = opts or {}
  local win, from_term = source_win()
  local buf = vim.api.nvim_win_get_buf(win)
  local ctx = {
    buf = buf,
    win = win,
    from_term = from_term,
    cwd = require("claude_send.sink").cwd() or vim.fn.getcwd(),
    cursor = vim.api.nvim_win_get_cursor(win),
    file = M.is_file_buf(buf) and vim.api.nvim_buf_get_name(buf) or nil,
  }
  if opts.range then
    ctx.range = { math.min(opts.range[1], opts.range[2]), math.max(opts.range[1], opts.range[2]) }
  elseif not from_term and vim.fn.mode():match("^[vV\22]") then
    vim.cmd("normal! \27") -- leave visual mode so '< and '> are set
    local l1, l2 = vim.fn.line("'<"), vim.fn.line("'>")
    ctx.range = { math.min(l1, l2), math.max(l1, l2) }
  end
  return ctx
end

return M
