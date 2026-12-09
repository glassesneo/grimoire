{
  flake,
  homeDirectory,
  username,
}: let
  system = "aarch64-darwin";
  inputs = import ../.tack {};
  probe = import ../abstractions/modules/secrets/probe.nix;
  configuration = flake.lib.compose [
    ../abstractions/modules/app-identity/default.nix
    ../abstractions/modules/exclusive/default.nix
    ../abstractions/modules/roles/login-shell/default.nix
    ../abstractions/modules/services/default.nix
    ../abstractions/modules/shell/zsh/default.nix
    ../abstractions/modules/shell/zsh/interactive/default.nix
    ../abstractions/modules/shell/zsh/interactive/zabrze/default.nix
    ../abstractions/modules/ssh/default.nix
    ../abstractions/modules/secrets/default.nix
    ({delib, ...}:
      delib.host {
        name = "smoke";
        inherit system;
        user = {
          name = username;
          inherit homeDirectory;
        };
        hjem.always = probe.module homeDirectory;
      })
  ];
in
  probe.farm inputs.nixpkgs.legacyPackages.${system} (configuration.genSystem {
    moduleSystem = "hjem";
    host = "smoke";
    extraArgs = {inherit system username homeDirectory;};
  })
