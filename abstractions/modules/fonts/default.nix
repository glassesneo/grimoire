{
  delib,
  inputs,
  lib,
  ...
}: let
  entry = lib.types.submodule {
    options = {
      package = delib.packageOption;
      family = lib.mkOption {type = lib.types.nonEmptyStr;};
    };
  };
in
  delib.module ({cfg, ...}: {
    name = "fonts";
    meta.description = "Register font families for applications and install their packages as real files in the user's font directory.";
    tests.fixture = ["imprynt"];

    options = with delib; {
      enable = boolOption true;
      entries = attrsOfOption entry {} "Font families by reference name; every registered package is installed while fonts are enabled.";
      packages = readOnly (defaultText (listOfOption lib.types.package (lib.unique (map (font: font.package) (lib.attrValues cfg.entries)))) (lib.literalMD "the unique packages in `fonts.entries`"));
    };

    myconfig.always = {pkgs, ...}: {
      fonts.entries = {
        miracode = {
          package = pkgs.miracode;
          family = "Miracode";
        };
        maple-nf-jp = {
          package = pkgs.callPackage ./maple-nf-jp.nix {
            source = inputs.maple-font;
            version = lib.removePrefix "v" inputs._meta.maple-font.tag;
            jpBase = inputs.maple-font-jp-base;
            scaleFactor = "1.2,1.1";
          };
          family = "Maple Mono NF JP";
        };
      };
    };

    hjem.ifEnabled = {
      config,
      pkgs,
      ...
    }: {
      imprynt.deployments.fonts = {
        root =
          if pkgs.stdenv.hostPlatform.isDarwin
          then "${config.directory}/Library/Fonts"
          else "${config.xdg.data.directory}/fonts";
        trees =
          map (package: {
            source = "${package}/share/fonts";
            prefix = "imprynt/${lib.getName package}";
            extensions = [".ttf" ".otf" ".ttc" ".otc"];
          })
          cfg.packages;
      };
    };
  })
