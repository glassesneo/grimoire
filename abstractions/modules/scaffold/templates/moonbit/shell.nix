{
  system ? builtins.currentSystem,
  inputs ? import ./.tack,
}: let
  pkgs = inputs.nixpkgs.legacyPackages.${system};
  moonbit = inputs.moonbit-overlay.packages.${system}.default;
  treefmt = import ./treefmt.nix {
    inherit pkgs moonbit;
    inherit (inputs) treefmt-nix;
  };
in
  pkgs.mkShellNoCC {
    packages = [
      moonbit
      treefmt.config.build.wrapper
    ];
  }
