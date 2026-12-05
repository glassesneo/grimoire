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
  name = "neovim.languages.typescript";
  tests.fixture = ["neovim.languages" "neovim.lsp" "neovim.treesitter"];
  meta.description = "Configure JavaScript and TypeScript editing support in Neovim.";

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
      typescript = {
        filetypes = [
          "javascript"
          "javascriptreact"
          "typescript"
          "typescriptreact"
        ];
        servers = {
          oxfmt.format = cfg.lsp.format;
          oxlint.format = false;
          vtsls.format = false;
        };
      };
    };
    neovim.treesitter.registrations = lib.optionalAttrs cfg.treesitter.enable {
      typescript = {
        grammars = with myconfig.neovim.treesitter.grammars; [
          javascript
          jsdoc
          regex
          tsx
          typescript
        ];
        filetypes = {
          javascript = "javascript";
          javascriptreact = "javascript";
          typescript = "typescript";
          typescriptreact = "tsx";
        };
        inherit (cfg.treesitter) highlight indent;
      };
    };
  };
})
