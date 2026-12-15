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
  scalar = lib.types.oneOf [lib.types.bool lib.types.int lib.types.str];

  monospaceKnown = cfg.font.monospace == null || myconfig.fonts.entries ? ${cfg.font.monospace};
  fontPrefs = lib.optionalAttrs (cfg.font.monospace != null && monospaceKnown) (
    lib.genAttrs ["font.name.monospace.x-western" "font.name.monospace.ja"] (_: myconfig.fonts.entries.${cfg.font.monospace}.family)
  );

  config = pkgs: let
    generated = pkgs.writeText "settings.ts" (lib.concatLines (
      lib.mapAttrsToList (name: value: "glide.o.${name} = ${builtins.toJSON value};") cfg.settings
      ++ lib.mapAttrsToList (name: value: "glide.prefs.set(${builtins.toJSON name}, ${builtins.toJSON value});") (cfg.prefs // fontPrefs)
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
      settings = attrsOfOption (pkgs.formats.json {}).type {} "Values of `glide.o` by option name.";
      prefs = attrsOfOption scalar {} "Firefox preferences that `glide.ts` sets at startup.";
      styles = linesOption "" "CSS that `glide.ts` adds to the browser UI.";
      font.monospace = allowNull (strOption null) "Name in fonts.entries for monospace text on web pages, in Western and Japanese scripts; null leaves Firefox's default.";
      policies = attrsOfOption lib.types.anything {} "Firefox enterprise policies by name, read from the app's preferences domain.";
    };

  constraints.ifEnabled = [
    {
      assertion = cfg.font.monospace == null || myconfig.fonts.enable;
      message = "glide.font.monospace requires fonts.enable = true";
    }
    {
      assertion = monospaceKnown;
      message = "glide.font.monospace = \"${toString cfg.font.monospace}\" is not registered in fonts.entries";
    }
  ];

  myconfig.ifEnabled.glide = {
    font.monospace = "maple-nf-jp";
    settings = {
      hint_chars = "asdfjklghqwertyuiopzxcvbnm";
      hint_size = "12px";
      which_key_delay = 500;
      native_tabs = "show";
      newtab_url = "about:blank";
      switch_mode_on_focus = false;
      keymaps_use_physical_layout = "for_macos_option_modifier";
    };
    prefs = {
      "browser.startup.page" = 0;
      "intl.accept_languages" = "ja, en-US, en";
      "browser.tabs.insertAfterCurrent" = true;
      "browser.tabs.closeWindowWithLastTab" = false;
      "general.smoothScroll" = true;
      "sidebar.revamp" = true;
      "sidebar.verticalTabs" = true;
      # The tab list stays hidden until <leader>f in glide.ts shows it.
      "sidebar.visibility" = "hide-sidebar";
    };
    policies = {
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
  };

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

    platform.darwin.defaults."app.glide-browser.glide".settings =
      cfg.policies
      // {
        EnterprisePoliciesEnabled = true;
        DisableAppUpdate = true;
      };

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
