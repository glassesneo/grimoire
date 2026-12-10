{
  delib,
  inputs,
  lib,
  mylib,
  ...
}: let
  colorschemeTheme = import ./themes.nix {inherit lib;};
in
  delib.module ({
    cfg,
    myconfig,
    ...
  }: let
    theme = lib.filterAttrs (_: table: table != {}) cfg.theme;

    previewTools = pkgs: [pkgs.poppler-utils pkgs.resvg];

    # Subcommands and --version/--help come first, so they reach elio unchanged.
    mkPackage = pkgs: theme: let
      toml = pkgs.formats.toml {};
      flags =
        ["--config" (toml.generate "config.toml" cfg.settings)]
        ++ lib.optionals (theme != {}) ["--theme" (toml.generate "theme.toml" theme)];
      elio = lib.getExe cfg.package;
    in
      pkgs.writeShellScriptBin "elio" ''
        PATH=$PATH:${lib.makeBinPath (previewTools pkgs)}
        case "''${1-}" in
          shell | portal | --portal-chooser | -V | --version | -h | --help) exec ${elio} "$@" ;;
        esac
        exec ${elio} ${lib.escapeShellArgs flags} "$@"
      '';
  in {
    name = "elio";
    meta.description = "Provide and publish elio, configure its settings and theme, and integrate it with Zsh.";

    options = {pkgs, ...}: let
      inherit (lib) types;
      # elio 1.15.0 declares rust-version = "1.99" while pinned nixpkgs provides 1.98.
      upstream = (pkgs.callPackage "${inputs.elio}/nix/package.nix" {}).overrideAttrs (old: {
        cargoBuildFlags = (old.cargoBuildFlags or []) ++ ["--ignore-rust-version"];
      });
      patched =
        if cfg.patches == []
        then upstream
        else
          upstream.overrideAttrs (old: {
            patches = (old.patches or []) ++ cfg.patches;
          });
      table = types.attrsOf (pkgs.formats.toml {}).type;
      tables = types.attrsOf table;
      section = type:
        lib.mkOption {
          inherit type;
          default = {};
        };
    in
      with delib; {
        enable = boolOption true;
        patches = mylib.accumulatingOption (lib.mkOption {
          type = types.listOf types.path;
          default = [];
          description = "Patches applied to elio's source before building.";
        });
        package = packageOption patched "Package installed and published; setting it bypasses `elio.patches`.";
        settings = lib.mkOption {
          type = tables;
          default = {};
          description = "Settings written to elio's `config.toml`, by table and key.";
        };
        theme = lib.mkOption {
          type = types.submodule {
            options = {
              palette = section table;
              focused_entry = section table;
              preview = section tables;
              classes = section tables;
              directories = section tables;
              extensions = section tables;
              files = section tables;
            };
          };
          default = {};
          description = "Tables of elio's `theme.toml`, overriding elio's built-in theme; with every table empty, no file is written.";
        };
      };

    myconfig.ifEnabled.elio.settings = {
      open.rules = [
        {
          type = "text";
          command = "$EDITOR";
          terminal = true;
        }
      ];
      keys = {
        nav_up = ["k" "up" "ctrl+p"];
        nav_down = ["j" "down" "ctrl+n"];
        page_up = ["pageup" "ctrl+u"];
        page_down = ["pagedown" "ctrl+d"];
        quit = "Q";
        quit_without_cd = "q";
      };
    };

    hjem.ifEnabled = {pkgs, ...}: let
      toml = pkgs.formats.toml {};
    in {
      packages = [cfg.package] ++ previewTools pkgs;

      xdg.config.files =
        {
          "elio/config.toml" = {
            exclusive = true;
            generator = toml.generate "config.toml";
            value = cfg.settings;
          };
        }
        // lib.optionalAttrs (theme != {}) {
          "elio/theme.toml" = {
            exclusive = true;
            generator = toml.generate "theme.toml";
            value = theme;
          };
        };

      zsh.zshrc.elio.text = ''
        source ${pkgs.runCommand "elio-init.zsh" {} "${lib.getExe cfg.package} shell init zsh > $out"}
      '';
    };

    bundles.ifEnabled = {pkgs, ...}:
      lib.mkMerge [
        {
          elio = {
            package = mkPackage pkgs theme;
            publish = true;
          };
        }
        (lib.mapAttrs' (combination: resolved:
          lib.nameValuePair "elio-${combination}" {
            package = mkPackage pkgs (lib.recursiveUpdate (colorschemeTheme resolved) theme);
            publish = true;
          })
        myconfig.colorscheme.combinations)
      ];
  })
