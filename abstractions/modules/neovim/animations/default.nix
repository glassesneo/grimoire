{
  delib,
  lib,
  ...
}:
delib.module ({cfg, ...}: {
  name = "neovim.animations";
  meta.description = "Animate Neovim edits and movement while preserving existing key semantics.";
  options = {
    enable = delib.boolOption true;
    edit.enable = delib.boolOption true;
    scroll.enable = delib.boolOption true;
  };

  myconfig.ifEnabled.neovim.settings = {pkgs, ...}: {
    plugins.start =
      lib.optionals cfg.edit.enable [pkgs.vimPlugins.tiny-glimmer-nvim]
      ++ lib.optionals cfg.scroll.enable [pkgs.vimPlugins.cinnamon-nvim];
    initLua = ''
      vim.g.grimoire_animations = ${lib.generators.toLua {} {
        edit = cfg.edit.enable;
        scroll = cfg.scroll.enable;
      }}
    '';
    plugins.dev.grimoire-animations = {
      pure = ./config;
      impure = "~/grimoire/abstractions/modules/neovim/animations/config";
    };
  };
})
