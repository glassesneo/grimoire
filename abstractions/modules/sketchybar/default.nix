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
        notchWidth = intOption 200 "Width in points reserved for the display notch between the `q` and `e` slots.";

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
            quoteSurface = mkColorOption "quoteSurface" "0xcc191724";
            quoteIdle = mkColorOption "quoteIdle" "0x706e6a86";
            quoteAccents = listOfOption argbType [
              "0xffeb6f92"
              "0xfff6c177"
              "0xff9ccfd8"
              "0xffc4a7e7"
              "0xffebbcba"
            ] "Palette of `0xAARRGGBB` accent colors rotated across revealed quotes.";
          };
        } {};

        layout = submoduleOption {
          options = {
            left = listOfOption widgetType ["quote"] "Widgets placed on the left side of the bar, left to right.";
            center = listOfOption widgetType [] "Widgets placed in the center of the bar.";
            right = listOfOption widgetType ["media" "battery" "datetime"] "Widgets placed on the right side of the bar, left to right.";
            q = listOfOption widgetType [] "Widgets placed immediately to the left of the notch, left to right.";
            e = listOfOption widgetType [] "Widgets placed immediately to the right of the notch, left to right.";
          };
        } {};

        widgets = submoduleOption {
          options = {
            quote = submoduleOption {
              options = {
                file = strOption "${myconfig.xdg.config}/sketchybar/quotes.txt" "Absolute path to a newline-delimited quote file; when missing or empty, the widget stays hidden.";
                display = strOption "1" "SketchyBar display selector for the quote widget.";
                maxWidth = intOption 48 "Maximum visible width before horizontal scrolling in half-width column units (CJK characters count as 2).";
                scrollSpeed = floatOption 8.0 "Horizontal scroll speed in half-width columns per second.";
                popupWidth = intOption 48 "Maximum visual width per line in the hover popup in half-width column units (CJK characters count as 2).";
                hoverDelay = floatOption 0.5 "Delay in seconds before hovering opens the full-text popup.";
                intervalMinutes = intOption 15 "Interval in minutes between periodic quote reveals, aligned to :00.";
                displaySeconds = intOption 120 "Duration in seconds a revealed quote stays expanded before retracting.";
              };
            } {};
            media = submoduleOption {
              options = {
                display = strOption "1" "SketchyBar display selector for the media widget.";
                maxWidth = intOption 36 "Maximum visible width before horizontal scrolling in half-width column units (CJK characters count as 2).";
                scrollSpeed = floatOption 10.0 "Horizontal scroll speed in half-width columns per second.";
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
        assertion = cfg.notchWidth >= 0;
        message = "sketchybar.notchWidth must be non-negative";
      }
      {
        assertion = cfg.colors.quoteAccents != [];
        message = "sketchybar.colors.quoteAccents must not be empty";
      }
      {
        assertion = lib.hasPrefix "/" cfg.widgets.quote.file;
        message = "sketchybar.widgets.quote.file must be an absolute path";
      }
      {
        assertion = cfg.widgets.quote.maxWidth > 0;
        message = "sketchybar.widgets.quote.maxWidth must be positive";
      }
      {
        assertion = cfg.widgets.quote.scrollSpeed > 0;
        message = "sketchybar.widgets.quote.scrollSpeed must be positive";
      }
      {
        assertion = cfg.widgets.quote.popupWidth > 0;
        message = "sketchybar.widgets.quote.popupWidth must be positive";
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
        assertion = cfg.widgets.media.maxWidth > 0;
        message = "sketchybar.widgets.media.maxWidth must be positive";
      }
      {
        assertion = cfg.widgets.media.scrollSpeed > 0;
        message = "sketchybar.widgets.media.scrollSpeed must be positive";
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
          notch_width = cfg.notchWidth;
        };
        inherit (cfg) fonts colors layout;
        widgets = {
          quote = {
            inherit (cfg.widgets.quote) file display;
            max_width = cfg.widgets.quote.maxWidth;
            scroll_speed = cfg.widgets.quote.scrollSpeed;
            popup_width = cfg.widgets.quote.popupWidth;
            hover_delay = cfg.widgets.quote.hoverDelay;
            interval_minutes = cfg.widgets.quote.intervalMinutes;
            display_seconds = cfg.widgets.quote.displaySeconds;
          };
          media = {
            inherit (cfg.widgets.media) display;
            max_width = cfg.widgets.media.maxWidth;
            scroll_speed = cfg.widgets.media.scrollSpeed;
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

      sketchybarLua = pkgs.stdenvNoCC.mkDerivation {
        pname = "sketchybar-lua";
        version = "0";
        src = ./lua;
        doCheck = true;
        buildPhase = "true";
        checkPhase = ''
          runHook preCheck
          ${lib.escapeShellArg luaBin} test.lua .
          runHook postCheck
        '';
        installPhase = ''
          runHook preInstall
          mkdir -p "$out/lib" "$out/widgets"
          cp init.lua media_service.lua "$out/"
          cp lib/island.lua lib/text.lua "$out/lib/"
          cp widgets/quote.lua widgets/media.lua widgets/battery.lua widgets/datetime.lua "$out/widgets/"
          runHook postInstall
        '';
      };

      sketchybarConfig = pkgs.runCommandLocal "sketchybar-config" {} ''
        mkdir -p "$out"
        cp ${runtimeConfig} "$out/config.json"
        cp -r ${sketchybarLua}/* "$out/"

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
  })
