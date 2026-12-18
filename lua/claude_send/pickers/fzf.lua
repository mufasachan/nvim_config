-- Picker adapter: fzf-lua.
local pickers = require("claude_send.pickers")

local M = {}

local function ansi(hl, s)
  return (require("fzf-lua.utils").ansi_from_hl(hl, s))
end

local function entry(item, i)
  local tag = ansi(item.hl or "Function", ("%-8s"):format(item.tag))
  local detail = item.detail and ("  " .. ansi("Comment", item.detail)) or ""
  return ("%s %s%s\t%d"):format(tag, (item.label:gsub("\t", " ")), detail, i)
end

---Run `fn` once fzf-lua is done closing. Opened from a terminal in normal mode
---(the agent's, via <C-\><C-n>), fzf-lua leaves the window with a stopinsert
---that lands after the action: a picker or terminal the action opens would be
---left in normal mode. fzf-lua's own pickers-from-actions wait for it this way.
local function after_close(fn)
  local hack = rawget(_G, "fzf_lua_stopinsert_hack")
  if not hack then return fn() end
  local ran = false
  local once = function()
    if ran then return end
    ran = true
    fn()
  end
  hack(once)
  vim.defer_fn(once, 80) -- should the mode change never come
end

local function fzf_actions(opts, convert)
  local actions = {}
  for _, a in ipairs(opts.actions) do
    local fn = function(selected, fzf_opts)
      local picked = convert(selected, fzf_opts)
      local state = { query = fzf_opts and fzf_opts.last_query }
      after_close(function() a.fn(picked, state) end)
    end
    actions[a.key] = a.key == "enter" and fn or { fn = fn, header = a.desc }
  end
  return actions
end

function M.pick(items, opts)
  local entries = {}
  for i, item in ipairs(items) do entries[i] = entry(item, i) end
  local function chosen(selected)
    local out = {}
    for _, s in ipairs(selected or {}) do
      local item = items[tonumber(s:match("\t(%d+)$"))]
      if item then out[#out + 1] = item end
    end
    return out
  end
  require("fzf-lua").fzf_exec(entries, {
    prompt = "> ",
    query = opts.query,
    winopts = { title = " " .. opts.title .. " ", on_close = opts.on_close },
    fzf_opts = {
      ["--delimiter"] = "\t",
      ["--with-nth"] = "1",
      [opts.multi == false and "--no-multi" or "--multi"] = true,
    },
    preview = function(selected)
      local item = chosen(selected)[1]
      return item and pickers.preview_text(item) or ""
    end,
    actions = fzf_actions(opts, chosen),
  })
end

---Locations of fzf-lua file/symbol entries.
local function locations_of(selected, fzf_opts)
  local path = require("fzf-lua.path")
  local out = {}
  for _, s in ipairs(selected or {}) do
    local e = path.entry_to_file(s, fzf_opts)
    local file = (e.bufnr and vim.api.nvim_buf_is_valid(e.bufnr)) and vim.api.nvim_buf_get_name(e.bufnr) or e.path
    if file and file ~= "" then
      out[#out + 1] = { file = vim.fs.abspath((file:gsub("(.)/+$", "%1"))), line = tonumber(e.line) }
    end
  end
  return out
end

---The command listing the directories under the cwd (as fzf-lua's files does
---for files: fd, else find).
local function dirs_cmd()
  for _, fd in ipairs({ "fd", "fdfind" }) do
    if vim.fn.executable(fd) == 1 then
      return fd .. " --color=never --type d --exclude .git --exclude .jj --exclude node_modules"
    end
  end
  return [[find . -mindepth 1 -type d \( -name .git -o -name .jj -o -name node_modules \) -prune -o -type d -print | sed 's|^\./||']]
end

local PROVIDERS = {
  files = "files",
  dirs = "files",
  buffers = "buffers",
  git_changes = "git_status",
  workspace_symbols = "lsp_live_workspace_symbols",
}

function M.locations(source, opts)
  require("fzf-lua")[PROVIDERS[source]]({
    prompt = source == "dirs" and "dir> " or "> ",
    query = opts.query,
    cmd = source == "dirs" and dirs_cmd() or nil,
    winopts = { title = " " .. opts.title .. " ", on_close = opts.on_close },
    actions = fzf_actions(opts, locations_of),
  })
end

return M
