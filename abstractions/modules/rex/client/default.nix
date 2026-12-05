{
  delib,
  lib,
  ...
}:
delib.module ({
  cfg,
  myconfig,
  ...
}: let
  references =
    lib.optional (cfg.font != null) {
      option = "rex.client.font";
      name = cfg.font;
    }
    ++ lib.imap0 (index: name: {
      option = "rex.client.fallbackFonts[${toString index}]";
      inherit name;
    }) (lib.optionals (cfg.fallbackFonts != null) cfg.fallbackFonts);
  referenceProblems = lib.filter (ref: !(myconfig.fonts.entries ? ${ref.name})) references;
  family = name: myconfig.fonts.entries.${name}.family;
in {
  name = "rex.client";
  tests.fixture = ["defaults" "exclusive" "fonts" "rex"];
  meta = {
    description = "Provide Rex.app and configure its desktop preferences and key bindings.";
    tags = ["gui"];
  };

  options = with delib; {
    enable = boolOption false;
    font = allowNull (strOption null) "Name in fonts.entries; null leaves Rex's terminal font as set in the app.";
    fallbackFonts = allowNull (listOfOption lib.types.nonEmptyStr null) "Names in fonts.entries that Rex searches in order for characters missing from the terminal font; null leaves Rex's stored list unchanged.";
    fontSize = allowNull (numberOption null) "Terminal font size in points; null leaves Rex's stored size unchanged.";
    paddingX = allowNull (intOption null) "Horizontal terminal padding; null leaves Rex's stored value unchanged.";
    paddingY = allowNull (intOption null) "Vertical terminal padding; null leaves Rex's stored value unchanged.";
  };

  constraints.ifEnabled = [
    {
      assertion = references == [] || myconfig.fonts.enable;
      message = "rex.client.font and rex.client.fallbackFonts require fonts.enable = true when selecting registered fonts";
    }
    {
      assertion = referenceProblems == [];
      message = lib.concatMapStringsSep "\n" (ref: "${ref.option} = \"${ref.name}\" is not registered in fonts.entries") referenceProblems;
    }
  ];

  myconfig.ifEnabled.rex.client = {
    font = "maple-nf-jp";
    fallbackFonts = [];
  };

  hjem.ifEnabled = {
    files."Applications/Rex.app" = {
      exclusive = true;
      source = "${myconfig.rex.package}/Applications/Rex.app";
    };

    rex.initLua.client.text = builtins.readFile ./init.lua;

    platform.darwin.defaults."com.superlogical.rex".settings =
      {
        SUEnableAutomaticChecks = false;
        SUAutomaticallyUpdate = false;
        "Workspace.activityGrouping" = "priority";
        "Workspace.allowsTerminalNotifications" = true;
        "Workspace.animationStyle" = "natural";
        "Workspace.appIcon" = "dark";
        "Workspace.appearance" = "dark";
        "Workspace.cursorShadersEnabled" = false;
        "Workspace.floatingTaskbarCorner" = "top-right";
        "Workspace.focusFollowsMouse" = true;
        "Workspace.inactivePaneFadeMode" = "text";
        "Workspace.interfaceStyle" = "blendTheme";
        "Workspace.notificationPosition" = "bottom-right";
        "Workspace.paneDensity" = "comfortable";
        "Workspace.paneHeaderVisibility" = "onHover";
        "Workspace.showsActivePaneBorder" = false;
        "Workspace.showsPaneHeaders" = false;
        "Workspace.sidebarPosition" = "left";
        "Workspace.tabIconTintMode" = "off";
        "Workspace.tabStyle" = "horizontal";
        "Workspace.tabsFillAvailableSpace" = false;
        "Workspace.terminalCursorBlinkIntervalMilliseconds" = 0;
        "Workspace.terminalCursorBlinkUsesCustomInterval" = false;
        "Workspace.terminalCursorStyle" = "block";
        "Workspace.terminalCursorStyleForced" = false;
        "Workspace.terminalImproveTextContrast" = true;
        "Workspace.terminalOptionKeyBehavior" = "leftActsAsAlt";
        "Workspace.terminalSmoothScrolling" = true;
        "Workspace.toolbarBehavior" = "alwaysShow";
        "Workspace.usesPaneGlass" = false;
        "Workspace.usesStandardInactiveWindowPaneStyles" = true;
        "rex.agents.names-sessions" = true;
        "rex.client.remoteControl" = true;
      }
      // lib.optionalAttrs (cfg.font != null && referenceProblems == []) {
        "Workspace.terminalFontName" = family cfg.font;
      }
      // lib.optionalAttrs (cfg.fallbackFonts != null && referenceProblems == []) {
        "Workspace.terminalFallbackFontNames" = map family cfg.fallbackFonts;
      }
      // lib.optionalAttrs (cfg.fontSize != null) {
        "Workspace.terminalFontPointSize" = cfg.fontSize;
      }
      // lib.optionalAttrs (cfg.paddingX != null) {
        "Workspace.terminalPaddingX" = cfg.paddingX;
      }
      // lib.optionalAttrs (cfg.paddingY != null) {
        "Workspace.terminalPaddingY" = cfg.paddingY;
      };
  };

  tests.cases = {pkgs, ...}: let
    withRex = attrs:
      lib.recursiveUpdate {
        host.myconfig.ifEnabled.rex = {
          enable = true;
          package = pkgs.emptyDirectory;
          client.enable = true;
        };
      }
      attrs;
  in {
    unknown-font-is-rejected = withRex {
      protects = "an enabled Rex client cannot select a font missing from fonts.entries";
      host.myconfig.ifEnabled.rex.client.font = "missing-font";
      fails = "rex.client.font = \"missing-font\" is not registered in fonts.entries";
    };
    unknown-fallback-font-is-rejected = withRex {
      protects = "an enabled Rex client cannot select a fallback font missing from fonts.entries";
      host.myconfig.ifEnabled.rex.client.fallbackFonts = ["miracode" "missing-fallback"];
      fails = "rex.client.fallbackFonts[1] = \"missing-fallback\" is not registered in fonts.entries";
    };
    fallback-fonts-keep-order = withRex {
      protects = "fallback fonts are written to Rex's defaults as their families, in declared order";
      host.myconfig.ifEnabled.rex.client.fallbackFonts = ["maple-nf-jp" "miracode"];
      expr = result: result.options.platform.darwin.defaults.value."com.superlogical.rex".settings."Workspace.terminalFallbackFontNames";
      expected = ["Maple Mono NF JP" "Miracode"];
    };
  };
})
