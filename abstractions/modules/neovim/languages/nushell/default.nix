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
  name = "neovim.languages.nushell";
  tests.fixture = ["neovim.languages" "neovim.lsp" "neovim.treesitter"];
  meta.description = "Configure Nushell editing support in Neovim.";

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
      nushell = {
        filetypes = ["nu"];
        servers.nushell.format = cfg.lsp.format;
      };
    };
    neovim.treesitter.registrations = lib.optionalAttrs cfg.treesitter.enable {
      nushell = {
        grammars = with myconfig.neovim.treesitter.grammars; [nu];
        filetypes = {nu = "nu";};
        inherit (cfg.treesitter) highlight indent;
      };
    };
  };
})
