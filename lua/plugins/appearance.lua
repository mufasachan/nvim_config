local rose_pine_opts = {
  styles = { transparency = true },
  variant = "auto", -- "moon" when background=dark, "dawn" when background=light
  dark_variant = "moon",
  highlight_groups = {
    DashboardHeader = { fg = "gold" },
    DashboardIcon = { fg = "rose" },
    DashboardDesc = { fg = "rose" },
    DashboardKey = { fg = "iris" },
    DapBreakpoint = { fg = "love" },
  },
}

-- test
local opts_nightfox = {
  options = {
    transparent = true,
  },
}

return {
  { "EdenEast/nightfox.nvim", priority = 1000, opts = opts_nightfox },
  { "rose-pine/neovim",       priority = 1000, name = "rose-pine",  opts = rose_pine_opts },
  { "rebelot/kanagawa.nvim",  priority = 1000 },
  { "folke/tokyonight.nvim",  priority = 1000 },
  {
    "zenbones-theme/zenbones.nvim",
    -- Optionally install Lush. Allows for more configuration or extending the colorscheme
    -- If you don't want to install lush, make sure to set g:zenbones_compat = 1
    -- In Vim, compat mode is turned on as Lush only works in Neovim.
    dependencies = "rktjmp/lush.nvim",
    lazy = false,
    priority = 1000,
  }
}
