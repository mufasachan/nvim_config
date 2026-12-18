-- Picker adapter: vim.ui.select, for when neither fzf-lua nor snacks is there.
-- One item at a time, and only the default action (no extra keys).
local pickers = require("claude_send.pickers")

local M = {}

local function default_action(opts)
  for _, a in ipairs(opts.actions) do
    if a.key == "enter" then return a end
  end
  return opts.actions[1]
end

local function select(choices, format, opts)
  vim.ui.select(choices, { prompt = opts.title, format_item = format }, function(choice)
    if choice then default_action(opts).fn({ choice }) end
    if opts.on_close then opts.on_close() end
  end)
end

function M.pick(items, opts)
  select(items, pickers.display, opts)
end

local function git(cwd, args)
  local res = vim.system(vim.list_extend({ "git", "-C", cwd }, args), { text = true }):wait()
  return res.code == 0 and vim.split(res.stdout, "\n", { trimempty = true }) or nil
end

---Candidate locations of `source`; nil and a message when there are none to list.
local function candidates(source, done)
  local cwd = vim.fn.getcwd()
  local out = {}
  if source == "files" then
    local files = git(cwd, { "ls-files", "--cached", "--others", "--exclude-standard" })
      or vim.tbl_filter(function(f) return vim.fn.isdirectory(f) == 0 end, vim.fn.glob("**/*", false, true))
    for _, f in ipairs(files) do out[#out + 1] = { file = vim.fs.joinpath(cwd, f) } end
  elseif source == "dirs" then
    -- the directories of git's files (so ignored ones are left out), else all
    local files = git(cwd, { "ls-files", "--cached", "--others", "--exclude-standard" })
    local dirs, seen = {}, {}
    if files then
      for _, f in ipairs(files) do
        local d = vim.fs.dirname(f)
        while d ~= "." and d ~= "" and not seen[d] do
          seen[d] = true
          dirs[#dirs + 1] = d
          d = vim.fs.dirname(d)
        end
      end
      table.sort(dirs)
    else
      dirs = vim.tbl_filter(function(f) return vim.fn.isdirectory(f) == 1 end, vim.fn.glob("**/*", false, true))
    end
    for _, d in ipairs(dirs) do out[#out + 1] = { file = vim.fs.joinpath(cwd, d) } end
  elseif source == "buffers" then
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      local name = vim.api.nvim_buf_get_name(buf)
      if vim.bo[buf].buflisted and name ~= "" then out[#out + 1] = { file = name } end
    end
  elseif source == "git_changes" then
    local root = (git(cwd, { "rev-parse", "--show-toplevel" }) or {})[1]
    for _, l in ipairs(root and git(root, { "status", "--porcelain" }) or {}) do
      local f = l:sub(4):gsub("^.* %-> ", "")
      out[#out + 1] = { file = vim.fs.joinpath(root, f) }
    end
  elseif source == "workspace_symbols" then
    return vim.ui.input({ prompt = "Workspace symbol: " }, function(query)
      if not query then return done(nil) end
      local responses = vim.lsp.buf_request_sync(0, "workspace/symbol", { query = query }, 3000) or {}
      for _, resp in pairs(responses) do
        for _, s in ipairs(resp.result or {}) do
          local loc = s.location
          if loc and loc.uri and loc.range then
            out[#out + 1] = { file = vim.uri_to_fname(loc.uri), line = loc.range.start.line + 1, name = s.name }
          end
        end
      end
      done(out)
    end)
  end
  done(out)
end

function M.locations(source, opts)
  candidates(source, function(locs)
    if not locs or #locs == 0 then
      if locs then vim.notify("Nothing to list", vim.log.levels.INFO, { title = "claude_send" }) end
      if opts.on_close then opts.on_close() end
      return
    end
    select(locs, function(l)
      local path = vim.fn.fnamemodify(l.file, ":~:.")
      return l.name and ("%s  %s:%d"):format(l.name, path, l.line) or path
    end, vim.tbl_extend("force", opts, {
      actions = { { key = "enter", desc = "", fn = function(picked) default_action(opts).fn(picked) end } },
    }))
  end)
end

return M
