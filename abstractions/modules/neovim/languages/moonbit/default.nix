{
  delib,
  inputs,
  lib,
  ...
}:
delib.module ({cfg, ...}: {
  name = "neovim.languages.moonbit";
  tests.fixture = ["neovim.languages" "neovim.lsp" "neovim.treesitter"];
  meta.description = "Configure MoonBit editing support in Neovim.";

  options = with delib; {
    enable = boolOption true;
    lsp = {
      enable = boolOption true;
      format = boolOption true;
    };
    treesitter = {
      enable = boolOption true;
      highlight = boolOption true;
      indent = boolOption true "Use Tree-sitter indentation when an indent query is available; otherwise retain filetype indentation.";
    };
  };

  tests.cases = {pkgs, ...}: {
    buffer-activation = {
      moduleSystem = "bundles";
      uses = ["colorscheme"];
      protects = "MoonBit buffers detect the moonbit filetype, load the pinned grammar and upstream queries cleanly in Neovim, and resolve moonbit_lsp";
      build = result:
        pkgs.runCommand "neovim-moonbit-buffer" {} ''
          export HOME=$TMPDIR/home XDG_CONFIG_HOME=$TMPDIR/config XDG_DATA_HOME=$TMPDIR/data
          export XDG_STATE_HOME=$TMPDIR/state XDG_CACHE_HOME=$TMPDIR/cache
          mkdir -p "$HOME"
          ${lib.getExe result.packages.neovim} --headless -i NONE -c 'lua local ok, err = pcall(dofile, "${./tests/buffer.lua}"); if not ok then print(err); vim.cmd("cquit") end'
          touch "$out"
        '';
    };
  };

  myconfig.ifEnabled = {pkgs, ...}: let
    grammar = pkgs.tree-sitter.buildGrammar {
      language = "moonbit";
      version = "0-unstable-${builtins.substring 0 7 inputs._meta.tree-sitter-moonbit.rev}";
      src = inputs.tree-sitter-moonbit;
    };
  in {
    neovim.settings.initLua = ''
      vim.filetype.add({ extension = { mbt = "moonbit" } })
    '';
    neovim.lsp.registrations = lib.optionalAttrs cfg.lsp.enable {
      moonbit = {
        filetypes = ["moonbit"];
        servers.moonbit_lsp.format = cfg.lsp.format;
        runtime = {
          pure = ./config;
          impure = "~/grimoire/abstractions/modules/neovim/languages/moonbit/config";
        };
      };
    };
    neovim.treesitter.registrations = lib.optionalAttrs cfg.treesitter.enable {
      moonbit = {
        grammars = [grammar];
        filetypes = {moonbit = "moonbit";};
        inherit (cfg.treesitter) highlight indent;
      };
    };
  };
})
