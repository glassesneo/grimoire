{delib, ...}:
delib.module ({myconfig, ...}: {
  name = "neovim.languages.nix";
  tests.fixture = ["neovim.languages" "neovim.lsp" "neovim.treesitter"];
  meta.description = "Configure Nix editing support in Neovim.";

  options.enable = delib.boolOption true;

  myconfig.ifEnabled = {pkgs, ...}: {
    neovim.lsp.registrations = {
      nix = {
        filetypes = ["nix"];
        servers.nil_ls.format = true;
        packages = [
          pkgs.alejandra
          pkgs.nil
        ];
        runtime = {
          pure = ./config;
          impure = "~/grimoire/abstractions/modules/neovim/languages/nix/config";
        };
      };
    };
    neovim.treesitter.registrations = {
      nix = {
        grammars = with myconfig.neovim.treesitter.grammars; [nix];
        filetypes = {nix = "nix";};
      };
    };
  };
})
