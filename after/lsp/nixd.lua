-- Home Manager option completion, evaluated from the project's flake.
-- Only kicks in when the LSP root has a flake.nix (e.g. ~/dotfiles).
return {
  before_init = function(_, config)
    local root = config.root_dir
    if not (root and vim.uv.fs_stat(root .. "/flake.nix")) then
      return
    end
    local flake = ('(builtins.getFlake "%s")'):format(root)
    config.settings = vim.tbl_deep_extend("force", config.settings or {}, {
      nixd = {
        nixpkgs = { expr = ("import %s.inputs.nixpkgs { }"):format(flake) },
        formatting = { command = { "nixfmt" } },
        options = {
          home_manager = {
            expr = flake .. ".nixosConfigurations.nixos.options.home-manager.users.type.getSubOptions [ ]",
          },
        },
      },
    })
  end,
}
