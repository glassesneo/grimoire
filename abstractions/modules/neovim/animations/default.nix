{delib, ...}:
delib.module {
  name = "neovim.animations";
  meta.description = "Animate Neovim edits and movement while preserving existing key semantics.";

  options.enable = delib.boolOption true;

  myconfig.ifEnabled.neovim.settings = {pkgs, ...}: {
    plugins.opt = [
      pkgs.vimPlugins.tiny-glimmer-nvim
      pkgs.vimPlugins.cinnamon-nvim
    ];
    plugins.dev.grimoire-animations = {
      pure = ./config;
      impure = "~/grimoire/abstractions/modules/neovim/animations/config";
    };
  };
}
