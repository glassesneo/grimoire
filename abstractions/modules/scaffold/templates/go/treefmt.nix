{
  pkgs,
  treefmt-nix,
}:
treefmt-nix.lib.evalModule pkgs {
  projectRootFile = "shell.nix";
  settings.global.excludes = [".tack/default.nix"];
  programs = {
    alejandra.enable = true;
    deadnix.enable = true;
    statix = {
      enable = true;
      disabled-lints = ["repeated_keys"];
    };
    goimports.enable = true;
    gofumpt.enable = true;
  };
  settings.formatter = {
    statix.priority = 1;
    deadnix.priority = 2;
    alejandra.priority = 3;
    goimports.priority = 1;
    gofumpt.priority = 2;
  };
}
