{
  delib,
  lib,
  mylib,
  ...
}:
delib.module ({cfg, ...}: {
  name = "neovim.bars";
  meta.description = "Compose Neovim status and buffer displays from placement-independent Heirline components.";

  options = {
    enable = delib.boolOption true;
    modeEnds = mylib.atomicOption (lib.mkOption {
      type = lib.types.submodule {
        options = {
          left = lib.mkOption {
            type = lib.types.str;
            default = "█";
          };
          right = lib.mkOption {
            type = lib.types.str;
            default = "█";
          };
        };
      };
      default = {};
      description = "Literal left and right mode-indicator glyphs, selected together independently of the colorscheme.";
    });
    bufferAccent = delib.strOption "│" "Leading vertical accent glyph of each buffer tab, selected independently of the colorscheme.";
  };

  myconfig.ifEnabled.neovim.settings = {pkgs, ...}: {
    plugins.start = [
      pkgs.vimPlugins.heirline-nvim
      pkgs.vimPlugins.mini-icons
    ];
    initLua = ''
      vim.g.grimoire_bars = ${lib.generators.toLua {} {inherit (cfg) modeEnds bufferAccent;}}
    '';
    plugins.dev.grimoire-bars = {
      pure = ./config;
      impure = "~/grimoire/abstractions/modules/neovim/bars/config";
    };
  };
})
