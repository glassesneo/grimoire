{
  delib,
  lib,
  mylib,
  ...
}:
delib.module ({myconfig, ...}: let
  inherit (myconfig.roles.colorscheme) resolved;
  name = lib.concatStringsSep " " (lib.filter (part: part != null) [resolved.name resolved.variant]);

  hexDigit = {
    "0" = 0;
    "1" = 1;
    "2" = 2;
    "3" = 3;
    "4" = 4;
    "5" = 5;
    "6" = 6;
    "7" = 7;
    "8" = 8;
    "9" = 9;
    a = 10;
    b = 11;
    c = 12;
    d = 13;
    e = 14;
    f = 15;
    A = 10;
    B = 11;
    C = 12;
    D = 13;
    E = 14;
    F = 15;
  };
  hexByte = pair: hexDigit.${builtins.substring 0 1 pair} * 16 + hexDigit.${builtins.substring 1 1 pair};
  srgb = r: g: b: {
    red = r / 255.0;
    green = g / 255.0;
    blue = b / 255.0;
    alpha = 1;
    colorSpace = "srgb";
  };
  fromHex = hex:
    srgb
    (hexByte (builtins.substring 1 2 hex))
    (hexByte (builtins.substring 3 2 hex))
    (hexByte (builtins.substring 5 2 hex));

  cubeSteps = [0 95 135 175 215 255];
  cube =
    lib.genList (i: let
      r = i / 36;
      g = lib.mod (i / 6) 6;
      b = lib.mod i 6;
    in {
      name = toString (16 + i);
      value = srgb (builtins.elemAt cubeSteps r) (builtins.elemAt cubeSteps g) (builtins.elemAt cubeSteps b);
    })
    216;
  grays =
    lib.genList (i: let
      v = 8 + 10 * i;
    in {
      name = toString (232 + i);
      value = srgb v v v;
    })
    24;
  paletteBase = builtins.listToAttrs (cube ++ grays);

  hash = lib.toUpper (builtins.hashString "sha256" name);
  themeId = "custom-${builtins.substring 0 8 hash}-${builtins.substring 8 4 hash}-${builtins.substring 12 4 hash}-${builtins.substring 16 4 hash}-${builtins.substring 20 12 hash}";
  theme = {
    id = themeId;
    inherit name;
    appearance = "dark";
    createdAt = 0;
    source.ghosttyFile.fileName = name;
    palette = {
      background = fromHex resolved.palette.background;
      foreground = fromHex resolved.palette.foreground;
      cursor = fromHex resolved.palette.cursor;
      cursorText = fromHex resolved.palette.cursorText;
      selectionBackground = fromHex resolved.palette.selectionBackground;
      selectionForeground = fromHex resolved.palette.selectionForeground;
      ansi = map (ansiName: fromHex resolved.palette.ansi.${ansiName}) mylib.colorschemes.ansiNames;
      paletteOverrides = {};
      paletteHarmonious = false;
      paletteGenerate = false;
      inherit paletteBase;
    };
  };
in {
  name = "rex.client.colorscheme";
  meta = {
    description = "Give Rex the held color scheme as its dark theme.";
    follows = ["colorscheme"];
  };

  options.enable = delib.boolOption true;

  hjem.ifEnabled.platform.darwin.defaults."com.superlogical.rex".settings = {
    "Workspace.customThemes" = mylib.plist.data (builtins.toJSON [theme]);
    "Workspace.darkThemeID" = themeId;
  };
})
