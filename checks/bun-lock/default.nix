{
  inputs,
  pkgs,
  system,
  bunManifestsRaw,
}: let
  inherit (pkgs) lib;
  root = ../..;
  locks = lib.fileset.toList (lib.fileset.fileFilter (file: file.name == "bun.lock") root);
  bunPins = import ../../lib/bun-pins.nix {inherit lib;};
  pinErrors = bunPins.errors {
    inherit root;
    manifests = bunManifestsRaw;
  };
in {
  protects = "every Bun manifest with Nix-pinned versions matches those versions in package.json and bun.nix, and every committed bun.nix is what `just bun` writes from the bun.lock beside it";
  check =
    pkgs.runCommandLocal "bun-lock-current" {
      nativeBuildInputs = [inputs.bun2nix.packages.${system}.default];
    } ''
      ${lib.optionalString (pinErrors != []) ''
        printf '%s\n' ${lib.escapeShellArgs pinErrors} >&2
        exit 1
      ''}
      ${lib.concatMapStrings (lock: ''
          bun2nix --lock-file ${lock} --output-file expected.nix
          diff -u ${dirOf lock + "/bun.nix"} expected.nix || {
            echo "${lib.removePrefix "${toString root}/" (toString (dirOf lock))}/bun.nix is not what bun2nix writes from its bun.lock; run just bun sync on its package.json" >&2
            exit 1
          }
        '')
        locks}
      touch "$out"
    '';
}
