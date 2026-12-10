{delib, ...}:
delib.module {
  name = "neovim.undo";
  meta.description = "Browse Neovim undo branches and changes with Snacks.";

  options.enable = delib.boolOption true;

  myconfig.ifEnabled.neovim.snacks.picker.enabled = true;

  myconfig.ifEnabled.neovim.settings = _: {
    plugins.dev.grimoire-undo = {
      pure = ./config;
      impure = "~/grimoire/abstractions/modules/neovim/undo/config";
    };
  };
}
