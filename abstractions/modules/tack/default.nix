{
  delib,
  inputs,
  ...
}:
delib.module {
  name = "tack";
  meta.description = "Provide tack for managing Nix pin dependencies.";

  options.enable = delib.boolOption true;

  hjem.ifEnabled = {pkgs, ...}: {
    packages = [inputs.tack.packages.${pkgs.stdenv.hostPlatform.system}.default];
  };

  bundles.always = {pkgs, ...}: {
    tack = {
      package = inputs.tack.packages.${pkgs.stdenv.hostPlatform.system}.default;
      publish = true;
    };
  };
}
