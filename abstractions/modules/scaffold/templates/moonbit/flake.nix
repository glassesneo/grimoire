{
  outputs = args: let
    inputs = (import ./.tack) {
      overrides = args.tackOverrides or {};
    };
    inherit (inputs) nixpkgs treefmt-nix moonbit-overlay;
    inherit (nixpkgs) lib;
    systems = ["aarch64-darwin" "x86_64-linux"];
    forAllSystems = lib.genAttrs systems;
  in {
    formatter = forAllSystems (system:
      (import ./treefmt.nix {
        pkgs = nixpkgs.legacyPackages.${system};
        moonbit = moonbit-overlay.packages.${system}.default;
        inherit treefmt-nix;
      }).config.build.wrapper);
  };
}
