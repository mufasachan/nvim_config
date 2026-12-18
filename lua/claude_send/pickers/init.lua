-- Pickers, behind an adapter (config `picker`): fzf-lua, snacks.picker or
-- vim.ui.select. An adapter has two functions:
--
---@class claude_send.Picker
---@field pick fun(items: claude_send.Item[], opts: claude_send.PickOpts)
---@field locations fun(source: claude_send.Source, opts: claude_send.PickOpts)
--
-- pick lists `items`; locations lists the files (or symbols) of `source` and
-- hands the actions claude_send.Location tables instead of items.
--
---@class claude_send.Item
---@field tag string                 short kind, the first column ("fn", "file"...)
---@field label string
---@field detail? string             greyed, after the label
---@field hl? string                 highlight group of the tag
---@field text? string               what is sent
---@field open? fun()                a sub-picker to open instead
---@field preview? string|{ buf?: integer, file?: string, l1: integer, l2?: integer }
---@field data? any                  for the caller
--
---@alias claude_send.Source "files" | "dirs" | "buffers" | "git_changes" | "workspace_symbols"
---@class claude_send.Location
---@field file string                absolute path (a directory's, for "dirs")
---@field line? integer              1-based
--
---@class claude_send.PickOpts
---@field title string
---@field multi? boolean             several may be picked (default true)
---@field query? string              initial query
---@field actions claude_send.Action[]  the one with key "enter" is the default
---@field on_close? fun()            set by this module: adapters call it when the picker closes
--
---@class claude_send.Action
---@field key string                 fzf-style: "enter", "ctrl-s", "alt-f"
---@field desc string
---@field fn fun(picked: any[], state: claude_send.PickState?)  the items (pick) or locations (locations) picked
--
---@class claude_send.PickState
---@field query? string              what was typed in the picker
local config = require("claude_send.config")

local M = {}

---@return claude_send.Picker
function M.adapter()
  local p = config.options.picker
  if type(p) == "table" then return p end
  if p then return require("claude_send.pickers." .. p) end
  if pcall(require, "fzf-lua") then return require("claude_send.pickers.fzf") end
  local ok, snacks = pcall(require, "snacks")
  if ok and snacks.picker then return require("claude_send.pickers.snacks") end
  return require("claude_send.pickers.select")
end

---Text of an item's preview: its `preview` string, or the lines of its range
---(numbered), or its text.
---@param item claude_send.Item
function M.preview_text(item)
  local p = item.preview
  if type(p) ~= "table" then return p or item.text or "" end
  local last = p.l2 and math.min(p.l2, p.l1 + 300) or p.l1 + 200
  local lines
  local buf = p.buf or (p.file and vim.fn.bufnr(p.file)) or -1
  if buf > 0 and vim.api.nvim_buf_is_loaded(buf) then
    lines = vim.api.nvim_buf_get_lines(buf, p.l1 - 1, last, false)
  elseif p.file then
    local ok, all = pcall(vim.fn.readfile, p.file, "", last)
    lines = ok and vim.list_slice(all, p.l1, last) or {}
  else
    lines = {}
  end
  for i, l in ipairs(lines) do lines[i] = ("%4d  %s"):format(p.l1 + i - 1, l) end
  return table.concat(lines, "\n")
end

---One line for an item: "<tag> <label>  <detail>".
---@param item claude_send.Item
function M.display(item)
  return ("%-8s %s%s"):format(item.tag, item.label, item.detail and ("  " .. item.detail) or "")
end

---Add on_close to `opts`: `on_abort` runs when the picker closes without an action.
---@param opts claude_send.PickOpts
---@param on_abort fun()?
local function wrap(opts, on_abort)
  local done = false
  local wrapped = vim.tbl_extend("force", {}, opts)
  wrapped.actions = {}
  for i, a in ipairs(opts.actions) do
    wrapped.actions[i] = vim.tbl_extend("force", a, {
      fn = function(picked, state) done = true; return a.fn(picked, state) end,
    })
  end
  wrapped.on_close = function()
    -- adapters may close before running the action: wait for it
    vim.defer_fn(function()
      if not done and on_abort then on_abort() end
    end, 100)
  end
  return wrapped
end

---@param items claude_send.Item[]
---@param opts claude_send.PickOpts
---@param on_abort fun()? runs when closed without an action
function M.pick(items, opts, on_abort)
  M.adapter().pick(items, wrap(opts, on_abort))
end

---@param source claude_send.Source
---@param opts claude_send.PickOpts
---@param on_abort fun()? runs when closed without an action
function M.locations(source, opts, on_abort)
  M.adapter().locations(source, wrap(opts, on_abort))
end

return M
