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
  name = "neovim.languages.c";
  tests.fixture = ["neovim.languages" "neovim.lsp" "neovim.treesitter"];
  meta.description = "Configure C and C++ editing support in Neovim.";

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
      c = {
        filetypes = [
          "c"
          "cpp"
        ];
        servers.clangd.format = cfg.lsp.format;
      };
    };
    neovim.treesitter.registrations = lib.optionalAttrs cfg.treesitter.enable {
      c = {
        grammars = with myconfig.neovim.treesitter.grammars; [
          c
          cpp
        ];
        filetypes = {
          c = "c";
          cpp = "cpp";
        };
        inherit (cfg.treesitter) highlight indent;
      };
    };
  };
})
