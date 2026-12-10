{
  delib,
  lib,
  ...
}:
delib.module ({cfg, ...}: {
  name = "neovim.languages.crystal";
  meta.description = "Configure Crystal editing support in Neovim.";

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

  myconfig.ifEnabled = {pkgs, ...}: let
    raw = pkgs.tree-sitter-grammars.tree-sitter-crystal;
    # tree-sitter-crystal ships Neovim queries under queries/nvim rather than
    # queries/crystal, which grammarToPlugin does not discover on its own.
    grammar = pkgs.runCommandLocal "tree-sitter-crystal" {inherit (raw) version;} ''
      mkdir -p "$out/queries"
      ln -s "${raw}/parser" "$out/parser"
      ln -s "${raw}/queries/nvim" "$out/queries/crystal"
    '';
  in {
    neovim.lsp.registrations = lib.optionalAttrs cfg.lsp.enable {
      crystal = {
        filetypes = ["crystal"];
        servers.crystalline.format = cfg.lsp.format;
      };
    };
    neovim.treesitter.registrations = lib.optionalAttrs cfg.treesitter.enable {
      crystal = {
        grammars = [grammar];
        filetypes = {crystal = "crystal";};
        inherit (cfg.treesitter) highlight indent;
      };
    };
  };
})
