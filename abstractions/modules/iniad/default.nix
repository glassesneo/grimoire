{
  delib,
  lib,
  ...
}:
delib.module ({
  cfg,
  myconfig,
  ...
}: {
  name = "iniad";
  meta.description = "Provide the INIAD Edu-IoT CLI for personal locker, room sensors, and IC card management.";

  options = {pkgs, ...}:
    with delib; {
      enable = boolOption false;
      package = packageOption (pkgs.callPackage ./cli/package.nix {});
    };

  constraints.ifEnabled = [
    {
      assertion = myconfig.secrets.enable;
      message = "iniad.enable = true requires secrets.enable = true to decrypt iniad-id and iniad-password";
    }
  ];

  myconfig.ifEnabled.secrets.required = ["iniad-id" "iniad-password"];

  hjem.always.options.iniad.executable = lib.mkOption {
    type = lib.types.str;
    internal = true;
    readOnly = true;
    description = "Configured `iniad` executable wired to the user's decrypted credentials.";
  };

  hjem.ifEnabled = {
    config,
    pkgs,
    ...
  }: let
    inherit (config.secrets) paths;
    wrapper = pkgs.writeShellScript "iniad" ''
      : "''${INIAD_ID_FILE:=${lib.escapeShellArg paths.iniad-id}}"
      : "''${INIAD_PASSWORD_FILE:=${lib.escapeShellArg paths.iniad-password}}"
      : "''${SSL_CERT_FILE:=${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt}"
      export INIAD_ID_FILE INIAD_PASSWORD_FILE SSL_CERT_FILE
      exec ${lib.getExe cfg.package} "$@"
    '';
    configured = pkgs.runCommand "iniad-configured" {} ''
      mkdir -p "$out/bin"
      ln -s ${wrapper} "$out/bin/iniad"
      if [ -d ${cfg.package}/share ]; then
        ln -s ${cfg.package}/share "$out/share"
      fi
    '';
  in {
    packages = [configured];
    iniad.executable = "${configured}/bin/iniad";
  };

  bundles.always = {
    iniad = {
      inherit (cfg) package;
      publish = true;
    };
  };
})
