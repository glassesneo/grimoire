{
  delib,
  inputs,
  lib,
  mylib,
  ...
}:
delib.module ({
  cfg,
  myconfig,
  ...
}: let
  monospaceFamily = myconfig.fonts.entries.maple-nf-jp.family;

  policies = {
    EnterprisePoliciesEnabled = true;
    DisableAppUpdate = true;
    SearchEngines.Default = "Google";
    DisableTelemetry = true;
    DisableFirefoxStudies = true;
    FirefoxHome = {
      SponsoredTopSites = false;
      SponsoredStories = false;
      SponsoredPocket = false;
      Stories = false;
      Locked = true;
    };
    FirefoxSuggest = {
      SponsoredSuggestions = false;
      ImproveSuggest = false;
      Locked = true;
    };
    UserMessaging = {
      ExtensionRecommendations = false;
      FeatureRecommendations = false;
      MoreFromMozilla = false;
      SkipOnboarding = true;
      UrlbarInterventions = false;
      WhatsNew = false;
      Locked = true;
    };
    GenerativeAI = {
      Enabled = false;
      Locked = true;
    };
    EnableTrackingProtection.Category = "strict";
    HttpsOnlyMode = "enabled";
    PromptForDownloadLocation = true;
    DNSOverHTTPS = {
      Enabled = true;
      Fallback = true;
    };
    # Passwords live outside the browser.
    PasswordManagerEnabled = false;
    OfferToSaveLogins = false;
    ExtensionSettings."uBlock0@raymondhill.net" = {
      installation_mode = "normal_installed";
      install_url = "https://addons.mozilla.org/firefox/downloads/latest/ublock-origin/latest.xpi";
    };
  };

  config = pkgs: let
    generated = pkgs.writeText "generated.ts" (lib.concatLines (
      [
        "glide.prefs.set(\"font.name.monospace.x-western\", ${builtins.toJSON monospaceFamily});"
        "glide.prefs.set(\"font.name.monospace.ja\", ${builtins.toJSON monospaceFamily});"
      ]
      ++ lib.optional (cfg.yankHighlight != null) "glide.o.yank_highlight = ${builtins.toJSON cfg.yankHighlight};"
      ++ lib.optional (cfg.styles != "") "glide.styles.add(${builtins.toJSON cfg.styles}, { id: \"grimoire\" });"
    ));
    src = pkgs.runCommand "glide-config-tree" {} ''
      mkdir "$out"
      cat ${generated} ${./config.ts} > "$out/glide.ts"
    '';
    # The types of the config API ship inside the app, matching its version. unzip
    # exits with 1 on the offsets Firefox's omni.ja carries.
    api = pkgs.runCommand "glide-api.d.ts" {nativeBuildInputs = [pkgs.unzip];} ''
      unzip -p ${cfg.package}/Applications/Glide.app/Contents/Resources/omni.ja chrome/glide/content/glide.d.ts > "$out" || [ $? -eq 1 ]
      test -s "$out"
    '';
    checked = mylib.typescript.checkedSource {
      inherit pkgs src;
      name = "glide-config";
      declarations = [api];
      nodeModules = mylib.typescript.nodeModules {
        bun2nix = inputs.bun2nix.packages.${pkgs.stdenv.hostPlatform.system}.default;
        name = "glide";
        types = ./types;
      };
    };
  in "${checked}/glide.ts";
in {
  name = "glide";
  tests.fixture = ["defaults" "exclusive" "fonts" "host" "services"];
  meta.description = "Provide the Glide browser with its self-updater disabled, and configure its keys, preferences and enterprise policies.";

  options = {pkgs, ...}:
    with delib; {
      enable = boolOption myconfig.host.gui {defaultText = lib.literalExpression "myconfig.host.gui";};
      # The flake's default package wraps the app, which breaks its notarized signature.
      package = packageOption (pkgs.callPackage "${inputs.glide}/package.nix" {});
      yankHighlight = allowNull (strOption null) "Highlight color for `glide.o.yank_highlight`.";
      styles = linesOption "" "CSS that `glide.ts` adds to the browser UI.";
    };

  constraints.ifEnabled = [
    {
      assertion = myconfig.fonts.enable;
      message = "glide.enable = true requires fonts.enable = true for its monospace font";
    }
  ];

  hjem.ifEnabled = {pkgs, ...}: {
    files."Applications/Glide.app" = {
      exclusive = true;
      source = "${cfg.package}/Applications/Glide.app";
    };

    # Launched from Finder, Glide does not see XDG_CONFIG_HOME and reads ~/.config.
    files.".config/glide/glide.ts" = {
      exclusive = true;
      source = config pkgs;
    };

    platform.darwin.defaults."app.glide-browser.glide".settings = policies;

    # Firefox gives each installation path its own default profile, so every new
    # store path would start with an empty one. Its only switch is this variable,
    # which an app launched from Finder or the Dock reads from the GUI session.
    userServices.glide-legacy-profiles = {
      type = "scripted";
      command = ["/bin/launchctl" "setenv" "MOZ_LEGACY_PROFILES" "1"];
      restart = "never";
      restartOnSwitch = true;
    };
  };
})
