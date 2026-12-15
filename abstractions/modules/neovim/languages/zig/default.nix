{delib, ...}:
delib.module ({myconfig, ...}: {
  name = "neovim.languages.zig";
  tests.fixture = ["neovim.languages" "neovim.lsp" "neovim.treesitter"];
  meta.description = "Configure Zig editing support in Neovim.";

  options.enable = delib.boolOption true;

  myconfig.ifEnabled = {
    neovim.lsp.registrations = {
      zig = {
        filetypes = [
          "zig"
          "zir"
        ];
        servers.zls.format = true;
      };
    };
    neovim.treesitter.registrations = {
      zig = {
        grammars = with myconfig.neovim.treesitter.grammars; [zig];
        filetypes = {zig = "zig";};
      };
    };
  };
})
