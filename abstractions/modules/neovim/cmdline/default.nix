{
  delib,
  lib,
  ...
}:
delib.module ({myconfig, ...}: {
  name = "neovim.cmdline";
  meta.description = "Present Neovim command, search, and message UI with ui2 and a centered command-line popup.";
  options.enable = delib.boolOption true;

  myconfig.ifEnabled.neovim.settings = {pkgs, ...}: {
    plugins.start = [pkgs.vimPlugins.tiny-cmdline-nvim];
    initLua = ''
      vim.g.grimoire_cmdline = ${lib.generators.toLua {} {inherit (myconfig.neovim) border;}}
    '';
    plugins.dev.grimoire-cmdline = {
      pure = ./config;
      impure = "~/grimoire/abstractions/modules/neovim/cmdline/config";
    };
  };
})
