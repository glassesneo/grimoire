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
  name = "neovim.languages.zig";
  tests.fixture = ["neovim.languages" "neovim.lsp" "neovim.treesitter"];
  meta.description = "Configure Zig editing support in Neovim.";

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

  myconfig.ifEnabled = {
    neovim.lsp.registrations = lib.optionalAttrs cfg.lsp.enable {
      zig = {
        filetypes = [
          "zig"
          "zir"
        ];
        servers.zls.format = cfg.lsp.format;
      };
    };
    neovim.treesitter.registrations = lib.optionalAttrs cfg.treesitter.enable {
      zig = {
        grammars = with myconfig.neovim.treesitter.grammars; [zig];
        filetypes = {zig = "zig";};
        inherit (cfg.treesitter) highlight indent;
      };
    };
  };
})
