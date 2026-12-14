{
  delib,
  lib,
  ...
}:
delib.module ({
  cfg,
  myconfig,
  ...
}: {
  name = "bettertouchtool";
  tests.fixture = ["defaults" "exclusive" "host"];
  meta.description = "Provide BetterTouchTool and place its portable preset, which is imported by hand through BetterTouchTool's preset import.";

  options = with delib; {
    enable = boolOption myconfig.host.gui {defaultText = lib.literalExpression "myconfig.host.gui";};
    package = packageOption myconfig.casks.packages.bettertouchtool;
  };

  hjem.ifEnabled = {pkgs, ...}: let
    app = "${cfg.package}/Applications/BetterTouchTool.app";
  in {
    packages = [
      (pkgs.linkFarm "bttcli" {"bin/bttcli" = "${app}/Contents/SharedSupport/bin/bttcli";})
    ];

    files."Applications/BetterTouchTool.app" = {
      exclusive = true;
      source = app;
    };

    xdg.config.files."bettertouchtool/Default.bttpreset" = {
      exclusive = true;
      source = ./presets/default.bttpreset;
    };

    platform.darwin.defaults."com.hegenberg.BetterTouchTool".settings = {
      launchOnStartup = true;
      SUEnableAutomaticChecks = false;
      SUAutomaticallyUpdate = false;
    };
  };
})
