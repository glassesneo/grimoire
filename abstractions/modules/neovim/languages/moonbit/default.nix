{
  delib,
  inputs,
  lib,
  ...
}:
delib.module ({cfg, ...}: {
  name = "neovim.languages.moonbit";
  meta.description = "Configure MoonBit editing support in Neovim.";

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
    grammar = pkgs.tree-sitter.buildGrammar {
      language = "moonbit";
      version = "0-unstable-${builtins.substring 0 7 inputs._meta.tree-sitter-moonbit.rev}";
      src = inputs.tree-sitter-moonbit;
    };
  in {
    neovim.settings.initLua = ''
      vim.filetype.add({ extension = { mbt = "moonbit" } })
    '';
    neovim.lsp.registrations = lib.optionalAttrs cfg.lsp.enable {
      moonbit = {
        filetypes = ["moonbit"];
        servers.moonbit_lsp.format = cfg.lsp.format;
        runtime = {
          pure = ./config;
          impure = "~/grimoire/abstractions/modules/neovim/languages/moonbit/config";
        };
      };
    };
    neovim.treesitter.registrations = lib.optionalAttrs cfg.treesitter.enable {
      moonbit = {
        grammars = [grammar];
        filetypes = {moonbit = "moonbit";};
        inherit (cfg.treesitter) highlight indent;
      };
    };
  };
})
