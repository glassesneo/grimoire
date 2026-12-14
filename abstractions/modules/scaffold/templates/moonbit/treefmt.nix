{
  pkgs,
  treefmt-nix,
  moonbit,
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
  };
  settings.formatter = {
    statix.priority = 1;
    deadnix.priority = 2;
    alejandra.priority = 3;
    moonbit = {
      command = "${moonbit}/bin/moon";
      options = ["fmt"];
      includes = ["*.mbt" "*.mbt.md" "*.mbtx" "moon.pkg"];
    };
  };
}
