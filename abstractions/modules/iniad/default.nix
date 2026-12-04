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
  tests.fixture = ["nix-secrets" "secrets"];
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
    description = "Configured `iniad` executable wired to the user's nix-secrets credentials.";
  };

  hjem.ifEnabled = {
    config,
    pkgs,
    ...
  }: let
    inherit (config.security.nix-secrets) secrets;
    wrapper = pkgs.writeShellScript "iniad" ''
      : "''${INIAD_ID_FILE:=${lib.escapeShellArg secrets.iniad-id.path}}"
      : "''${INIAD_PASSWORD_FILE:=${lib.escapeShellArg secrets.iniad-password.path}}"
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

  tests.cases = {pkgs, ...}: {
    requires-secrets = {
      protects = "enabling iniad without secrets fails the constraint naming the required credentials";
      host.myconfig.ifEnabled = {
        iniad.enable = true;
        secrets.enable = false;
      };
      fails = "iniad.enable = true requires secrets.enable = true";
    };
    cli-and-secret-wiring = {
      protects = "the CLI passes its spec suite, ships Zsh completions, and reads nix-secrets credential paths by default while honoring caller overrides";
      host.myconfig.ifEnabled.iniad.enable = true;
      build = result: let
        exe = result.options.iniad.executable.value;
        pkg = lib.findFirst (p: lib.getName p == "iniad-configured") (throw "missing iniad-configured in packages") result.options.packages.value;
        idPath = result.options.security.nix-secrets.secrets.value.iniad-id.path;
      in
        pkgs.runCommand "iniad-cli-and-wiring" {} ''
          test -r "${pkg}/share/zsh/site-functions/_iniad"

          status=0
          err=$("${exe}" locker status 2>&1 >/dev/null) || status=$?
          test "$status" -eq 1
          case "$err" in
            *"${idPath}"*) ;;
            *) echo "expected wrapper to default INIAD_ID_FILE to ${idPath}, got: $err" >&2; exit 1 ;;
          esac

          override="$TMPDIR/override-id"
          status=0
          err=$(INIAD_ID_FILE="$override" "${exe}" locker status 2>&1 >/dev/null) || status=$?
          test "$status" -eq 1
          case "$err" in
            *"$override"*) ;;
            *) echo "expected explicit INIAD_ID_FILE override to take precedence, got: $err" >&2; exit 1 ;;
          esac

          touch "$out"
        '';
    };
  };
})
