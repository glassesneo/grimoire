{
  delib,
  lib,
  ...
}:
delib.module ({myconfig, ...}: {
  name = "neovim.cmdline";
  meta.description = "Present Neovim command, search, and message UI with ui2 and a centered command-line popup.";
  options.enable = delib.boolOption true;
  tests.fixture = ["neovim"];

  tests.cases = {pkgs, ...}: {
    borderless-popup = {
      moduleSystem = "bundles";
      uses = ["colorscheme"];
      protects = "with default borderless neovim.border, the cmdline popup initializes with cmdheight 0 and no border";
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
      protects = "shadow neovim.border applies cleanly to the cmdline floating window";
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
      protects = "custom 8-cell neovim.border reaches tiny-cmdline as a valid floating-window border specification";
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
    plugins.start = [pkgs.vimPlugins.tiny-cmdline-nvim];
    initLua = ''
      vim.g.grimoire_cmdline = ${lib.generators.toLua {} {inherit (myconfig.neovim) border;}}
    '';
    plugins.dev.grimoire-cmdline = {
      pure = ./config;
      impure = "~/grimoire/abstractions/modules/neovim/cmdline/config";
    };
  };
})
