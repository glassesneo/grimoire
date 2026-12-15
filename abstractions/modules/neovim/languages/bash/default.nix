{delib, ...}:
delib.module ({myconfig, ...}: {
  name = "neovim.languages.bash";
  tests.fixture = ["neovim.languages" "neovim.treesitter"];
  meta.description = "Configure Bash editing support in Neovim.";

  options.enable = delib.boolOption true;

  myconfig.ifEnabled.neovim.treesitter.registrations = {
    bash = {
      grammars = with myconfig.neovim.treesitter.grammars; [bash];
      filetypes = {
        sh = "bash";
        bash = "bash";
      };
    };
  };
})
