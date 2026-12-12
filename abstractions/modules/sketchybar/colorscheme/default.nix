{
  delib,
  lib,
  ...
}: let
  toArgb = alpha: hex: "0x${alpha}${lib.removePrefix "#" hex}";
in
  delib.module ({myconfig, ...}: let
    inherit (myconfig.roles.colorscheme.resolved) palette;
  in {
    name = "sketchybar.colorscheme";
    tests.fixture = ["sketchybar" "roles.colorscheme"];
    meta = {
      description = "Give SketchyBar colors from the held color scheme's palette.";
      follows = ["colorscheme"];
    };

    options.enable = delib.boolOption true;

    myconfig.ifEnabled.sketchybar.colors = {
      textPrimary = toArgb "ff" palette.foreground;
      textMuted = toArgb "ff" palette.ansi.brightBlack;
      accent = toArgb "ff" palette.ansi.blue;
      statusError = toArgb "ff" palette.ansi.red;
      statusWarning = toArgb "ff" palette.ansi.yellow;
      statusCaution = toArgb "ff" palette.ansi.magenta;
      statusSuccess = toArgb "ff" palette.ansi.blue;
      statusCharging = toArgb "ff" palette.ansi.yellow;
      islandSurface = toArgb "26" palette.ansi.black;
      islandBorder = toArgb "40" palette.ansi.brightBlack;
      activeIndicator = toArgb "50" palette.ansi.red;
      quoteSurface = toArgb "cc" palette.background;
      quoteIdle = toArgb "70" palette.ansi.brightBlack;
      quoteAccents = [
        (toArgb "ff" palette.ansi.red)
        (toArgb "ff" palette.ansi.yellow)
        (toArgb "ff" palette.ansi.blue)
        (toArgb "ff" palette.ansi.magenta)
        (toArgb "ff" palette.ansi.cyan)
      ];
    };
  })
