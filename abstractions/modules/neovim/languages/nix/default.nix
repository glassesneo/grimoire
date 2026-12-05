{
  delib,
  lib,
  ...
}:
delib.module ({
  cfg,
  myconfig,
  ...
}: {
  name = "neovim.languages.nix";
  tests.fixture = ["neovim.languages" "neovim.lsp" "neovim.treesitter"];
  meta.description = "Configure Nix editing support in Neovim.";

  options = with delib; {
    enable = boolOption true;
    lsp = {
      enable = boolOption true;
      format = boolOption true;
    };
    treesitter = {
      enable = boolOption true;
      highlight = boolOption true;
      indent = boolOption true "Use Tree-sitter indentation when an indent query is available; otherwise retain filetype indentation.";
    };
  };

  myconfig.ifEnabled = {pkgs, ...}: {
    neovim.lsp.registrations = lib.optionalAttrs cfg.lsp.enable {
      nix = {
        filetypes = ["nix"];
        servers.nil_ls.format = cfg.lsp.format;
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
    neovim.treesitter.registrations = lib.optionalAttrs cfg.treesitter.enable {
      nix = {
        grammars = with myconfig.neovim.treesitter.grammars; [nix];
        filetypes = {nix = "nix";};
        inherit (cfg.treesitter) highlight indent;
      };
    };
  };
})
