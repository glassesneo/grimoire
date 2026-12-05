{delib, ...}:
delib.module {
  name = "neovim.image";
  tests.fixture = ["neovim"];
  meta.description = "Render images with Snacks and paste or drop images into buffers with img-clip.";

  options.enable = delib.boolOption true;

  myconfig.ifEnabled.neovim = {
    snacks.image.enabled = true;
    settings = {pkgs, ...}: {
      plugins.start = [pkgs.vimPlugins.img-clip-nvim];
      extraBinPath = [pkgs.imagemagick pkgs.pngpaste];
      plugins.dev.grimoire-image = {
        pure = ./config;
        impure = "~/grimoire/abstractions/modules/neovim/image/config";
      };
    };
  };
}
