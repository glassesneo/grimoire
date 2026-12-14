{
  system ? builtins.currentSystem,
  inputs ? import ./.tack,
}: let
  pkgs = inputs.nixpkgs.legacyPackages.${system};
  zig = inputs.zig-flake.packages.${system}.default;
  treefmt = import ./treefmt.nix {
    inherit pkgs zig;
    inherit (inputs) treefmt-nix;
  };
in
  pkgs.mkShellNoCC {
    packages = [
      zig
      zig.zls
      pkgs.lldb
      treefmt.config.build.wrapper
    ];
  }
