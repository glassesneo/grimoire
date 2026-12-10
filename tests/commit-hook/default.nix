{
  pkgs,
  inputs,
  system,
}: let
  fakeTreefmt = pkgs.writeShellScriptBin "treefmt" ''
    exec ${pkgs.nushell}/bin/nu --no-config-file ${./fake-nix.nu} treefmt "$@"
  '';
  fakeNix = pkgs.writeShellScriptBin "nix" ''
    exec ${pkgs.nushell}/bin/nu --no-config-file ${./fake-nix.nu} "$@"
  '';
  fakeFastBuild = pkgs.writeShellScriptBin "nix-fast-build" ''
    exec ${pkgs.nushell}/bin/nu --no-config-file ${./fake-nix.nu} fast-build "$@"
  '';
  fakeGit = pkgs.writeShellScriptBin "git" ''
    if [ -n "''${FAIL_ARCHIVE:-}" ] && [ "$1" = archive ]; then
      for argument in "$@"; do
        case "$argument" in
          *.tar) printf '%s\n' "''${argument%.tar}" >> "$SNAPSHOTS" ;;
        esac
      done
      exit 1
    fi
    exec ${pkgs.git}/bin/git "$@"
  '';
  hooks = import ../../git-hooks.nix {
    pkgs =
      pkgs
      // {
        nix = fakeNix;
        nix-fast-build = fakeFastBuild;
        git = fakeGit;
      };
    formatter = fakeTreefmt;
    inherit (inputs) git-hooks;
    inherit system;
    src = ../..;
  };
in {
  protects = "the commit hook formats only staged files in an isolated snapshot, refuses fixes that would overwrite pending work, stages fixes, and the push gate builds every check of each sent tree and rejects missing or failing builds";
  check =
    pkgs.runCommandLocal "commit-hook" {
      nativeBuildInputs = [pkgs.git pkgs.nushell];
    } ''
      export HOME="$TMPDIR/home"
      mkdir -p "$HOME"
      nu --no-config-file ${./test.nu} ${hooks.directory}
      touch "$out"
    '';
}
