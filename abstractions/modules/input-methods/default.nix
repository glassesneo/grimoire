{
  delib,
  lib,
  ...
}:
delib.module {
  name = "input-methods";
  meta.description = "Register user input sources and own the shared HIToolbox input-source preferences.";
  tests.fixture = ["defaults"];

  options.enable = delib.boolOption false;

  hjem.always.options.inputMethods = lib.genAttrs ["enabled" "selected" "history"] (name:
    lib.mkOption {
      type = lib.types.listOf (lib.types.attrsOf lib.types.anything);
      default = [];
      description = "HIToolbox input-source entries contributed to the `${name}` list.";
    });

  hjem.ifEnabled = {config, ...}: let
    nonKeyboard = bundle: {
      "Bundle ID" = bundle;
      InputSourceKind = "Non Keyboard Input Method";
    };
    abc = {
      InputSourceKind = "Keyboard Layout";
      "KeyboardLayout ID" = 252;
      "KeyboardLayout Name" = "ABC";
    };
  in {
    platform.darwin.defaults."com.apple.HIToolbox".settings = {
      AppleGlobalTextInputProperties.TextInputGlobalPropertyPerContextInput = true;
      AppleEnabledInputSources =
        [
          (nonKeyboard "com.apple.CharacterPaletteIM")
          (nonKeyboard "com.apple.PressAndHold")
          abc
          (nonKeyboard "com.apple.50onPaletteIM")
        ]
        ++ config.inputMethods.enabled;
      AppleSelectedInputSources = [(nonKeyboard "com.apple.PressAndHold")] ++ config.inputMethods.selected;
      AppleInputSourceHistory = config.inputMethods.history ++ [abc];
    };
  };
}
