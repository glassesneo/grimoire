{delib, ...}:
delib.module ({myconfig, ...}: {
  name = "neovim.languages.kdl";
  tests.fixture = ["neovim.languages" "neovim.treesitter"];
  meta.description = "Configure KDL editing support in Neovim.";

  options.enable = delib.boolOption true;

  myconfig.ifEnabled.neovim.treesitter.registrations = {
    kdl = {
      grammars = with myconfig.neovim.treesitter.grammars; [kdl];
      filetypes = {kdl = "kdl";};
    };
  };
})
