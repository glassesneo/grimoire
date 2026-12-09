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
  inherit (inputs) vicinae;
in {
  name = "vicinae";
  tests.fixture = ["defaults" "exclusive" "roles.launcher" "services"];
  meta = {
    description = "Provide the Vicinae launcher as a login service with a stable code-signing identity.";
    tags = ["gui"];
    role = "launcher";
  };

  options = {pkgs, ...}: let
    # Upstream's own nixpkgs keeps vicinae.cachix substitutes usable for its
    # dependencies. wrapQtAppsHook walks the whole bundle, wrapping
    # MediaRemoteAdapter.framework's dylib as an executable and crashing bash 5.3
    # on its directory symlinks.
    upstream = vicinae.packages.${pkgs.stdenv.hostPlatform.system}.default.overrideAttrs (old:
      lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
        dontWrapQtApps = true;
        preFixup =
          (old.preFixup or "")
          + ''
            for program in "$out/Applications/Vicinae.app/Contents/MacOS"/* "$out/libexec/vicinae"/*; do
              wrapQtApp "$program"
            done
          '';
      });
    patched =
      if cfg.patches == []
      then upstream
      else
        upstream.overrideAttrs (old: {
          patches = (old.patches or []) ++ cfg.patches;
        });
  in
    with delib; {
      enable = boolOption false;
      patches = mylib.accumulatingOption (lib.mkOption {
        type = lib.types.listOf lib.types.path;
        default = [];
        description = "Patches applied to Vicinae's source before building.";
      });
      package = packageOption patched "Package installed as the app; setting it bypasses `vicinae.patches`.";
    };

  myconfig.always.roles.launcher.holder = "vicinae";

  hjem.always = {pkgs, ...}: {
    options.vicinae.settings = lib.mkOption {
      inherit (pkgs.formats.json {}) type;
      default = {};
      description = "Settings layered over Vicinae's own settings.json through VICINAE_OVERRIDES; keys set here take precedence over changes made in the app.";
    };
  };

  hjem.ifEnabled = {
    config,
    pkgs,
    ...
  }: let
    # stabilizeApp rejects the browser native-messaging host, which names the
    # package's store path, so only the bundle and the CLI link are kept. The
    # equal-length name keeps Mach-O rewrites in place.
    bundled = pkgs.runCommand (builtins.substring 33 (-1) (baseNameOf cfg.package.outPath)) {nativeBuildInputs = [pkgs.perl];} ''
      mkdir "$out"
      cp -a ${cfg.package}/Applications ${cfg.package}/bin "$out/"
      chmod -R u+w "$out"
      find "$out" -type f -exec env SOURCE=${cfg.package} OUT="$out" perl -0777 -pi -e 's/\Q$ENV{SOURCE}\E/$ENV{OUT}/g' {} +
    '';
    # stabilizeApp re-signs its input, so patches come before it.
    package = myconfig.app-identity.stabilizeApp bundled;
    app = "${package}/Applications/Vicinae.app";
  in {
    packages = [package];

    files."Applications/Vicinae.app" = {
      exclusive = true;
      source = app;
    };

    userServices.vicinae = {
      command = ["${app}/Contents/MacOS/vicinae-cli" "server"];
      environment.VICINAE_OVERRIDES = toString ((pkgs.formats.json {}).generate "vicinae-settings.json" config.vicinae.settings);
      restart = "on-failure";
    };

    vicinae.settings = {
      telemetry.system_info = true;
      input_server.enabled = true;
      tray.enabled = false;
      search_files_in_root = false;
      activate_on_single_click = false;
      escape_key_behavior = "navigate_back";
      pop_on_backspace = true;
      close_on_focus_loss = true;
      pop_to_root_on_close = true;
      wrap_navigation = true;
      favicon_service = "twenty";
      global_shortcuts.toggle = "control+space";
      launcher_window = {
        material = "liquid_glass";
        rounding = 30;
        size = {
          width = 780;
          height = 500;
        };
        compact_mode.enabled = true;
        clock = {
          enabled = false;
          format = "HH:mm";
          interval = 60;
        };
      };
    };
  };

  darwin.ifEnabled.nix.settings = {
    extra-substituters = ["https://vicinae.cachix.org"];
    extra-trusted-public-keys = ["vicinae.cachix.org-1:1kDrfienkGHPYbkpNj1mWTr7Fm1+zcenzgTizIcI3oc="];
  };
})
