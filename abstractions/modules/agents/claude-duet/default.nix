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
  name = "claude-duet";
  tests.fixture = ["defaults" "exclusive" "host"];
  meta.description = "Provide and configure Claude Duet.";

  options = with delib; {
    enable = boolOption myconfig.host.gui {defaultText = lib.literalExpression "myconfig.host.gui";};
    package = packageOption myconfig.casks.packages.claude-duet;
  };

  hjem.ifEnabled = {
    files."Applications/Claude Duet.app" = {
      exclusive = true;
      source = "${cfg.package}/Applications/Aibo.app";
    };

    platform.darwin.defaults."com.anthropic.aibo.macOS".settings = {
      SUEnableAutomaticChecks = false;
      SUAutomaticallyUpdate = false;
    };
  };
})
