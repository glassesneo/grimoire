{
  outputs = args: let
    inputs = (import ./.tack) {
      overrides = args.tackOverrides or {};
    };
    inherit (inputs) nixpkgs treefmt-nix zig-flake;
    inherit (nixpkgs) lib;
    systems = ["aarch64-darwin" "aarch64-linux" "x86_64-linux"];
    forAllSystems = lib.genAttrs systems;
  in {
    formatter = forAllSystems (system:
      (import ./treefmt.nix {
        pkgs = nixpkgs.legacyPackages.${system};
        zig = zig-flake.packages.${system}.default;
        inherit treefmt-nix;
      }).config.build.wrapper);
  };
}
