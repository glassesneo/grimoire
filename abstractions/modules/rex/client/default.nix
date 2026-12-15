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
  name = "rex.client";
  tests.fixture = ["defaults" "exclusive" "fonts" "host" "rex"];
  meta.description = "Provide Rex.app and configure its desktop preferences and key bindings.";

  options = with delib; {
    enable = boolOption myconfig.host.gui {defaultText = lib.literalExpression "myconfig.host.gui";};
    fontSize = allowNull (numberOption null) "Terminal font size in points; null leaves Rex's stored size unchanged.";
    paddingX = allowNull (intOption null) "Horizontal terminal padding; null leaves Rex's stored value unchanged.";
    paddingY = allowNull (intOption null) "Vertical terminal padding; null leaves Rex's stored value unchanged.";
  };

  constraints.ifEnabled = [
    {
      assertion = myconfig.fonts.enable;
      message = "rex.client.enable = true requires fonts.enable = true";
    }
  ];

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
        "Workspace.terminalFallbackFontNames" = [];
        "Workspace.terminalFontName" = myconfig.fonts.entries.maple-nf-jp.family;
        "Workspace.terminalImproveTextContrast" = true;
        "Workspace.terminalOptionKeyBehavior" = "leftActsAsAlt";
        "Workspace.terminalSmoothScrolling" = true;
        "Workspace.toolbarBehavior" = "alwaysShow";
        "Workspace.usesPaneGlass" = false;
        "Workspace.usesStandardInactiveWindowPaneStyles" = true;
        "rex.agents.names-sessions" = true;
        "rex.client.remoteControl" = true;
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
})
