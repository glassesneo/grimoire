{delib, ...}:
delib.module ({myconfig, ...}: {
  name = "neovim.languages.toml";
  tests.fixture = ["neovim.languages" "neovim.treesitter"];
  meta.description = "Configure TOML editing support in Neovim.";

  options.enable = delib.boolOption true;

  myconfig.ifEnabled.neovim.treesitter.registrations = {
    toml = {
      grammars = with myconfig.neovim.treesitter.grammars; [toml];
      filetypes = {toml = "toml";};
    };
  };
})
