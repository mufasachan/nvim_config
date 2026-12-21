require("user.options")

require("user.lazy")

require("user.ft")
require("user.neovide")
require("user.plugins")

vim.cmd.packadd("nohlsearch")

require("user.autocommands")
require("user.keymappings")

-- vim.cmd.colorscheme("rose-pine")
vim.o.background = "dark" -- set before the colorscheme so it loads the right variant
vim.cmd.colorscheme("rosebones")

-- Tell TUIs started from nvim's terminal (Claude Code "auto" theme, etc.) whether
-- the background is light or dark. COLORFGBG = "<fg>;<bg>": bg 15 => light, 0 => dark.
local function sync_colorfgbg()
  vim.env.COLORFGBG = vim.o.background == "light" and "0;15" or "15;0"
end
sync_colorfgbg()
vim.api.nvim_create_autocmd("OptionSet", { pattern = "background", callback = sync_colorfgbg })

-- Toggle light/dark (zenbones/rosebones, rose-pine, tokyonight... all react to 'background')
vim.keymap.set("n", "<leader>ub", function()
  vim.o.background = vim.o.background == "light" and "dark" or "light"
end, { desc = "Toggle light/dark background" })

vim.o.fillchars = "eob: "

vim.lsp.enable({ "vtsls", "basedpyright", "nixd", "lua_ls" })
