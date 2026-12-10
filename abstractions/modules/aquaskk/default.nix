{
  delib,
  lib,
  mylib,
  ...
}:
delib.module ({
  cfg,
  myconfig,
  ...
}: {
  name = "aquaskk";
  meta.description = "Install AquaSKK and configure its keymap, dictionaries and user preferences.";
  tests.fixture = ["casks" "defaults" "exclusive" "imprynt" "input-methods" "xdg"];

  options = with delib; {
    enable = boolOption false;
    package = packageOption myconfig.casks.packages.aquaskk;
    directClients = listOfOption lib.types.str [] "Bundle IDs of applications in which AquaSKK uses direct input instead of Japanese conversion.";
    userDictionaryPath = strOption "${myconfig.xdg.data}/skk/jisyo" "Writable learning dictionary, which AquaSKK writes and no deployment replaces.";
  };

  myconfig.ifEnabled.input-methods.enable = true;

  hjem.ifEnabled = {
    config,
    pkgs,
    ...
  }: let
    app = "${cfg.package}/Library/Input Methods/AquaSKK.app";
    trees = import ./app-trees.nix {
      inherit pkgs lib;
      source = app;
    };
    kanaRule = pkgs.runCommand "aquaskk-kana-rule.conf" {nativeBuildInputs = [pkgs.libiconv];} ''
      iconv -f UTF-8 -t EUC-JP ${./kana-rule.conf} > "$out"
    '';
    inputMethod = {
      "Bundle ID" = "jp.sourceforge.inputmethod.aquaskk";
      InputSourceKind = "Keyboard Input Method";
    };
    inputMode = {
      "Bundle ID" = "jp.sourceforge.inputmethod.aquaskk";
      "Input Mode" = "com.apple.inputmethod.Japanese";
      InputSourceKind = "Input Mode";
    };
  in {
    imprynt.deployments.aquaskk = {
      root = "${config.directory}/Library/Input Methods";
      trees = [
        {
          source = "${trees}/regular";
          prefix = "AquaSKK.app";
          mode = 420;
        }
        {
          source = "${trees}/executable";
          prefix = "AquaSKK.app";
          mode = 493;
        }
      ];
    };

    files = {
      "Library/Application Support/AquaSKK/keymap.conf" = {
        exclusive = true;
        source = ./keymap.conf;
      };
      "Library/Application Support/AquaSKK/kana-rule.conf" = {
        exclusive = true;
        source = kanaRule;
      };
      "Library/Application Support/AquaSKK/DictionarySet.plist" = {
        exclusive = true;
        text = mylib.plist.toPlist [
          {
            active = true;
            location = "${pkgs.skkDictionaries.l}/share/skk/SKK-JISYO.L";
            type = 0;
          }
          {
            active = true;
            location = cfg.userDictionaryPath;
            type = 5;
          }
        ];
      };
    };

    inputMethods = {
      enabled = [inputMethod];
      selected = [inputMode];
      history = [inputMode];
    };

    # CFPreferences must own this plist as a real file, not a store link.
    platform.darwin.defaults."jp.sourceforge.inputmethod.aquaskk".settings = {
      user_dictionary_path = cfg.userDictionaryPath;
      keyboard_layout = "com.apple.keylayout.US";
      enable_skkserv = 1;
      skkserv_port = 1178;
      skkserv_localonly = 1;
      suppress_newline_on_commit = 1;
      fix_intermediate_conversion = 1;
      use_numeric_conversion = 1;
      show_input_mode_icon = 1;
      delete_okuri_when_quit = 1;
      enable_annotation = 1;
      enable_dynamic_completion = 1;
      enable_extended_completion = 1;
      dynamic_completion_range = 2;
      max_count_of_inline_candidates = 3;
      candidate_window_font_name = "Trebuchet MS";
      candidate_window_font_size = 18;
      candidate_window_labels = "ASDFJKL";
      put_candidate_window_upward = 1;
      use_individual_input_mode = 0;
      direct_clients = cfg.directClients;
    };

    applySteps.aquaskk = {
      before = ["defaults" "imprynt"];
      package = pkgs.writeShellScriptBin "apply" ''
        set -eu
        ${pkgs.coreutils}/bin/mkdir -p -- ${lib.escapeShellArg (dirOf cfg.userDictionaryPath)}
      '';
    };
    # The input method is discovered only after its startup preferences exist.
    applySteps.imprynt.after = ["defaults"];
  };
})
