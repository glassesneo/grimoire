{
  delib,
  inputs,
  ...
}:
delib.module {
  name = "neovim.motion";
  meta.description = "Provide search and line-movement aids in Neovim.";

  options.enable = delib.boolOption true;

  myconfig.ifEnabled.neovim.settings = {pkgs, ...}: {
    plugins.start = [
      pkgs.vimPlugins.mini-jump
      (pkgs.vimUtils.buildVimPlugin {
        pname = "eyeliner.nvim";
        inherit (inputs._meta.eyeliner-nvim) version;
        src = inputs.eyeliner-nvim;
      })
      pkgs.vimPlugins.numb-nvim
    ];
    plugins.dev.grimoire-motion = {
      pure = ./config;
      impure = "~/grimoire/abstractions/modules/neovim/motion/config";
    };
  };
}
