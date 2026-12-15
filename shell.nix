# The development shell. It reads only the pinned inputs, not the composition,
# so its tools stay available while an abstraction fails to evaluate.
{
  system ? builtins.currentSystem,
  inputs ? import ./.tack,
}: let
  pkgs = inputs.nixpkgs.legacyPackages.${system};
  treefmt = import ./treefmt.nix {
    inherit pkgs;
    inherit (inputs) treefmt-nix;
  };
  commitHooks = import ./scripts/git-hooks.nix {
    inherit pkgs system;
    inherit (inputs) git-hooks;
    formatter = treefmt.config.build.wrapper;
  };
in
  pkgs.mkShellNoCC {
    packages = [
      pkgs.just
      pkgs.nix-fast-build
      inputs.tack.packages.${system}.default
      pkgs.alejandra
      pkgs.deadnix
      pkgs.statix
      pkgs.nushell
      pkgs.bun
      pkgs.oxfmt
      pkgs.oxlint
      pkgs.tsgolint
      pkgs.vtsls
      inputs.bun2nix.packages.${system}.default
      pkgs.emmylua-ls
      pkgs.emmylua-check
      pkgs.emmylua-formatter
      pkgs.crystal
      pkgs.crystalline
      pkgs.go
      pkgs.gopls
      pkgs.clang-tools
      inputs.hjem.packages.${system}.hjem
    ];
    inherit (commitHooks) shellHook;
  }
