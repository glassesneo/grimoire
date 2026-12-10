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
  name = "neovim.languages.lua";
  meta.description = "Configure Lua editing support in Neovim.";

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

  myconfig.ifEnabled = {
    neovim.lsp.registrations = lib.optionalAttrs cfg.lsp.enable {
      lua = {
        filetypes = ["lua"];
        servers.emmylua_ls.format = cfg.lsp.format;
        runtime = {
          pure = ./config;
          impure = "~/grimoire/abstractions/modules/neovim/languages/lua/config";
        };
      };
    };
    neovim.treesitter.registrations = lib.optionalAttrs cfg.treesitter.enable {
      lua = {
        grammars = with myconfig.neovim.treesitter.grammars; [lua];
        filetypes = {lua = "lua";};
        inherit (cfg.treesitter) highlight indent;
      };
    };
  };
})
