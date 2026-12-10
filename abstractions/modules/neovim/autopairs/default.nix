{delib, ...}:
delib.module {
  name = "neovim.autopairs";
  meta.description = "Insert paired delimiters and track generated closers in Neovim.";

  options.enable = delib.boolOption true;

  myconfig.ifEnabled.neovim.settings = _: {
    plugins.dev.grimoire-autopairs = {
      pure = ./config;
      impure = "~/grimoire/abstractions/modules/neovim/autopairs/config";
    };
  };
}
