{
  delib,
  lib,
  ...
}: let
  colorschemeTheme = import ../themes.nix {inherit lib;};
in
  delib.module ({myconfig, ...}: {
    name = "elio.colorscheme";
    meta = {
      description = "Give elio a theme from the held color scheme's palette.";
      follows = ["colorscheme"];
    };

    options.enable = delib.boolOption true;

    myconfig.ifEnabled.elio.theme = colorschemeTheme myconfig.roles.colorscheme.resolved;
  })
