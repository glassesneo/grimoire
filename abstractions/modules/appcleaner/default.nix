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
  name = "appcleaner";
  tests.fixture = ["exclusive" "host"];
  meta.description = "Provide AppCleaner.";

  options = {pkgs, ...}:
    with delib; {
      enable = boolOption myconfig.host.gui {defaultText = lib.literalExpression "myconfig.host.gui";};
      package = packageOption pkgs.appcleaner;
    };

  hjem.ifEnabled = {
    nixpkgs.config.allowUnfreePackages = ["appcleaner"];

    files."Applications/AppCleaner.app" = {
      exclusive = true;
      source = "${cfg.package}/Applications/AppCleaner.app";
    };
  };
})
