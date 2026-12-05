{
  delib,
  lib,
  ...
}:
delib.module ({
  cfg,
  myconfig,
  ...
}: {
  name = "neovim.languages.lua";
  tests.fixture = ["neovim.languages" "neovim.lsp" "neovim.treesitter"];
  meta.description = "Configure Lua editing support in Neovim.";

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
    workspace-runtime-fallback = {
      moduleSystem = "bundles";
      uses = ["colorscheme"];
      protects = "emmylua_ls adds Neovim's runtime library only when the workspace has no Lua analyzer configuration file";
      build = result:
        pkgs.runCommand "neovim-lua-emmylua-fallback" {} ''
          export HOME=$TMPDIR/home XDG_CONFIG_HOME=$TMPDIR/config XDG_DATA_HOME=$TMPDIR/data
          export XDG_STATE_HOME=$TMPDIR/state XDG_CACHE_HOME=$TMPDIR/cache
          mkdir -p "$HOME" "$TMPDIR/plain" "$TMPDIR/configured"
          echo '{}' > "$TMPDIR/configured/.emmyrc.json"
          PLAIN="$TMPDIR/plain" CONFIGURED="$TMPDIR/configured" \
            ${lib.getExe result.packages.neovim} --headless -i NONE -c 'lua local ok, err = pcall(dofile, "${./tests/runtime_fallback.lua}"); if not ok then print(err); vim.cmd("cquit") end'
          touch "$out"
        '';
    };
  };

  myconfig.ifEnabled = {
    neovim.lsp.registrations = lib.optionalAttrs cfg.lsp.enable {
      lua = {
        filetypes = ["lua"];
        servers.emmylua_ls.format = cfg.lsp.format;
        runtime = {
          pure = ./config;
          impure = "~/grimoire/abstractions/modules/neovim/languages/lua/config";
        };
      };
    };
    neovim.treesitter.registrations = lib.optionalAttrs cfg.treesitter.enable {
      lua = {
        grammars = with myconfig.neovim.treesitter.grammars; [lua];
        filetypes = {lua = "lua";};
        inherit (cfg.treesitter) highlight indent;
      };
    };
  };
})
