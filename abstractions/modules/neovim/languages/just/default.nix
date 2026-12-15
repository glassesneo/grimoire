{delib, ...}:
delib.module ({myconfig, ...}: {
  name = "neovim.languages.just";
  tests.fixture = ["neovim.languages" "neovim.treesitter"];
  meta.description = "Configure Just editing support in Neovim.";

  options.enable = delib.boolOption true;

  myconfig.ifEnabled.neovim.treesitter.registrations = {
    just = {
      grammars = with myconfig.neovim.treesitter.grammars; [just];
      filetypes = {just = "just";};
    };
  };
})
