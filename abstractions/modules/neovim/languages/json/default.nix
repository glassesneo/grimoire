{delib, ...}:
delib.module ({myconfig, ...}: {
  name = "neovim.languages.json";
  tests.fixture = ["neovim.languages" "neovim.treesitter"];
  meta.description = "Configure JSON editing support in Neovim.";

  options.enable = delib.boolOption true;

  myconfig.ifEnabled.neovim.treesitter.registrations = {
    json = {
      grammars = with myconfig.neovim.treesitter.grammars; [json];
      filetypes = {json = "json";};
    };
  };
})
