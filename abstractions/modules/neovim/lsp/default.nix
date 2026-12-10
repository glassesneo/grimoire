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
