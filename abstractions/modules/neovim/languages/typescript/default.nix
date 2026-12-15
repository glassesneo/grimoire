{delib, ...}:
delib.module ({myconfig, ...}: {
  name = "neovim.languages.typescript";
  tests.fixture = ["neovim.languages" "neovim.lsp" "neovim.treesitter"];
  meta.description = "Configure JavaScript and TypeScript editing support in Neovim.";

  options.enable = delib.boolOption true;

  myconfig.ifEnabled = {
    neovim.lsp.registrations = {
      typescript = {
        filetypes = [
          "javascript"
          "javascriptreact"
          "typescript"
          "typescriptreact"
        ];
        servers = {
          oxfmt.format = true;
          oxlint.format = false;
          vtsls.format = false;
        };
      };
    };
    neovim.treesitter.registrations = {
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
      };
    };
  };
})
