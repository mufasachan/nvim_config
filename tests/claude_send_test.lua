-- Tests of lua/claude_send, with a fake picker and sink (no UI, no agent):
--   nvim --headless --clean -u NONE -l tests/claude_send_test.lua
-- Function lists need the treesitter textobjects query: nvim-treesitter-textobjects
-- is taken from lazy.nvim's directory when there.
local root = vim.fs.dirname(vim.fs.dirname(vim.fs.abspath(debug.getinfo(1, "S").source:sub(2))))
vim.opt.rtp:prepend(root)
local textobjects = vim.fs.joinpath(vim.fn.stdpath("data"), "lazy", "nvim-treesitter-textobjects")
local has_textobjects = vim.uv.fs_stat(textobjects) ~= nil
if has_textobjects then vim.opt.rtp:append(textobjects) end

-- fakes ---------------------------------------------------------------------
local picker = { calls = {} }
function picker.pick(items, opts) picker.calls[#picker.calls + 1] = { kind = "pick", items = items, opts = opts } end
function picker.locations(source, opts) picker.calls[#picker.calls + 1] = { kind = "locations", source = source, opts = opts } end
local function last_call() return picker.calls[#picker.calls] end

local fixture_dir = vim.fn.tempname()
vim.fn.mkdir(fixture_dir, "p")
local sink = { pastes = {}, focused = 0, is_running = true, launched = 0 }
function sink.running() return sink.is_running end
function sink.launch() sink.launched = sink.launched + 1; sink.is_running = true end
function sink.ready() return true end
function sink.paste(text, submit) sink.pastes[#sink.pastes + 1] = { text = text, submit = submit }; return true end
function sink.focus() sink.focused = sink.focused + 1 end
function sink.cwd() return fixture_dir end
local function last_paste() return sink.pastes[#sink.pastes] end

require("claude_send").setup({ picker = picker, sink = sink })

-- fixture -------------------------------------------------------------------
local fixture = vim.fs.joinpath(fixture_dir, "fixture.lua")
vim.fn.writefile({
  "local M = {}",                                   -- 1
  "local function helper(x)",                       -- 2
  "  return x",                                     -- 3
  "end",                                            -- 4
  "function M.run(a)",                              -- 5
  "  table.sort(a, function(x, y) return x < y end)", -- 6
  "  return helper(a)",                             -- 7
  "end",                                            -- 8
  "M.assigned = function()",                        -- 9
  "  return 1",                                     -- 10
  "end",                                            -- 11
  "return M",                                       -- 12
}, fixture)
vim.cmd.edit(fixture)
local fixture_buf = vim.api.nvim_get_current_buf()

-- runner --------------------------------------------------------------------
local failures, count = 0, 0
local function test(name, fn, skip)
  count = count + 1
  if skip then
    print("SKIP " .. name .. " (" .. skip .. ")")
    return
  end
  picker.calls, sink.pastes = {}, {}
  local ok, err = pcall(fn)
  print((ok and "ok   " or "FAIL ") .. name .. (ok and "" or ("\n     " .. tostring(err))))
  if not ok then failures = failures + 1 end
end
local function eq(want, got, what)
  if not vim.deep_equal(want, got) then
    error(("%s: want %s, got %s"):format(what or "value", vim.inspect(want), vim.inspect(got)), 2)
  end
end
local function labels(items)
  return vim.tbl_map(function(i) return i.tag .. " " .. i.label end, items)
end
local function find(items, label)
  for _, i in ipairs(items) do
    if i.label == label then return i end
  end
  error("no item " .. label, 2)
end
local function action(opts, key)
  for _, a in ipairs(opts.actions) do
    if a.key == key then return a.fn end
  end
  error("no action " .. key, 2)
end

local context = require("claude_send.context")
local symbols = require("claude_send.symbols")
local claude_send = require("claude_send")
local no_ts = not has_textobjects and "nvim-treesitter-textobjects not found"

-- tests ---------------------------------------------------------------------
test("symbols: named, assigned, callbacks skipped", function()
  local got = vim.tbl_map(function(s) return { s.name, s.l1, s.l2 } end, symbols.get(fixture_buf))
  eq({ { "helper", 2, 4 }, { "M.run", 5, 8 }, { "M.assigned", 9, 11 } }, got, "symbols")
end, no_ts)

test("symbols.at: innermost around a line", function()
  local syms = { { name = "outer", kind = "class", l1 = 1, l2 = 20 }, { name = "inner", kind = "function", l1 = 5, l2 = 8 } }
  eq("inner", symbols.at(syms, 6).name)
  eq("outer", symbols.at(syms, 6, { class = true }).name)
  eq(nil, symbols.at(syms, 30))
end)

test("mention: relative to the agent's cwd, quoted when needed", function()
  local ctx = { cwd = fixture_dir }
  eq("@fixture.lua", context.mention(ctx, fixture))
  eq("@fixture.lua#L3", context.mention(ctx, fixture, 3, 3))
  eq("@fixture.lua#L3-9", context.mention(ctx, fixture, 3, 9))
  eq('@"a b.lua"', context.mention(ctx, vim.fs.joinpath(fixture_dir, "a b.lua")))
  eq("@/elsewhere/x.lua", context.mention(ctx, "/elsewhere/x.lua"))
end)

test("mention: a directory ends with /", function()
  local sub = vim.fs.joinpath(fixture_dir, "sub")
  vim.fn.mkdir(sub, "p")
  local ctx = { cwd = fixture_dir }
  eq("@sub/", context.mention(ctx, sub))
  eq("@sub/", context.mention(ctx, sub .. "/"))
end)

test("render: placeholders, alternatives, missing ones", function()
  vim.api.nvim_win_set_cursor(0, { 3, 0 })
  local ctx = context.capture()
  eq("Explain @fixture.lua#L3", context.render("Explain {this}", ctx))
  eq("@fixture.lua#L3-9", context.render("{this}", vim.tbl_extend("force", ctx, { range = { 3, 9 } })))
  eq("@fixture.lua#L3", context.render("{selection|line}", ctx))
  local text, missing = context.render("{selection} and {quickfix}", ctx)
  eq(nil, text)
  eq("selection", missing)
end)

test("menu: cursor items, functions, pickers, prompts in order", function()
  vim.api.nvim_win_set_cursor(0, { 7, 0 })
  claude_send.menu()
  local call = last_call()
  eq("pick", call.kind)
  eq({
    "cursor function M.run", "cursor line", "cursor file",
    "context every open buffer",
    "fn helper", "fn M.run", "fn M.assigned",
    "pick files…", "pick directories…", "pick buffers…", "pick git changes…", "pick workspace symbols…",
  }, vim.list_slice(labels(call.items), 1, 12))
  local prompts = vim.tbl_filter(function(i) return i.tag == "prompt" end, call.items)
  eq("explain", prompts[1].label)
  eq("Explain @fixture.lua#L7", prompts[1].text)
  eq("Send to Claude: fixture.lua", call.opts.title)
end, no_ts)

test("menu: <CR> pastes the picked items, mentions with a trailing space", function()
  vim.api.nvim_win_set_cursor(0, { 7, 0 })
  claude_send.menu()
  local call = last_call()
  action(call.opts, "enter")({ find(call.items, "function M.run"), find(call.items, "helper") })
  eq({ text = "@fixture.lua#L5-8 @fixture.lua#L2-4 ", submit = false }, last_paste())
end, no_ts)

test("menu: <C-s> submits", function()
  claude_send.menu()
  local call = last_call()
  action(call.opts, "ctrl-s")({ find(call.items, "file") })
  eq({ text = "@fixture.lua ", submit = true }, last_paste())
end)

test("menu: picking a sub-picker opens it, so does its key", function()
  claude_send.menu()
  local call = last_call()
  action(call.opts, "enter")({ find(call.items, "git changes…") })
  eq("git_changes", last_call().source)
  action(call.opts, "alt-w")({})
  eq("workspace_symbols", last_call().source)
end)

test("menu: visual selection comes first", function()
  claude_send.menu({ range = { 6, 7 } })
  local first = last_call().items[1]
  eq("selection", first.label)
  eq("@fixture.lua#L6-7", first.text)
end)

test("files: locations pasted as mentions; <M-l> lists their functions", function()
  claude_send.files()
  local call = last_call()
  eq("files", call.source)
  action(call.opts, "enter")({ { file = fixture }, { file = "/elsewhere/x.lua" } })
  eq("@fixture.lua @/elsewhere/x.lua ", last_paste().text)
  action(call.opts, "alt-l")({ { file = fixture } })
  eq({ "fn helper", "fn M.run", "fn M.assigned" }, labels(last_call().items))
end, no_ts)

test("files: <M-d> switches to directories and back, keeping the query", function()
  claude_send.files()
  action(last_call().opts, "alt-d")({}, { query = "lua" })
  local call = last_call()
  eq("dirs", call.source)
  eq("lua", call.opts.query)
  eq(false, (pcall(action, call.opts, "alt-l"))) -- no functions of a directory
  local sub = vim.fs.joinpath(fixture_dir, "sub")
  vim.fn.mkdir(sub, "p")
  action(call.opts, "enter")({ { file = sub } })
  eq("@sub/ ", last_paste().text)
  action(call.opts, "alt-d")({}, { query = "x" })
  eq("files", last_call().source)
  eq("x", last_call().opts.query)
end)

test("workspace symbols: a symbol's line becomes its whole function", function()
  claude_send.workspace_symbols()
  action(last_call().opts, "enter")({ { file = fixture, line = 5 } })
  eq("@fixture.lua#L5-8 ", last_paste().text)
end, no_ts)

test("multi-line texts are joined by newlines, without trailing space", function()
  vim.fn.setqflist({ { filename = fixture, lnum = 3, text = "here" }, { filename = fixture, lnum = 4, text = "there" } })
  claude_send.menu()
  local call = last_call()
  action(call.opts, "enter")({ find(call.items, "quickfix list"), find(call.items, "line") })
  eq("- fixture.lua:3: here\n- fixture.lua:4: there\n@fixture.lua#L7", last_paste().text)
  vim.fn.setqflist({})
end)

test("from the agent's terminal: context of the window beside it; abort refocuses it", function()
  vim.api.nvim_win_set_cursor(0, { 10, 0 })
  vim.cmd("vsplit | terminal")
  local ctx = context.capture()
  eq(true, ctx.from_term)
  eq(fixture, ctx.file)
  eq(10, ctx.cursor[1])
  local focused = sink.focused
  claude_send.menu()
  last_call().opts.on_close()
  vim.wait(500, function() return sink.focused > focused end)
  eq(focused + 1, sink.focused, "focus after abort")
  -- a pick does not refocus on close (the send does)
  claude_send.menu()
  local call = last_call()
  action(call.opts, "enter")({ call.items[1] })
  focused = sink.focused
  call.opts.on_close()
  vim.wait(300)
  eq(focused, sink.focused, "no focus after a pick")
  vim.cmd("bwipeout!")
end)

test("from the agent's terminal alone in its tab: context of the tab we came from", function()
  -- an unrelated tab first, so that "the last tab" differs from "the first one"
  vim.cmd("tabnew | 0tabmove | tabnext")
  vim.api.nvim_win_set_cursor(0, { 10, 0 })
  -- a sidebar focused last in that tab is skipped for the file beside it
  for _, sidebar in ipairs({ false, true }) do
    if sidebar then vim.cmd("vnew | setlocal buftype=nofile") end
    vim.cmd("tabnew | terminal")
    eq(1, #vim.api.nvim_tabpage_list_wins(0), "windows in the agent's tab")
    local ctx = context.capture()
    vim.cmd("bwipeout!")
    eq(true, ctx.from_term)
    eq(fixture, ctx.file)
    eq(10, ctx.cursor[1])
    if sidebar then vim.cmd("bwipeout!") end
  end
  vim.cmd("tabonly")
end)

test("send: launches the agent when not running, then pastes", function()
  sink.is_running = false
  local launched = sink.launched
  claude_send.send("hello")
  eq(launched + 1, sink.launched)
  vim.wait(3000, function() return #sink.pastes > 0 end)
  eq({ text = "hello", submit = false }, last_paste())
end)

test("setup: prompts replace the defaults", function()
  claude_send.setup({ picker = picker, sink = sink, prompts = { { "only", "Only {file}" } } })
  claude_send.prompts()
  eq({ "prompt only" }, labels(last_call().items))
  claude_send.setup({ picker = picker, sink = sink })
end)

print(("%d tests, %d failed"):format(count, failures))
vim.fn.delete(fixture_dir, "rf")
os.exit(failures == 0 and 0 or 1)
