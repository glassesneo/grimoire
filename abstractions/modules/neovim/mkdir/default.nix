{delib, ...}:
delib.module {
  name = "neovim.mkdir";
  meta.description = "Create missing parent directories when saving ordinary Neovim files.";

  options.enable = delib.boolOption true;

  myconfig.ifEnabled.neovim.settings = _: {
    plugins.dev.grimoire-mkdir = {
      pure = ./config;
      impure = "~/grimoire/abstractions/modules/neovim/mkdir/config";
    };
  };
}
