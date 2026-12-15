{delib, ...}:
delib.module ({myconfig, ...}: {
  name = "neovim.languages.zsh";
  tests.fixture = ["neovim.languages" "neovim.treesitter"];
  meta.description = "Configure Zsh editing support in Neovim.";

  options.enable = delib.boolOption true;

  myconfig.ifEnabled.neovim.treesitter.registrations = {
    zsh = {
      grammars = with myconfig.neovim.treesitter.grammars; [zsh];
      filetypes = {zsh = "zsh";};
    };
  };
})
