{
  delib,
  lib,
  mylib,
  ...
}: let
  entry = lib.types.submodule {
    options = {
      manifest = lib.mkOption {
        type = lib.types.path;
        description = "Tracked `package.json` of the Bun project.";
      };
      pins = lib.mkOption {
        type = lib.types.attrsOf lib.types.nonEmptyStr;
        description = "Exact versions by package name or `<prefix>*` pattern that matching `dependencies` and `devDependencies` entries of `manifest` must have.";
      };
    };
  };
in
  delib.module {
    name = "bun";
    meta.description = "Declare Bun manifest dependency versions derived from Nix values.";

    options.manifests = mylib.accumulatingOption (lib.mkOption {
      type = lib.types.attrsOf entry;
      default = {};
      description = "Bun manifests whose dependency versions follow Nix values, by name.";
    });
  }
