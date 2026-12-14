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
      treefmt.config.build.wrapper
    ];
  }
