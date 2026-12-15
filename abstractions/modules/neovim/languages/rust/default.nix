{delib, ...}:
delib.module ({myconfig, ...}: {
  name = "neovim.languages.rust";
  tests.fixture = ["neovim.languages" "neovim.treesitter"];
  meta.description = "Configure Rust editing support in Neovim.";

  options.enable = delib.boolOption true;

  myconfig.ifEnabled.neovim.treesitter.registrations = {
    rust = {
      grammars = with myconfig.neovim.treesitter.grammars; [rust];
      filetypes = {rust = "rust";};
    };
  };
})
