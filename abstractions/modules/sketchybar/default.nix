{
  delib,
  inputs,
  lib,
  ...
}: let
  argbType = lib.types.strMatching "0x[0-9a-fA-F]{8}";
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
  }: {
    name = "sketchybar";
    meta.description = "Provide SketchyBar as a user service configured in Lua through SbarLua.";
    tests.fixture = ["app-identity" "exclusive" "fonts" "imprynt" "services" "xdg"];

    options = {pkgs, ...}:
      with delib; {
        enable = boolOption false;
        package = packageOption pkgs.sketchybar;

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
            quoteAccents = lib.mkOption {
              type = lib.types.nonEmptyListOf argbType;
              default = [
                "0xffeb6f92"
                "0xfff6c177"
                "0xff9ccfd8"
                "0xffc4a7e7"
                "0xffebbcba"
              ];
              description = "Palette of `0xAARRGGBB` accent colors rotated across revealed quotes.";
            };
          };
        } {};
      };

    constraints.ifEnabled = [
      {
        assertion = myconfig.fonts.enable;
        message = "sketchybar.enable = true requires fonts.enable = true";
      }
    ];

    hjem.ifEnabled = {
      config,
      pkgs,
      ...
    }: let
      luaPackage = pkgs.lua5_5.withPackages (ps: [
        pkgs.sbarlua
        ps.dkjson
      ]);
      mediaControlPackage = pkgs.callPackage ./media-control.nix {
        source = inputs.media-control;
        inherit (inputs._meta.media-control) version;
        mediaremoteAdapter = inputs.mediaremote-adapter;
      };
      luaBin = lib.getExe luaPackage;
      sketchybarBundle = myconfig.app-identity.mkAppBundle {
        executable = lib.getExe cfg.package;
        name = "sketchybar";
        inherit (cfg.package) version;
        identifier = "io.github.felixkratz.sketchybar";
      };
      sketchybarExe = sketchybarBundle.mainExecutable;
      fontFamily = myconfig.fonts.entries.maple-nf-jp.family;

      runtimeConfig = pkgs.writeText "sketchybar-config.json" (builtins.toJSON {
        fonts = {
          icon = fontFamily;
          label = fontFamily;
        };
        inherit (cfg) colors;
        paths = {
          quote_file = "${config.xdg.config.directory}/sketchybar/quotes.txt";
          artwork_cache = "${config.xdg.cache.directory}/sketchybar/media/artwork.png";
          media_control = lib.getExe mediaControlPackage;
          sketchybar = sketchybarExe;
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
          cp config.lua init.lua media_service.lua "$out/"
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
      packages = [
        cfg.package
        mediaControlPackage
      ];

      xdg.config.files."sketchybar/sketchybarrc" = {
        exclusive = true;
        source = "${sketchybarConfig}/sketchybarrc";
      };

      userServices = {
        sketchybar = {
          command = [sketchybarExe];
          environment.XDG_CONFIG_HOME = config.xdg.config.directory;
          logFile = "${config.directory}/Library/Logs/sketchybar.log";
          restart = "on-failure";
          restartOnSwitch = true;
        };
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
