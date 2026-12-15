{delib, ...}:
delib.module {
  name = "neovim.languages.crystal";
  meta.description = "Configure Crystal editing support in Neovim.";

  options.enable = delib.boolOption true;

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
    neovim.lsp.registrations = {
      crystal = {
        filetypes = ["crystal"];
        servers.crystalline.format = true;
      };
    };
    neovim.treesitter.registrations = {
      crystal = {
        grammars = [grammar];
        filetypes = {crystal = "crystal";};
      };
    };
  };
}
