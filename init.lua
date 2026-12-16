require("user.options")

require("user.lazy")

require("user.ft")
require("user.neovide")
require("user.plugins")

vim.cmd.packadd("nohlsearch")

require("user.autocommands")
require("user.keymappings")

-- with alacritty bloodmoon theme
vim.cmd.colorscheme("rose-pine")
vim.o.fillchars = "eob: "

vim.lsp.enable({ "basedpyright", "nixd", "lua_ls" })
