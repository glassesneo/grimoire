{delib, ...}:
delib.module ({myconfig, ...}: let
  inherit (myconfig.roles.colorscheme.resolved) palette;
in {
  name = "glide.colorscheme";
  tests.fixture = ["glide" "roles.colorscheme"];
  meta = {
    description = "Give Glide's command line, mode indicator and hints the colors of the held color scheme's palette.";
    follows = ["colorscheme"];
  };

  options.enable = delib.boolOption true;

  myconfig.ifEnabled.glide = {
    settings.yank_highlight = palette.ansi.yellow;
    # Glide redefines these for the dark appearance, which a plain declaration would lose to.
    styles = ''
      :root {
        --glide-cmdl-bg: ${palette.background} !important;
        --glide-cmdl-fg: ${palette.foreground} !important;
        --glide-cmplt-bg: ${palette.background} !important;
        --glide-cmplt-fg: ${palette.foreground} !important;
        --glide-header-first-bg: ${palette.ansi.black} !important;
        --glide-header-second-bg: ${palette.ansi.black} !important;
        --glide-header-third-bg: ${palette.ansi.black} !important;
        --glide-url-fg: ${palette.ansi.blue} !important;
        --glide-mode-normal: ${palette.ansi.blue} !important;
        --glide-mode-insert: ${palette.ansi.green} !important;
        --glide-mode-visual: ${palette.ansi.magenta} !important;
        --glide-mode-command: ${palette.ansi.red} !important;
        --glide-mode-op-pending: ${palette.ansi.cyan} !important;
        --glide-mode-ignore: ${palette.ansi.brightBlack} !important;
        --glide-mode-hint: ${palette.ansi.yellow} !important;
        --glide-hintspan-bg: ${palette.ansi.yellow} !important;
        --glide-hintspan-fg: ${palette.background} !important;
        --glide-hint-active-bg: ${palette.ansi.cyan} !important;
        --glide-hint-active-fg: ${palette.background} !important;
      }
    '';
  };
})
