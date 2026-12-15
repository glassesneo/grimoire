{delib, ...}:
delib.module ({myconfig, ...}: {
  name = "neovim.languages.lua";
  meta.description = "Configure Lua editing support in Neovim.";

  options.enable = delib.boolOption true;

  myconfig.ifEnabled = {
    neovim.lsp.registrations = {
      lua = {
        filetypes = ["lua"];
        servers.emmylua_ls.format = true;
        runtime = {
          pure = ./config;
          impure = "~/grimoire/abstractions/modules/neovim/languages/lua/config";
        };
      };
    };
    neovim.treesitter.registrations = {
      lua = {
        grammars = with myconfig.neovim.treesitter.grammars; [lua];
        filetypes = {lua = "lua";};
      };
    };
  };
})
