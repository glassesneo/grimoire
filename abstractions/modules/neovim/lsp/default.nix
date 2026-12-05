{
  delib,
  lib,
  ...
}:
delib.module ({cfg, ...}: {
  name = "neovim.lsp";
  tests.fixture = ["neovim"];
  meta.description = "Assemble language-owned LSP configurations, connect Neovim to language servers, and format buffers through them.";

  options = {
    enable = delib.boolOption true;
    format = delib.boolOption true "Format buffers before saving through servers enabled for formatting on that buffer's filetype.";
    registrations = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule {
        options = {
          filetypes = lib.mkOption {
            type = lib.types.nonEmptyListOf lib.types.str;
            description = "Neovim filetypes owned by this registration.";
          };
          servers = lib.mkOption {
            type = lib.types.attrsOf (lib.types.submodule {
              options = {
                format = delib.boolOption true;
              };
            });
            default = {};
            description = "Language servers enabled for this registration's filetypes and whether each may format them on save.";
          };
          packages = lib.mkOption {
            type = lib.types.listOf lib.types.package;
            default = [];
            description = "Language-server and formatter binaries added to Neovim's wrapper PATH while this backend is enabled.";
          };
          runtime = lib.mkOption {
            type = lib.types.nullOr (lib.types.submodule {
              options = {
                pure = lib.mkOption {
                  type = lib.types.path;
                };
                impure = lib.mkOption {
                  type = lib.types.str;
                };
              };
            });
            default = null;
            description = "Runtime directory supplying lsp/ or after/lsp/ server definitions.";
          };
        };
      });
      default = {};
      description = "Language-owned contributions; disabling this backend ignores all contributions.";
    };
  };

  constraints.ifEnabled = [
    {
      assertion = let
        filetypes = lib.concatMap (entry: entry.filetypes) (builtins.attrValues cfg.registrations);
      in
        lib.length filetypes == lib.length (lib.unique filetypes);
      message = "neovim.lsp.registrations must assign each filetype to only one registration";
    }
  ];

  tests.cases = {pkgs, ...}: {
    filetype-and-format-policy = {
      moduleSystem = "bundles";
      uses = ["colorscheme"];
      protects = "registrations scope shared and single-language servers to their declared filetypes and format on save only through servers enabled for formatting on that buffer's filetype, staying silent when none is attached";
      modules.fixture-feature = {
        myconfig.always.neovim.lsp.registrations = {
          first = {
            filetypes = ["ft_a"];
            servers.shared_ls.format = true;
          };
          second = {
            filetypes = ["ft_b"];
            servers.shared_ls.format = false;
          };
          multi = {
            filetypes = ["ft_multi"];
            servers = {
              checker_ls.format = false;
              fmt_ls.format = true;
            };
          };
        };
        myconfig.always.neovim.settings.initLua = lib.mkBefore ''
          vim.lsp.config("shared_ls", { cmd = { "true" }, filetypes = { "ft_a", "ft_b", "unregistered" } })
          vim.lsp.config("checker_ls", { cmd = { "true" }, filetypes = { "ft_multi", "unregistered" } })
          vim.lsp.config("fmt_ls", { cmd = { "true" }, filetypes = { "ft_multi", "unregistered" } })
        '';
      };
      build = result:
        pkgs.runCommand "neovim-lsp-policy" {} ''
          export HOME=$TMPDIR/home XDG_CONFIG_HOME=$TMPDIR/config XDG_DATA_HOME=$TMPDIR/data
          export XDG_STATE_HOME=$TMPDIR/state XDG_CACHE_HOME=$TMPDIR/cache
          mkdir -p "$HOME"
          ${lib.getExe result.packages.neovim} --headless -i NONE -c 'lua local ok, err = pcall(dofile, "${./tests/policy.lua}"); if not ok then print(err); vim.cmd("cquit") end'
          touch "$out"
        '';
    };
    global-format-disabled = {
      moduleSystem = "bundles";
      uses = ["colorscheme"];
      protects = "neovim.lsp.format = false suppresses save-time formatting even when a registration enables formatting for its server";
      host.myconfig.ifEnabled.neovim.lsp.format = false;
      modules.fixture-feature = {
        myconfig.always.neovim.lsp.registrations.only = {
          filetypes = ["ft_a"];
          servers.fmt_ls.format = true;
        };
        myconfig.always.neovim.settings.initLua = lib.mkBefore ''
          vim.lsp.config("fmt_ls", { cmd = { "true" }, filetypes = { "ft_a" } })
        '';
      };
      build = result:
        pkgs.runCommand "neovim-lsp-global-format-disabled" {} ''
          export HOME=$TMPDIR/home XDG_CONFIG_HOME=$TMPDIR/config XDG_DATA_HOME=$TMPDIR/data
          export XDG_STATE_HOME=$TMPDIR/state XDG_CACHE_HOME=$TMPDIR/cache
          mkdir -p "$HOME"
          ${lib.getExe result.packages.neovim} --headless -i NONE -c 'lua local ok, err = pcall(dofile, "${./tests/global_format_disabled.lua}"); if not ok then print(err); vim.cmd("cquit") end'
          touch "$out"
        '';
    };
    duplicate-filetype = {
      moduleSystem = "bundles";
      uses = ["colorscheme"];
      protects = "registrations cannot give the same filetype two owners";
      modules.fixture-feature.myconfig.always.neovim.lsp.registrations = {
        first = {
          filetypes = ["shared"];
          servers.first_ls = {};
        };
        second = {
          filetypes = ["shared"];
          servers.second_ls = {};
        };
      };
      fails = "neovim.lsp.registrations must assign each filetype to only one registration";
    };
  };

  myconfig.ifEnabled.neovim.settings = {pkgs, ...}: let
    active = lib.filterAttrs (_: entry: entry.servers != {}) cfg.registrations;
    runtimes =
      lib.mapAttrs'
      (name: entry: lib.nameValuePair "grimoire-lsp-${name}" entry.runtime)
      (lib.filterAttrs (_: entry: entry.runtime != null) active);
  in
    lib.optionalAttrs (active != {}) {
      plugins.start = [pkgs.vimPlugins.nvim-lspconfig];
      extraBinPath = lib.unique (lib.concatMap (entry: entry.packages) (builtins.attrValues active));
      initLua = ''
        vim.g.grimoire_lsp = ${lib.generators.toLua {} {
          inherit (cfg) format;
          registrations =
            lib.mapAttrs (_: entry: {
              inherit (entry) filetypes;
              servers = lib.mapAttrs (_: server: {inherit (server) format;}) entry.servers;
            })
            active;
        }}
      '';
      plugins.dev =
        runtimes
        // {
          grimoire-lsp = {
            pure = ./config;
            impure = "~/grimoire/abstractions/modules/neovim/lsp/config";
          };
        };
    };
})
