{
  delib,
  inputs,
  ...
}:
delib.module {
  name = "neovim.languages.moonbit";
  meta.description = "Configure MoonBit editing support in Neovim.";

  options.enable = delib.boolOption true;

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
    neovim.lsp.registrations = {
      moonbit = {
        filetypes = ["moonbit"];
        servers.moonbit_lsp.format = true;
        runtime = {
          pure = ./config;
          impure = "~/grimoire/abstractions/modules/neovim/languages/moonbit/config";
        };
      };
    };
    neovim.treesitter.registrations = {
      moonbit = {
        grammars = [grammar];
        filetypes = {moonbit = "moonbit";};
      };
    };
  };
}
