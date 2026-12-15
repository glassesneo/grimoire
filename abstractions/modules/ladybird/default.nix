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
  name = "ladybird";
  tests.fixture = ["exclusive" "host"];
  meta.description = "Provide the Ladybird browser and keep the declared entries of its settings file.";

  options = {pkgs, ...}:
    with delib; {
      enable = boolOption myconfig.host.gui {defaultText = lib.literalExpression "myconfig.host.gui";};
      package = packageOption myconfig.casks.packages.ladybird;
      settings = attrsOfOption (pkgs.formats.json {}).type {} "Entries merged into Ladybird's Settings.json at each switch: objects merge by key, and other values replace what Ladybird saved. Ladybird rewrites the whole file from memory, so a switch while it runs can be undone by it.";
    };

  myconfig.ifEnabled.ladybird.settings = {
    appearance = {
      interfaceTheme = "dark";
      websiteColorScheme = "dark";
      colorTheme = "lavender";
    };
    tabs = {
      verticalTabsEnabled = true;
      verticalTabsExpanded = false;
      verticalTabsExpandOnHover = true;
    };
    searchEngine.engine = "Google";
    languages = ["ja" "en-US" "en"];
    contentBlockers = {
      enabled = true;
      builtInLists = {
        easyList = true;
        easyPrivacy = true;
      };
    };
    backgroundNetworking.features = {
      updateChecks = false;
      contentBlockerSubscriptionUpdates = true;
    };
  };

  hjem.ifEnabled = {pkgs, ...}: let
    # The profile of an app launched from Finder, which does not see XDG_CONFIG_HOME.
    file = "${myconfig.host.user.homeDirectory}/Library/Preferences/Ladybird/Profiles/default/Settings.json";
    declared = pkgs.writeText "ladybird-settings.json" (builtins.toJSON cfg.settings);
  in {
    files."Applications/Ladybird.app" = {
      exclusive = true;
      source = "${cfg.package}/Applications/Ladybird.app";
    };

    applySteps.ladybird.package = pkgs.writeShellApplication {
      name = "apply";
      runtimeInputs = [pkgs.coreutils pkgs.jq];
      text = ''
        file=${lib.escapeShellArg file}
        (umask 077 && mkdir -p "$(dirname "$file")")
        current='{}'
        if [ -e "$file" ]; then
          current=$(cat "$file")
        fi
        tmp=$(mktemp "$file.XXXXXX")
        jq --slurpfile declared ${declared} '. * $declared[0]' <<<"$current" > "$tmp"
        mv "$tmp" "$file"
      '';
    };
  };
})
