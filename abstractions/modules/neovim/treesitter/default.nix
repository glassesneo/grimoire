{
  delib,
  lib,
  ...
}:
delib.module ({cfg, ...}: {
  name = "neovim.treesitter";
  meta.description = "Assemble language-owned Tree-sitter parsers and queries and apply their buffer settings.";

  options = {pkgs, ...}: {
    enable = delib.boolOption true;
    grammars = lib.mkOption {
      type = lib.types.lazyAttrsOf lib.types.package;
      readOnly = true;
      default = pkgs.vimPlugins.nvim-treesitter.builtGrammars;
      defaultText = lib.literalExpression "nixpkgs: nvim-treesitter.builtGrammars";
      description = "Parser packages with the queries matching this backend's nvim-treesitter; language profiles select from this catalogue.";
    };
    registrations = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule {
        options = {
          grammars = lib.mkOption {
            type = lib.types.listOf lib.types.package;
            default = [];
            description = "Parser packages, including any auxiliary parsers needed by this language.";
          };
          filetypes = lib.mkOption {
            type = lib.types.attrsOf lib.types.str;
            default = {};
            description = "Neovim filetype to Tree-sitter parser-name mapping.";
          };
          highlight = delib.boolOption true;
          indent = delib.boolOption true;
        };
      });
      default = {};
      description = "Language-owned contributions; disabling this backend ignores all contributions.";
    };
  };

  constraints.ifEnabled = [
    {
      assertion = let
        filetypes = lib.concatMap (entry: builtins.attrNames entry.filetypes) (builtins.attrValues cfg.registrations);
      in
        lib.length filetypes == lib.length (lib.unique filetypes);
      message = "neovim.treesitter.registrations must assign each filetype to only one registration";
    }
  ];

  myconfig.ifEnabled.neovim.settings = {pkgs, ...}:
    lib.optionalAttrs (cfg.registrations != {}) {
      plugins.start = [
        (pkgs.vimPlugins.nvim-treesitter.withPlugins (_:
            lib.unique (lib.concatMap (entry: entry.grammars) (builtins.attrValues cfg.registrations))))
      ];
      initLua = ''
        vim.g.grimoire_treesitter = ${lib.generators.toLua {} (lib.mapAttrs (_: entry: {
            inherit (entry) filetypes highlight indent;
          })
          cfg.registrations)}
      '';
      plugins.dev.grimoire-treesitter = {
        pure = ./config;
        impure = "~/grimoire/abstractions/modules/neovim/treesitter/config";
      };
    };
})
