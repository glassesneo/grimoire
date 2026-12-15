{delib, ...}:
delib.module ({myconfig, ...}: {
  name = "neovim.languages.c";
  tests.fixture = ["neovim.languages" "neovim.lsp" "neovim.treesitter"];
  meta.description = "Configure C and C++ editing support in Neovim.";

  options.enable = delib.boolOption true;

  myconfig.ifEnabled = {
    neovim.lsp.registrations = {
      c = {
        filetypes = [
          "c"
          "cpp"
        ];
        servers.clangd.format = true;
      };
    };
    neovim.treesitter.registrations = {
      c = {
        grammars = with myconfig.neovim.treesitter.grammars; [
          c
          cpp
        ];
        filetypes = {
          c = "c";
          cpp = "cpp";
        };
      };
    };
  };
})
