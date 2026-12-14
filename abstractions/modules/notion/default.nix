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
  name = "notion";
  tests.fixture = ["exclusive" "host"];
  meta.description = "Provide the Notion desktop app.";

  options = with delib; {
    enable = boolOption myconfig.host.gui {defaultText = lib.literalExpression "myconfig.host.gui";};
    package = packageOption myconfig.casks.packages.notion;
  };

  hjem.ifEnabled.files."Applications/Notion.app" = {
    exclusive = true;
    source = "${cfg.package}/Applications/Notion.app";
  };
})
