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
  name = "grok-bot";
  tests.fixture = ["exclusive" "host" "services"];
  meta.description = "Provide the Grok-bot desktop app with its self-updater disabled.";

  options = with delib; {
    enable = boolOption myconfig.host.gui {defaultText = lib.literalExpression "myconfig.host.gui";};
    package = packageOption myconfig.agents.packages.grok-bot;
  };

  hjem.ifEnabled = {
    files."Applications/Grok Bot.app" = {
      exclusive = true;
      source = "${cfg.package}/Applications/Grok Bot.app";
    };

    # The app updates itself through Squirrel's ShipIt, which replaces the bundle
    # where it runs: inside the Nix store, after an administrator prompt. Its only
    # switch is SAND_DISABLE_UPDATES in its environment, and an app launched from
    # Finder, the Dock or as a login item reads that from the GUI session.
    userServices.grok-bot-disable-updates = {
      type = "scripted";
      command = ["/bin/launchctl" "setenv" "SAND_DISABLE_UPDATES" "1"];
      restart = "never";
      restartOnSwitch = true;
    };
  };
})
