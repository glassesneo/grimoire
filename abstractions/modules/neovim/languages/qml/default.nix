{delib, ...}:
delib.module ({myconfig, ...}: {
  name = "neovim.languages.qml";
  tests.fixture = ["neovim.languages" "neovim.treesitter"];
  meta.description = "Configure QML editing support in Neovim.";

  options.enable = delib.boolOption true;

  myconfig.ifEnabled.neovim.treesitter.registrations = {
    qml = {
      grammars = with myconfig.neovim.treesitter.grammars; [qmljs javascript];
      filetypes = {qml = "qmljs";};
    };
  };
})
