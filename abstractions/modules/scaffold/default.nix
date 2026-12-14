{
  delib,
  inputs,
  lib,
  ...
}:
delib.module (_: let
  mkPackage = pkgs:
    import ./package.nix {
      inherit pkgs lib;
      tack = inputs.tack.packages.${pkgs.stdenv.hostPlatform.system}.default;
      nixpkgsMeta = inputs._meta.nixpkgs;
      treefmtMeta = inputs._meta.treefmt-nix;
    };
in {
  name = "scaffold";
  meta.description = "Provide the scaffold CLI for initializing Nix development environments from project templates.";

  options.enable = delib.boolOption true;

  hjem.ifEnabled = {pkgs, ...}: {
    packages = [(mkPackage pkgs)];
  };

  bundles.always = {pkgs, ...}: {
    scaffold = {
      package = mkPackage pkgs;
      publish = true;
    };
  };
})
