{
  delib,
  inputs,
  lib,
  ...
}: let
  argbType = lib.types.strMatching "0x[0-9a-fA-F]{8}";
  widgetType = lib.types.enum [
    "quote"
    "media"
    "battery"
    "datetime"
  ];
  slotNames = ["left" "center" "right" "q" "e"];
  mkColorOption = name: default:
    lib.mkOption {
      type = argbType;
      inherit default;
      description = "Semantic color `${name}` in `0xAARRGGBB` format.";
    };
in
  delib.module ({
    cfg,
    myconfig,
    ...
  }: let
    allWidgets = lib.concatMap (slot: cfg.layout.${slot}) slotNames;
    hasWidget = name: lib.elem name allWidgets;
  in {
    name = "sketchybar";
    meta.description = "Provide SketchyBar as a user service configured in Lua through SbarLua.";
    tests.fixture = ["app-identity" "exclusive" "fonts" "imprynt" "services" "xdg"];

    options = {pkgs, ...}:
      with delib; {
        enable = boolOption false;
        package = packageOption pkgs.sketchybar;
        luaPackage = packageOption (pkgs.lua5_5.withPackages (ps: [
          pkgs.sbarlua
          ps.dkjson
        ])) "Lua interpreter bundled with SbarLua and dkjson.";
        mediaControlPackage = packageOption (pkgs.callPackage ./media-control.nix {
          source = inputs.media-control;
          inherit (inputs._meta.media-control) version;
          mediaremoteAdapter = inputs.mediaremote-adapter;
        }) "media-control CLI used by the media widget.";

        position = enumOption ["top" "bottom"] "top" "Screen edge where SketchyBar anchors.";
        topmost = enumOption ["off" "window" "on"] "on" "Window layering level for SketchyBar; `on` receives clicks and hovers in the menu bar and notch area.";
        height = intOption 32 "Bar height in points.";
        yOffset = intOption 2 "Vertical offset from the anchored edge in points.";

        fonts = submoduleOption {
          options = {
            icon = strOption myconfig.fonts.entries.maple-nf-jp.family "Nerd Font family for bar icons.";
            label = strOption myconfig.fonts.entries.maple-nf-jp.family "Font family for bar labels, numeric indicators, and clock text.";
          };
        } {};

        colors = submoduleOption {
          options = {
            textPrimary = mkColorOption "textPrimary" "0xffe0def4";
            textMuted = mkColorOption "textMuted" "0xff6e6a86";
            accent = mkColorOption "accent" "0xff9ccfd8";
            statusError = mkColorOption "statusError" "0xffeb6f92";
            statusWarning = mkColorOption "statusWarning" "0xfff6c177";
            statusCaution = mkColorOption "statusCaution" "0xffc4a7e7";
            statusSuccess = mkColorOption "statusSuccess" "0xff9ccfd8";
            statusCharging = mkColorOption "statusCharging" "0xfff6c177";
            islandSurface = mkColorOption "islandSurface" "0x2626233a";
            islandBorder = mkColorOption "islandBorder" "0x406e6a86";
            activeIndicator = mkColorOption "activeIndicator" "0x50eb6f92";
          };
        } {};

        layout = submoduleOption {
          options = {
            left = listOfOption widgetType ["quote"] "Widgets placed on the left side of the bar, left to right.";
            center = listOfOption widgetType [] "Widgets placed in the center of the bar.";
            right = listOfOption widgetType ["media" "battery" "datetime"] "Widgets placed on the right side of the bar, left to right.";
            q = listOfOption widgetType [] "Widgets placed immediately to the left of the notch.";
            e = listOfOption widgetType [] "Widgets placed immediately to the right of the notch.";
          };
        } {};

        widgets = submoduleOption {
          options = {
            quote = submoduleOption {
              options = {
                file = strOption "${myconfig.xdg.config}/sketchybar/quotes.txt" "Absolute path to a newline-delimited quote file; when missing or empty, the widget stays hidden.";
                display = strOption "1" "SketchyBar display selector for the quote widget.";
                maxChars = intOption 32 "Maximum visible characters before horizontal scrolling.";
                scrollDuration = intOption 420 "Scroll cycle duration in ticks; larger values scroll slower.";
                hoverDelay = floatOption 0.5 "Delay in seconds before hovering opens the full-text popup.";
                intervalMinutes = intOption 15 "Interval in minutes between periodic quote reveals, aligned to :00.";
                displaySeconds = intOption 120 "Duration in seconds a revealed quote stays expanded before collapsing to its icon.";
              };
            } {};
            media = submoduleOption {
              options = {
                display = strOption "1" "SketchyBar display selector for the media widget.";
                maxChars = intOption 28 "Maximum visible characters before horizontal scrolling.";
                hoverDelay = floatOption 0.5 "Delay in seconds before hovering opens the artwork popup.";
              };
            } {};
            battery = submoduleOption {
              options = {
                updateFreq = intOption 300 "Polling interval in seconds for battery status.";
              };
            } {};
            datetime = submoduleOption {
              options = {
                format = strOption "%m/%d (%a) %H:%M" "strftime format rendered by the datetime widget.";
              };
            } {};
          };
        } {};
      };

    constraints.ifEnabled = [
      {
        assertion = lib.length allWidgets == lib.length (lib.unique allWidgets);
        message = "sketchybar.layout must not place the same widget more than once across slots";
      }
      {
        assertion = cfg.height > 0;
        message = "sketchybar.height must be positive";
      }
      {
        assertion = lib.hasPrefix "/" cfg.widgets.quote.file;
        message = "sketchybar.widgets.quote.file must be an absolute path";
      }
      {
        assertion = cfg.widgets.quote.maxChars > 0;
        message = "sketchybar.widgets.quote.maxChars must be positive";
      }
      {
        assertion = cfg.widgets.quote.scrollDuration > 0;
        message = "sketchybar.widgets.quote.scrollDuration must be positive";
      }
      {
        assertion = cfg.widgets.quote.hoverDelay >= 0;
        message = "sketchybar.widgets.quote.hoverDelay must be non-negative";
      }
      {
        assertion = cfg.widgets.quote.intervalMinutes > 0;
        message = "sketchybar.widgets.quote.intervalMinutes must be positive";
      }
      {
        assertion = cfg.widgets.quote.displaySeconds > 0;
        message = "sketchybar.widgets.quote.displaySeconds must be positive";
      }
      {
        assertion = cfg.widgets.media.maxChars > 0;
        message = "sketchybar.widgets.media.maxChars must be positive";
      }
      {
        assertion = cfg.widgets.media.hoverDelay >= 0;
        message = "sketchybar.widgets.media.hoverDelay must be non-negative";
      }
      {
        assertion = cfg.widgets.battery.updateFreq > 0;
        message = "sketchybar.widgets.battery.updateFreq must be positive";
      }
    ];

    hjem.ifEnabled = {
      config,
      pkgs,
      ...
    }: let
      luaBin = lib.getExe cfg.luaPackage;
      sketchybarBundle = myconfig.app-identity.mkAppBundle {
        executable = lib.getExe cfg.package;
        name = "sketchybar";
        inherit (cfg.package) version;
        identifier = "io.github.felixkratz.sketchybar";
      };
      sketchybarExe = sketchybarBundle.mainExecutable;
      mediaControlExe = lib.getExe cfg.mediaControlPackage;
      artworkCachePath = "${config.xdg.cache.directory}/sketchybar/media/artwork.png";

      runtimeConfig = pkgs.writeText "sketchybar-config.json" (builtins.toJSON {
        bar = {
          inherit (cfg) position topmost height;
          y_offset = cfg.yOffset;
        };
        inherit (cfg) fonts colors layout;
        widgets = {
          quote = {
            inherit (cfg.widgets.quote) file display;
            max_chars = cfg.widgets.quote.maxChars;
            scroll_duration = cfg.widgets.quote.scrollDuration;
            hover_delay = cfg.widgets.quote.hoverDelay;
            interval_minutes = cfg.widgets.quote.intervalMinutes;
            display_seconds = cfg.widgets.quote.displaySeconds;
          };
          media = {
            inherit (cfg.widgets.media) display;
            max_chars = cfg.widgets.media.maxChars;
            hover_delay = cfg.widgets.media.hoverDelay;
            artwork_cache = artworkCachePath;
            media_control = mediaControlExe;
            sketchybar = sketchybarExe;
            sips = "/usr/bin/sips";
            base64 = "/usr/bin/base64";
          };
          battery = {
            update_freq = cfg.widgets.battery.updateFreq;
            pmset = "/usr/bin/pmset";
          };
          datetime = {
            inherit (cfg.widgets.datetime) format;
          };
        };
      });

      sketchybarConfig = pkgs.runCommand "sketchybar-config" {} ''
        mkdir -p "$out/lib" "$out/widgets"
        cp ${runtimeConfig} "$out/config.json"
        cp ${./lua/init.lua} "$out/init.lua"
        cp ${./lua/media_service.lua} "$out/media_service.lua"
        cp ${./lua/lib/island.lua} "$out/lib/island.lua"
        cp ${./lua/widgets/quote.lua} "$out/widgets/quote.lua"
        cp ${./lua/widgets/media.lua} "$out/widgets/media.lua"
        cp ${./lua/widgets/battery.lua} "$out/widgets/battery.lua"
        cp ${./lua/widgets/datetime.lua} "$out/widgets/datetime.lua"

        cat > "$out/sketchybarrc" <<EOF
        #!${pkgs.runtimeShell}
        export SKETCHYBAR_CONFIG_DIR="$out"
        exec ${lib.escapeShellArg luaBin} "$out/init.lua"
        EOF
        chmod +x "$out/sketchybarrc"
      '';
    in {
      packages =
        [cfg.package]
        ++ lib.optional (hasWidget "media") cfg.mediaControlPackage;

      xdg.config.files."sketchybar/sketchybarrc" = {
        exclusive = true;
        source = "${sketchybarConfig}/sketchybarrc";
      };

      userServices =
        {
          sketchybar = {
            command = [sketchybarExe];
            environment.XDG_CONFIG_HOME = config.xdg.config.directory;
            logFile = "${config.directory}/Library/Logs/sketchybar.log";
            restart = "on-failure";
            restartOnSwitch = true;
          };
        }
        // lib.optionalAttrs (hasWidget "media") {
          sketchybar-media = {
            command = [luaBin "${sketchybarConfig}/media_service.lua"];
            environment.SKETCHYBAR_CONFIG_DIR = toString sketchybarConfig;
            logFile = "${config.directory}/Library/Logs/sketchybar-media.log";
            dependsOn = ["sketchybar"];
            restart = "always";
          };
        };
    };

    tests.cases = {pkgs, ...}: {
      rejects-duplicate-widgets-across-slots = {
        protects = "sketchybar rejects placing the same widget in more than one layout slot";
        platforms = ["aarch64-darwin"];
        host.myconfig.ifEnabled.sketchybar = {
          enable = true;
          layout = {
            left = ["quote" "datetime"];
            right = ["datetime"];
          };
        };
        fails = "more than once across slots";
      };

      rejects-relative-quote-file = {
        protects = "sketchybar rejects a non-absolute quote file path";
        platforms = ["aarch64-darwin"];
        host.myconfig.ifEnabled.sketchybar = {
          enable = true;
          widgets.quote.file = "quotes.txt";
        };
        fails = "must be an absolute path";
      };

      omits-media-service-without-media-widget = {
        protects = "disabling the media widget omits the media stream user service and package";
        platforms = ["aarch64-darwin"];
        host.myconfig.ifEnabled.sketchybar = {
          enable = true;
          layout.right = ["battery" "datetime"];
        };
        expr = result: builtins.hasAttr "sketchybar-media" result.options.userServices.value;
        expected = false;
      };

      lua-widget-logic = {
        protects = "Lua widget helpers parse quotes, media labels, battery output, minute delays, and hover cancellation";
        platforms = ["aarch64-darwin"];
        host.myconfig.ifEnabled.sketchybar.enable = true;
        build = result: let
          luaBin = lib.getExe result.options.myconfig.sketchybar.luaPackage.value;
        in
          pkgs.runCommand "sketchybar-lua-tests" {} ''
            ${luaBin} ${./lua/test.lua} ${./lua}
            touch "$out"
          '';
      };
    };
  })
