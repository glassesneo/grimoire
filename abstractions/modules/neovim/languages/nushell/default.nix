{delib, ...}:
delib.module ({myconfig, ...}: {
  name = "neovim.languages.nushell";
  tests.fixture = ["neovim.languages" "neovim.lsp" "neovim.treesitter"];
  meta.description = "Configure Nushell editing support in Neovim.";

  options.enable = delib.boolOption true;

  myconfig.ifEnabled = {
    neovim.lsp.registrations = {
      nushell = {
        filetypes = ["nu"];
        servers.nushell.format = true;
      };
    };
    neovim.treesitter.registrations = {
      nushell = {
        grammars = with myconfig.neovim.treesitter.grammars; [nu];
        filetypes = {nu = "nu";};
      };
    };
  };
})
