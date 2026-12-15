{delib, ...}:
delib.module ({myconfig, ...}: {
  name = "neovim.languages.python";
  tests.fixture = ["neovim.languages" "neovim.lsp" "neovim.treesitter"];
  meta.description = "Configure Python editing support in Neovim.";

  options.enable = delib.boolOption true;

  myconfig.ifEnabled = {
    neovim.lsp.registrations = {
      python = {
        filetypes = ["python"];
        servers = {
          ruff.format = true;
          ty.format = false;
        };
      };
    };
    neovim.treesitter.registrations = {
      python = {
        grammars = with myconfig.neovim.treesitter.grammars; [python];
        filetypes = {python = "python";};
      };
    };
  };
})
