{delib, ...}:
delib.module ({cfg, ...}: {
  name = "spaces";
  tests.fixture = ["defaults"];
  meta.description = "Configure Spaces across displays and how the desktop and its widgets are revealed.";

  options = with delib; {
    enable = boolOption true;
    hideDesktop = boolOption false "Keep desktop icons and desktop reveal hidden in WindowManager.";
    hideWidgets = boolOption false "Keep desktop and Stage Manager widgets hidden in WindowManager.";
  };

  hjem.ifEnabled.platform.darwin.defaults = let
    hideDesktop =
      if cfg.hideDesktop
      then 1
      else 0;
    hideWidgets =
      if cfg.hideWidgets
      then 1
      else 0;
  in {
    "com.apple.spaces".settings.spans-displays = 0;
    NSGlobalDomain = {
      settings.AppleSpacesSwitchOnActivate = true;
      onChange.activateSettings = true;
    };
    "com.apple.WindowManager" = {
      settings = {
        EnableStandardClickToShowDesktop = 0;
        HideDesktop = hideDesktop;
        StageManagerHideWidgets = hideWidgets;
        StandardHideDesktopIcons = hideDesktop;
        StandardHideWidgets = hideWidgets;
      };
      onChange.restartProcesses = ["WindowManager"];
    };
  };
})
