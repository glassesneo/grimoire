{
  delib,
  lib,
  ...
}:
delib.module ({myconfig, ...}: {
  name = "rex.server";
  tests.fixture = ["rex"];
  meta.description = "Reload a running Rex server's configuration on switch without restarting active sessions.";

  options.enable = delib.boolOption true;

  hjem.ifEnabled = {pkgs, ...}: let
    cli = "${myconfig.rex.package}/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex";
    # Running Rex servers stay detached and are never restarted by switch so
    # active sessions and remote connections survive package updates.
    apply = pkgs.writeShellScript "rex-server-apply" ''
      status=0
      output=$(${lib.escapeShellArg cli} --autostart=false config reload 2>&1) || status=$?
      case $status in
        0 | 4) ;;
        1) printf 'warning: Rex keeps its previous configuration; init.lua has errors:\n%s\n' "$output" >&2 ;;
        *) printf 'warning: Rex did not reload init.lua (exit %s):\n%s\n' "$status" "$output" >&2 ;;
      esac
    '';
  in {
    applySteps.rex-server.package = pkgs.linkFarm "hjem-rex-server" {"bin/apply" = apply;};
  };
})
