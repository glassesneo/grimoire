{
  delib,
  inputs,
  lib,
  mylib,
  ...
}: let
  inherit (inputs) mnw neovim-nightly-overlay;

  themes = import ./themes.nix {inherit lib mylib;};
in
  delib.module ({
    cfg,
    opt,
    myconfig,
    ...
  }: let
    bundleDev = pkgs: mnwConfig: let
      purePaths = lib.mapAttrsToList (_: v: v.pure) mnwConfig.plugins.dev;
    in
      if purePaths == []
      then mnwConfig
      else
        mnwConfig
        // {
          plugins =
            mnwConfig.plugins
            // {
              dev = {};
              startAttrs =
                mnwConfig.plugins.startAttrs
                // {
                  grimoire = pkgs.symlinkJoin {
                    name = "grimoire-config";
                    paths = purePaths;
                  };
                };
            };
          extraBuilderArgs =
            (mnwConfig.extraBuilderArgs or {})
            // {
              passthru =
                ((mnwConfig.extraBuilderArgs or {}).passthru or {})
                // {
                  inherit ((mnw.lib.uncheckedWrap pkgs mnwConfig)) devMode;
                };
            };
        };

    mkPackage = pkgs: resolved: let
      base = opt.settings.valueMeta.configuration;
      final =
        if resolved == null
        then base
        else
          base.extendModules {
            modules = [(mylib.sources.prioritize mylib.sources.priorities.module base.options (themes.of resolved pkgs resolved))];
          };
      failedAssertions = mylib.assertions.failed final.config.assertions;
    in
      if failedAssertions != []
      then throw "\nFailed mnw assertions:\n${lib.concatMapStrings (message: "- ${message}\n") failedAssertions}"
      else lib.showWarnings final.config.warnings (mnw.lib.uncheckedWrap pkgs (bundleDev pkgs final.config));
  in {
    name = "neovim";
    meta = {
      description = "Provide and configure Neovim.";
      role = "editor";
    };

    options = {pkgs, ...}: let
      borderPresets = ["none" "single" "double" "rounded" "solid" "bold" "shadow"];
      borderList =
        lib.types.addCheck (lib.types.listOf lib.types.str)
        (entries: builtins.length entries == 8 && lib.all (entry: !(lib.hasInfix "," entry)) entries)
        // {description = "list of 8 border cells without commas";};
    in
      with delib; {
        enable = boolOption true;
        border = lib.mkOption {
          type = lib.types.either (lib.types.enum borderPresets) borderList;
          default = "none";
          description = "Floating-window border style, or the 8 clockwise border cells starting from the top-left corner.";
        };
        snacks = lib.mkOption {
          type = lib.types.attrsOf (pkgs.formats.json {}).type;
          default = {};
          description = "Snacks setup options contributed by features; the parent installs and configures the shared plugin once.";
        };
        snacksDependencies = mylib.accumulatingOption (lib.mkOption {
          type = lib.types.listOf lib.types.package;
          default = [];
          description = "Plugin dependencies requested by Snacks features.";
        });
        settings = lib.mkOption {
          type = lib.types.submoduleWith {
            specialArgs = {
              inherit pkgs;
              modulesPath = "${mnw}/modules";
            };
            modules = [
              "${mnw}/modules/options.nix"
              {options = lib.genAttrs ["assertions" "warnings"] (_: mylib.accumulatingOption (lib.mkOption {}));}
            ];
          };
          default = {};
          description = "mnw configuration that builds the Neovim package. Each feature module contributes its plugins and its own Lua runtime directory.";
        };
        package = packageOption (mkPackage pkgs null);
      };

    myconfig.always.roles.editor.holder = "neovim";

    myconfig.always.neovim.settings = {pkgs, ...}: {
      inherit (cfg) enable;
      plugins.start = lib.optionals (cfg.snacks != {}) [
        (pkgs.vimPlugins.snacks-nvim
          // {dependencies = lib.unique ((pkgs.vimPlugins.snacks-nvim.dependencies or []) ++ cfg.snacksDependencies);})
      ];
      initLua = lib.mkMerge [
        (lib.mkBefore ''
          do
            local app = vim.env.NVIM_APPNAME or "nvim"
            local escaped = vim.pesc(app)
            local xdg_patterns = {
              "/" .. escaped .. "$",
              "/" .. escaped .. "/after$",
              "/" .. escaped .. "/site$",
              "/" .. escaped .. "/site/after$",
            }
            local function is_xdg_path(path)
              for _, pattern in ipairs(xdg_patterns) do
                if path:find(pattern) then
                  return true
                end
              end
              return false
            end
            vim.opt.packpath = { mnw.configDir, vim.env.VIMRUNTIME }
            vim.opt.rtp = vim.tbl_filter(function (path)
              return not is_xdg_path(path)
            end, vim.opt.rtp:get())
          end
          vim.loader.enable()
          for _, plugin in ipairs({
            "gzip",
            "tarPlugin",
            "tohtml",
            "tutor",
            "zipPlugin",
            "nvim_zip_plugin",
            "netrw",
            "netrwPlugin",
            "netrwSettings",
            "netrwFileHandlers",
          }) do
            vim.g["loaded_" .. plugin] = 1
          end
          vim.o.winborder = ${lib.generators.toLua {} (
            if builtins.isList cfg.border
            then lib.concatStringsSep "," cfg.border
            else cfg.border
          )}
        '')
        (lib.optionalString (cfg.snacks != {}) ''
          require("snacks").setup(${lib.generators.toLua {} cfg.snacks})
        '')
      ];
      neovim = neovim-nightly-overlay.packages.${pkgs.stdenv.system}.default;
      plugins.dev.grimoire = {
        pure = ./config;
        impure = "~/grimoire/abstractions/modules/neovim/config";
      };
    };

    hjem.ifEnabled = {
      packages = [
        cfg.package
      ];

      zsh.zabrze.snippets.neovim = {
        trigger = "nv";
        snippet = "nvim";
      };
    };

    # The nightly overlay's builds are pushed here; keeping its own nixpkgs
    # keeps them substitutable.
    darwin.ifEnabled.nix.settings = {
      extra-substituters = ["https://nix-community.cachix.org"];
      extra-trusted-public-keys = ["nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="];
    };

    # Bundle names depend on `myconfig`, so they stay inside `mkMerge`, whose
    # shape Denix reads before `myconfig` is evaluated.
    bundles.ifEnabled = {pkgs, ...}:
      lib.mkMerge [
        {
          neovim = {
            package = mkPackage pkgs null;
            publish = true;
          };
        }
        (lib.mapAttrs' (combination: resolved:
          lib.nameValuePair "neovim-${combination}" {
            package = mkPackage pkgs resolved;
            publish = true;
          })
        (lib.filterAttrs (_: resolved: themes.of resolved != null) myconfig.colorscheme.combinations))
      ];
  })
