{pkgs, ...}: let
  inherit (pkgs) lib;
  bunPins = import ../../lib/bun-pins.nix {inherit lib;};
  sampleJson = {
    dependencies = {
      "@scope/alpha" = "1.7.0";
      "other" = "2.0.0";
    };
    devDependencies = {
      "@scope/beta" = "1.7.0";
      "typescript" = "5.9.3";
    };
  };
  sampleLock = {
    "@scope/alpha@1.7.0" = null;
    "@scope/beta@1.7.0" = null;
    "other@2.0.0" = null;
    "typescript@5.9.3" = null;
  };
  nuSource = lib.fileset.toSource {
    root = ../..;
    fileset = lib.fileset.unions [./test.nu ../../scripts/bun.nu];
  };
in {
  cases = {
    matching-manifest-and-lock-pass = {
      protects = "a manifest whose dependencies and bun.nix match every declared exact and prefix pin produces no error";
      expr = bunPins.errorsFor {
        relative = "mod/package.json";
        packageJson = sampleJson;
        bunNix = sampleLock;
        pins = {
          "@scope/*" = "1.7.0";
          typescript = "5.9.3";
        };
      };
      expected = [];
    };
    drifted-package-json-version-fails = {
      protects = "a dependency in package.json whose version differs from its Nix pin is rejected with a message pointing to just bun align";
      expr = let
        errors = bunPins.errorsFor {
          relative = "mod/package.json";
          packageJson = sampleJson;
          bunNix = {
            "@scope/alpha@1.8.0" = null;
            "@scope/beta@1.8.0" = null;
            "other@2.0.0" = null;
            "typescript@5.9.3" = null;
          };
          pins."@scope/*" = "1.8.0";
        };
      in
        builtins.length errors == 2 && lib.all (lib.hasInfix "just bun align") errors;
      expected = true;
    };
    stale-bun-nix-fails = {
      protects = "a manifest edited to the pinned version without regenerating bun.lock and bun.nix is rejected";
      expr = bunPins.errorsFor {
        relative = "mod/package.json";
        packageJson = sampleJson;
        bunNix = {"@scope/alpha@1.7.0" = null;};
        pins."@scope/*" = "1.7.0";
      };
      expected = ["mod/package.json: bun.nix does not lock @scope/beta@1.7.0; run just bun align"];
    };
    unmatched-pattern-fails = {
      protects = "a pin pattern matching no dependency in package.json is rejected rather than silently succeeding";
      expr = bunPins.errorsFor {
        relative = "mod/package.json";
        packageJson = sampleJson;
        bunNix = sampleLock;
        pins."@missing/*" = "1.0.0";
      };
      expected = ["mod/package.json: pin pattern '@missing/*' matches no dependency in package.json"];
    };
    duplicate-manifest-declarations-fail = {
      protects = "declaring two bun.manifests entries for the same package.json fails evaluation";
      expr =
        builtins.deepSeq (bunPins.normalize {
          root = "/repo";
          manifests = {
            first = {
              manifest = "/repo/mod/package.json";
              pins.a = "1.0.0";
            };
            second = {
              manifest = "/repo/mod/package.json";
              pins.b = "1.0.0";
            };
          };
        })
        true;
      fails = true;
    };
    nushell-rewrites-matching-pins-only = {
      protects = "just bun align rewrites only dependencies matching declared pins, preserves unrelated entries, and rejects unmatched patterns";
      build = pkgs.runCommand "bun-pins-nu" {nativeBuildInputs = [pkgs.nushell];} ''
        nu --no-config-file ${nuSource}/tests/bun-pins/test.nu
        touch "$out"
      '';
    };
  };
}
