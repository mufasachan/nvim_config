-- Picker adapter: snacks.nvim's picker.
local pickers = require("claude_send.pickers")

local M = {}

---"ctrl-s" -> "<c-s>", "alt-f" -> "<m-f>"
local function snacks_key(key)
  return (key:gsub("^ctrl%-(.+)$", "<c-%1>"):gsub("^alt%-(.+)$", "<m-%1>"))
end

---Picker options binding `opts.actions`; `convert` turns snacks items into what the actions take.
local function bind(opts, convert)
  local actions, keys, confirm = {}, {}, nil
  for i, a in ipairs(opts.actions) do
    local name = "claude_send_" .. i
    actions[name] = function(picker)
      local picked = convert(picker:selected({ fallback = true }))
      local ok, query = pcall(function() return picker.input:get() end)
      picker:close()
      a.fn(picked, { query = ok and query or nil })
    end
    if a.key == "enter" then
      confirm = name
    else
      keys[snacks_key(a.key)] = { name, mode = { "n", "i" }, desc = a.desc }
    end
  end
  return {
    title = opts.title,
    pattern = opts.query,
    confirm = confirm,
    actions = actions,
    win = { input = { keys = keys }, list = { keys = keys } },
    on_close = opts.on_close,
  }
end

function M.pick(items, opts)
  local sitems = {}
  for i, item in ipairs(items) do
    local s = { idx = i, text = pickers.display(item), item = item }
    local p = item.preview
    if type(p) == "table" then
      -- the file previewer, with the range highlighted
      s.buf = p.buf
      s.file = p.file or (p.buf and vim.api.nvim_buf_get_name(p.buf)) or nil
      s.pos = { p.l1, 0 }
      s.end_pos = p.l2 and { p.l2, 0 } or nil
      s.preview = "file"
    else
      s.preview = { text = pickers.preview_text(item) }
    end
    sitems[i] = s
  end
  local spec = bind(opts, function(selected)
    return vim.tbl_map(function(s) return s.item end, selected)
  end)
  require("snacks").picker.pick(vim.tbl_extend("force", spec, {
    source = "claude_send",
    items = sitems,
    sort = { fields = { "score:desc", "idx" } },
    format = function(s)
      local item = s.item
      local out = { { ("%-8s"):format(item.tag), item.hl or "Function" }, { " " }, { item.label } }
      if item.detail then out[#out + 1] = { "  " .. item.detail, "Comment" } end
      return out
    end,
    preview = "preview",
  }))
end

local SOURCES = {
  files = "files",
  buffers = "buffers",
  git_changes = "git_status",
  workspace_symbols = "lsp_workspace_symbols",
}

function M.locations(source, opts)
  local path = require("snacks.picker.util").path
  local spec = bind(opts, function(selected)
    local out = {}
    for _, s in ipairs(selected) do
      local file = path(s) or (s.buf and vim.api.nvim_buf_get_name(s.buf))
      if file and file ~= "" then
        out[#out + 1] = { file = vim.fs.abspath((file:gsub("(.)/+$", "%1"))), line = s.pos and s.pos[1] }
      end
    end
    return out
  end)
  if source == "dirs" then return M.dirs(spec) end
  require("snacks").picker[SOURCES[source]](spec)
end

---The directories under the cwd (fd, else find), with the directory previewer.
function M.dirs(spec)
  local cwd = vim.fn.getcwd()
  local fd = vim.fn.executable("fd") == 1 and "fd" or vim.fn.executable("fdfind") == 1 and "fdfind" or nil
  local cmd, args
  if fd then
    cmd, args = fd, { "--color=never", "--type", "d", "--exclude", ".git", "--exclude", ".jj", "--exclude", "node_modules" }
  else
    cmd, args = "find", { ".", "-mindepth", "1", "-type", "d", "(", "-name", ".git", "-o", "-name", ".jj", "-o",
      "-name", "node_modules", ")", "-prune", "-o", "-type", "d", "-print" }
  end
  require("snacks").picker.pick(vim.tbl_extend("force", spec, {
    source = "claude_send_dirs",
    cwd = cwd,
    finder = function(_, ctx)
      return require("snacks.picker.source.proc").proc(ctx:opts({
        cmd = cmd,
        args = args,
        cwd = cwd,
        transform = function(item)
          item.cwd = cwd
          item.file = (item.text:gsub("^%./", ""))
          item.dir = true
        end,
      }), ctx)
    end,
    format = "file",
    preview = "directory",
  }))
end

return M
