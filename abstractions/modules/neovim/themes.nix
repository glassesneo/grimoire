{
  lib,
  mylib,
}:
mylib.schemeThemes {
  name = "neovim";
  themes = {
    rose-pine = pkgs: _: {
      plugins.start = [pkgs.vimPlugins.rose-pine];
      # After every feature's setup: the scheme sets the final highlights.
      initLua = lib.mkAfter ''
        require("rose-pine").setup({
          variant = "main",
          dark_variant = "main",
          highlight_groups = {
            NormalFloat = { bg = "base" },
            FloatBorder = { bg = "base" },
            FloatTitle = { bg = "base" },
            Pmenu = { bg = "base" },
            BlinkCmpDoc = { bg = "base" },
            BlinkCmpDocBorder = { bg = "base" },
            BlinkCmpDocSeparator = { bg = "base" },
            TabLineFill = { bg = "base" },
            TabLine = { fg = "subtle", bg = "base" },
            TabLineSel = { fg = "text", bg = "overlay", bold = true },
          },
        })
        vim.cmd.colorscheme("rose-pine")
      '';
    };
  };
}
