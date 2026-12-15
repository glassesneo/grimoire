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
  maple = myconfig.fonts.entries.maple-nf-jp.family;
  miracode = myconfig.fonts.entries.miracode.family;
in {
  name = "ghostty";
  tests.fixture = ["defaults" "exclusive" "fonts" "host"];
  meta.description = "Provide Ghostty terminal emulator.";

  options = {pkgs, ...}:
    with delib; {
      enable = boolOption myconfig.host.gui {defaultText = lib.literalExpression "myconfig.host.gui";};
      package = packageOption myconfig.casks.packages.ghostty;
      settings = lib.mkOption {
        inherit (pkgs.formats.keyValue {listsAsDuplicateKeys = true;}) type;
        default = {};
        description = "Settings written to the Ghostty configuration file; a list repeats its key once per element.";
      };
    };

  constraints.ifEnabled = [
    {
      assertion = myconfig.fonts.enable;
      message = "ghostty.enable = true requires fonts.enable = true";
    }
  ];

  myconfig.ifEnabled.ghostty.settings = {
    font-family = [maple];
    font-codepoint-map = [
      "U+0030-U+0039=${miracode}"
      "U+002A-U+002B,U+002F,U+003C-U+003E,U+007C=${miracode}"
    ];
    keybind = [
      "clear"
      "cmd+shift+,=reload_config"
      "cmd+c=copy_to_clipboard"
      "cmd+v=paste_from_clipboard"
      "cmd+shift+p=toggle_command_palette"
    ];
    auto-update = "off";
    font-feature = "-dlig";
    desktop-notifications = true;
    window-inherit-working-directory = false;
    macos-titlebar-style = "hidden";
    macos-option-as-alt = "left";
    cursor-style-blink = false;
    shell-integration-features = "no-cursor";
  };

  hjem.ifEnabled = {pkgs, ...}: {
    packages = [
      cfg.package
    ];

    files."Applications/Ghostty.app" = {
      exclusive = true;
      source = "${cfg.package}/Applications/Ghostty.app";
    };

    # The Hide menu item takes Cmd+H before Ghostty sees it; a zero-width space
    # as its shortcut disables it.
    platform.darwin.defaults."com.mitchellh.ghostty".settings.NSUserKeyEquivalents."Hide Ghostty" = builtins.fromJSON ''"\u200b"'';

    xdg.config.files."ghostty/config.ghostty" = {
      exclusive = true;
      generator = (pkgs.formats.keyValue {
        listsAsDuplicateKeys = true;
        mkKeyValue = lib.generators.mkKeyValueDefault {} " = ";
      }).generate "config.ghostty";
      value = cfg.settings;
    };
  };
})
