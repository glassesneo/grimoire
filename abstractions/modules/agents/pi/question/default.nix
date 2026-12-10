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
      name = "pi-question";
      src = ./src;
      checkCommand = ''
        export HOME=$TMPDIR/home PI_CODING_AGENT_DIR=$TMPDIR/agent PI_OFFLINE=1 PI_TELEMETRY=0
        mkdir -p "$HOME" "$PI_CODING_AGENT_DIR"
        ${pi} --offline --no-session --no-skills --no-context-files --no-prompt-templates --no-themes -e src/render.test.ts --help | grep -Fx 'question history contract verified'
        ${pi} --offline --no-session --no-skills --no-context-files --no-prompt-templates --no-themes -e src/decision.test.ts --help | grep -Fx 'question decision contract verified'
        ${pi} --offline --no-session --no-skills --no-context-files --no-prompt-templates --no-themes -e src/extension.ts --help
      '';
    };
in {
  name = "pi.question";
  meta.description = "Ask the user for decisions through Pi's question tool.";

  options.enable = delib.boolOption true;

  myconfig.ifEnabled = {pkgs, ...}: {
    pi.extensions = ["${checkedSrc pkgs}/extension.ts"];
  };
})
