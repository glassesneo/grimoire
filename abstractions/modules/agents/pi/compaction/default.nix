{
  delib,
  inputs,
  lib,
  mylib,
  ...
}:
delib.module ({myconfig, ...}: let
  checkedSrc = pkgs: let
    nodeModules = mylib.typescript.nodeModules {
      bun2nix = inputs.bun2nix.packages.${pkgs.stdenv.hostPlatform.system}.default;
      name = "pi-sdk";
      types = myconfig.pi.sdkTypes;
    };
    pi = lib.getExe myconfig.agents.packages.pi;
  in
    mylib.typescript.checkedSource {
      inherit pkgs nodeModules;
      name = "pi-compaction";
      src = ./src;
      checkCommand = ''
        export HOME=$TMPDIR/home PI_CODING_AGENT_DIR=$TMPDIR/agent PI_OFFLINE=1 PI_TELEMETRY=0
        export PI_COMPACTION_TEST_OK=$TMPDIR/contracts-passed
        mkdir -p "$HOME" "$PI_CODING_AGENT_DIR"
        ${pi} --offline --no-session --no-skills --no-context-files --no-prompt-templates --no-themes -e src/boundary.test.ts --help
        test -f "$PI_COMPACTION_TEST_OK"
      '';
    };
in {
  name = "pi.compaction";
  meta.description = "Compact Pi conversations through the public Responses API.";

  options.enable = delib.boolOption true;

  myconfig.ifEnabled = {pkgs, ...}: {
    pi.extensions = ["${checkedSrc pkgs}/index.ts"];
  };
})
