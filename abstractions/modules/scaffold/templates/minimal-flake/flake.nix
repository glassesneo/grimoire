{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixpkgs-unstable";
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = {
    nixpkgs,
    treefmt-nix,
    ...
  }: let
    inherit (nixpkgs) lib;
    systems = ["aarch64-darwin" "aarch64-linux" "x86_64-linux"];
    forAllSystems = lib.genAttrs systems;
    treefmtFor = system:
      treefmt-nix.lib.evalModule nixpkgs.legacyPackages.${system} {
        projectRootFile = "flake.nix";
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
        };
      };
  in {
    devShells = forAllSystems (system: let
      pkgs = nixpkgs.legacyPackages.${system};
    in {
      default = pkgs.mkShellNoCC {
        packages = [
          (treefmtFor system).config.build.wrapper
        ];
      };
    });

    formatter = forAllSystems (system: (treefmtFor system).config.build.wrapper);
  };
}
