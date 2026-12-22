local cmp_plugin = { "saghen/blink.cmp" }
cmp_plugin.dependencies = { "rcarriga/cmp-dap", "benborla/at-file.nvim" }

-- use a release tag to download pre-built binaries
cmp_plugin.version = "1.*"

-- source https://www.reddit.com/r/neovim/comments/1hneftb/get_completions_in_daprepl_buffer_with_blinkcmp/?show=original
-- thanks
local function is_dap_buffer()
  return require("cmp_dap").is_dap_buffer()
end

---@module 'blink.cmp'
---@type blink.cmp.Config
cmp_plugin.opts = {
  enabled = function()
    return vim.bo.buftype ~= "prompt" or is_dap_buffer()
  end,
  -- 'default' (recommended) for mappings similar to built-in completions (C-y to accept)
  -- 'super-tab' for mappings similar to vscode (tab to accept)
  -- 'enter' for enter to accept
  -- 'none' for no mappings
  -- All presets have the following mappings :h blink-cmp-config-keymap
  -- C-space: Open menu or open docs if already open
  -- C-n/C-p or Up/Down: Select next/previous item
  -- C-e: Hide menu
  -- C-k: Toggle signature help (if signature.enabled = true)
  keymap = {
    preset = "enter",
    -- the "enter" preset has no <C-y>; accept the selected (or first) item
    ["<C-y>"] = { "select_and_accept", "fallback" },
    ["<C-u>"] = { "scroll_documentation_up", "fallback" },
    ["<C-d>"] = { "scroll_documentation_down", "fallback" },
    ["<C-n>"] = { "snippet_forward", "fallback_to_mappings" },
    ["<C-p>"] = { "snippet_backward", "fallback_to_mappings" },
    ["<Tab>"] = { "select_next", "fallback_to_mappings" },
    ["<S-Tab>"] = { "select_prev", "fallback_to_mappings" },
  },

  appearance = {
    -- 'mono' (default) for 'Nerd Font Mono' or 'normal' for 'Nerd Font'
    -- Adjusts spacing to ensure icons are aligned
    nerd_font_variant = "mono",
  },

  -- (Default) Only show the documentation popup when manually triggered
  completion = {
    documentation = { auto_show = false },
  },

  snippets = {
    preset = "luasnip",
  },

  sources = {
    default = function()
      if is_dap_buffer() then
        return { "dap", "snippets", "buffer" }
      end
      return { "lsp", "path", "snippets", "buffer", "lazydev", "at_file" }
      -- return { "lsp", "path", "snippets", "buffer" }
    end,
    providers = {
      dap = { name = "dap", module = "blink.compat.source" },
      buffer = {
        opts = {
          -- words from every loaded file buffer, not only the visible ones
          -- (e.g. identifiers from code while writing a Claude prompt)
          get_bufnrs = function()
            return vim.tbl_filter(function(buf)
              return vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].buftype == ""
            end, vim.api.nvim_list_bufs())
          end,
        },
      },
      lazydev = {
        name = "LazyDev",
        module = "lazydev.integrations.blink",
        -- make lazydev completions top priority (see `:h blink.cmp`)
        score_offset = 100,
      },
      at_file = {
        name = "AtFile",
        module = "at-file",
        score_offset = 100,
        opts = {
          trigger = "@",
          insert_format = "relative", -- "relative" | "absolute" | "prefixed"
          root = "auto",              -- "auto" | "git" | "cwd" | fun(bufnr): string
          -- the built-in enumerator lists files only; this one adds folders (shown with a trailing "/")
          enumerator = function(root)
            return vim.fn.systemlist({
              "fd", "--type", "f", "--type", "d", "--hidden", "--exclude", ".git", "--color", "never", ".", root,
            })
          end,
        },
      },
    },
  },
  signature = { enabled = true },
  -- (Default) Rust fuzzy matcher for typo resistance and significantly better performance
  -- You may use a lua implementation instead by using `implementation = "lua"` or fallback to the lua implementation,
  -- when the Rust fuzzy matcher is not available, by using `implementation = "prefer_rust"`
  --
  -- See the fuzzy documentation for more information
  fuzzy = { implementation = "prefer_rust_with_warning" },
}
cmp_plugin.opts_extend = { "sources.default" }

local M_blink_compat = { "saghen/blink.compat", version = "2.*", lazy = true, opts = {} }
local atfile_plugin = { "benborla/at-file.nvim", lazy = true }

return { cmp_plugin, M_blink_compat, atfile_plugin }
