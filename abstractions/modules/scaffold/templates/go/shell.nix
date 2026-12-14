{
  system ? builtins.currentSystem,
  inputs ? import ./.tack,
}: let
  pkgs = inputs.nixpkgs.legacyPackages.${system};
  treefmt = import ./treefmt.nix {
    inherit pkgs;
    inherit (inputs) treefmt-nix;
  };
in
  pkgs.mkShellNoCC {
    packages = [
      pkgs.go
      pkgs.gopls
      pkgs.delve
      pkgs.golangci-lint
      treefmt.config.build.wrapper
    ];
  }
