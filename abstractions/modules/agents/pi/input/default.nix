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
      name = "pi-input";
      src = ./src;
      checkCommand = ''
        export HOME=$TMPDIR/home PI_CODING_AGENT_DIR=$TMPDIR/agent PI_OFFLINE=1 PI_TELEMETRY=0
        mkdir -p "$HOME" "$PI_CODING_AGENT_DIR"
        ${pi} --offline --no-session --no-skills --no-context-files --no-prompt-templates --no-themes -e src/policy.test.ts --help > contracts.log 2>&1
        cat contracts.log
        grep -q '^pi-input behavior contracts passed$' contracts.log
      '';
    };
in {
  name = "pi.input";
  meta.description = "Provide Pi's command palette and stop confirmation.";

  options.enable = delib.boolOption true;

  myconfig.ifEnabled = {pkgs, ...}: {
    pi.extensions = ["${checkedSrc pkgs}/index.ts"];
  };
})
