# claude_send

Send editor context to Claude Code from one menu: the function under the cursor, any function of the buffer, files, diagnostics, prompt templates. Items are pasted into Claude's input at its cursor as `@path#L10-40` mentions, **not submitted**, so you can insert them mid-sentence.

## Requirements

- Neovim ≥ 0.11
- [claudecode.nvim](https://github.com/coder/claudecode.nvim) (the default sink)
- A picker: fzf-lua, snacks.nvim, or none (`vim.ui.select`)
- Optional: nvim-treesitter-textobjects (lists functions when no language server runs)
- Optional, Linux only: the agent's cwd and the session picker are read from `/proc`

## Setup

```lua
require("claude_send").setup({
  picker = "fzf",       -- "fzf" | "snacks" | "select" | nil (auto) | adapter table
  sink = "claudecode",  -- or an adapter table (see sink.lua)
  prompts = {           -- replaces the defaults
    { "explain", "Explain {this}" },
    { "fix",     "Can you fix {this}?" },
  },
})
```

## Usage

Write a sentence in Claude, press `<M-s>`, type part of a function name, `<CR>`: the mention is inserted, and you keep typing.

The menu (`<leader>as`) lists, for the current buffer (or the window beside Claude's terminal; the last tab's when Claude is alone in its tab):

| Tag       | Items                                                                        |
|-----------|------------------------------------------------------------------------------|
| `cursor`  | selection, function, class, line, file                                       |
| `context` | diagnostics (buffer/all), quickfix, every open buffer                        |
| `fn`…     | every function, method and class of the buffer                               |
| `pick`    | sub-pickers: files…, directories…, buffers…, git changes…, workspace symbols… |
| `prompt`  | prompt templates, rendered here                                              |

Workspace symbols are sent as their whole function, not just its first line.

## Keybinds

As set in `lua/plugins/claude.lua`:

| Key          | Mode     | Action                                                        |
|--------------|----------|---------------------------------------------------------------|
| `<leader>as` | n, v     | Send menu                                                     |
| `<M-s>`      | terminal | Send menu, from Claude's terminal                             |
| `<leader>aF` | n        | Files picker                                                  |
| `<leader>ai` | n, v     | Prompt templates                                              |
| `<leader>ap` | n, v     | Pick a Claude session (`/resume`); visual: send selection to it |
| `<leader>an` | n, v     | New Claude session (`/clear`); visual: send selection to it   |

In the pickers:

| Key                               | Action                                     |
|-----------------------------------|--------------------------------------------|
| `<CR>`                            | paste                                      |
| `<Tab>`                           | mark several (pasted together)             |
| `<C-s>`                           | paste and submit                           |
| `<M-f>` `<M-d>` `<M-b>` `<M-g>` `<M-w>` | menu: files, directories, buffers, git changes, workspace symbols |
| `<M-l>`                           | files/buffers/git: functions of that file  |
| `<M-d>`                           | files/directories: switch to the other (keeps the query) |
| `<C-r>`                           | sessions: restart Claude on it             |
| `<C-g>`                           | sessions: this project / all projects      |

Extra keys need fzf-lua or snacks; `vim.ui.select` only does `<CR>`, one item at a time.

## Command

```
:ClaudeSend [menu|functions|files|dirs|buffers|git|symbols|prompts|sessions|new]
:'<,'>ClaudeSend          " menu, with those lines as the selection
```

## Lua API

```lua
local cs = require("claude_send")
cs.menu()  cs.functions(file?)  cs.files()  cs.dirs()  cs.buffers()  cs.git_changes()
cs.workspace_symbols()  cs.prompts()
cs.send("text", { submit = false })   -- launches Claude if needed
cs.sessions.pick({ config_dir = "~/.config/claude-2" })  cs.sessions.new_session()
```

## Placeholders

`{this}` selection or line · `{selection}` · `{line}` · `{file}` · `{function}` · `{class}` · `{diagnostics}` · `{diagnostics_all}` · `{quickfix}` · `{buffers}`. `{function|line}` takes the first available. A template whose placeholders don't apply is hidden. Add your own:

```lua
require("claude_send.context").placeholders.branch = function(ctx)
  return vim.fn.systemlist("git branch --show-current")[1]
end
```

## Checks

```
:checkhealth claude_send
nvim --headless --clean -u NONE -l tests/claude_send_test.lua
```
