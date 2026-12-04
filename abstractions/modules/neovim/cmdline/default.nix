{
  delib,
  lib,
  ...
}:
delib.module ({myconfig, ...}: {
  name = "neovim.cmdline";
  meta.description = "Present Neovim command and search input in a popup without replacing messages or notifications.";
  options.enable = delib.boolOption true;
  tests.fixture = ["neovim"];

  tests.cases = {pkgs, ...}: {
    popup-resize = {
      moduleSystem = "bundles";
      uses = ["colorscheme"];
      protects = "the command popup fits narrow editors and restores its preferred width when the editor grows";
      build = result:
        pkgs.runCommand "neovim-cmdline-popup-resize" {} ''
          export HOME=$TMPDIR/home XDG_CONFIG_HOME=$TMPDIR/config XDG_DATA_HOME=$TMPDIR/data
          export XDG_STATE_HOME=$TMPDIR/state XDG_CACHE_HOME=$TMPDIR/cache
          mkdir -p "$HOME"
          ${lib.getExe result.packages.neovim} --headless -i NONE -c 'lua local ok, err = pcall(dofile, "${./tests/resize.lua}"); if not ok then print(err); vim.cmd("cquit") end'
          touch "$out"
        '';
    };
    borderless-popup = {
      moduleSystem = "bundles";
      uses = ["colorscheme"];
      protects = "with default borderless neovim.border, cmdline and input prompt popups render without border glyphs or prompt-title errors";
      build = result:
        pkgs.runCommand "neovim-cmdline-borderless-popup" {} ''
          export HOME=$TMPDIR/home XDG_CONFIG_HOME=$TMPDIR/config XDG_DATA_HOME=$TMPDIR/data
          export XDG_STATE_HOME=$TMPDIR/state XDG_CACHE_HOME=$TMPDIR/cache
          mkdir -p "$HOME"
          ${lib.getExe result.packages.neovim} --headless -i NONE -c 'lua local ok, err = pcall(dofile, "${./tests/border.lua}"); if not ok then print(err); vim.cmd("cquit") end'
          touch "$out"
        '';
    };
    shadow-popup = {
      moduleSystem = "bundles";
      uses = ["colorscheme"];
      protects = "shadow neovim.border mounts cmdline and input prompt popups without failing on border title text";
      host.myconfig.ifEnabled.neovim.border = "shadow";
      build = result:
        pkgs.runCommand "neovim-cmdline-shadow-popup" {} ''
          export HOME=$TMPDIR/home XDG_CONFIG_HOME=$TMPDIR/config XDG_DATA_HOME=$TMPDIR/data
          export XDG_STATE_HOME=$TMPDIR/state XDG_CACHE_HOME=$TMPDIR/cache
          mkdir -p "$HOME"
          ${lib.getExe result.packages.neovim} --headless -i NONE -c 'lua local ok, err = pcall(dofile, "${./tests/border.lua}"); if not ok then print(err); vim.cmd("cquit") end'
          touch "$out"
        '';
    };
    custom-popup-border = {
      moduleSystem = "bundles";
      uses = ["colorscheme"];
      protects = "custom 8-cell neovim.border reaches both cmdline_popup and cmdline_input";
      host.myconfig.ifEnabled.neovim.border = ["+" "-" "+" "|" "+" "-" "+" "|"];
      build = result:
        pkgs.runCommand "neovim-cmdline-custom-popup-border" {} ''
          export HOME=$TMPDIR/home XDG_CONFIG_HOME=$TMPDIR/config XDG_DATA_HOME=$TMPDIR/data
          export XDG_STATE_HOME=$TMPDIR/state XDG_CACHE_HOME=$TMPDIR/cache
          mkdir -p "$HOME"
          ${lib.getExe result.packages.neovim} --headless -i NONE -c 'lua local ok, err = pcall(dofile, "${./tests/border.lua}"); if not ok then print(err); vim.cmd("cquit") end'
          touch "$out"
        '';
    };
  };

  myconfig.ifEnabled.neovim.settings = {pkgs, ...}: {
    plugins.start = [pkgs.vimPlugins.noice-nvim];
    initLua = ''
      vim.g.grimoire_cmdline = ${lib.generators.toLua {} {inherit (myconfig.neovim) border;}}
    '';
    plugins.dev.grimoire-cmdline = {
      pure = ./config;
      impure = "~/grimoire/abstractions/modules/neovim/cmdline/config";
    };
  };
})
