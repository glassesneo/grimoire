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
  name = "neovim.languages.python";
  tests.fixture = ["neovim.languages" "neovim.lsp" "neovim.treesitter"];
  meta.description = "Configure Python editing support in Neovim.";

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
      python = {
        filetypes = ["python"];
        servers = {
          ruff.format = cfg.lsp.format;
          ty.format = false;
        };
      };
    };
    neovim.treesitter.registrations = lib.optionalAttrs cfg.treesitter.enable {
      python = {
        grammars = with myconfig.neovim.treesitter.grammars; [python];
        filetypes = {python = "python";};
        inherit (cfg.treesitter) highlight indent;
      };
    };
  };
})
