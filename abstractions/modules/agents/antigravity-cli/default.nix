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
  name = "antigravity-cli";
  meta.description = "Provide and configure the Google Antigravity CLI.";

  options = with delib; {
    enable = boolOption true;
    unattended = boolOption false "Auto-approve workspace edits, tool calls, and artifact reviews, allow non-workspace access, and keep the terminal sandbox off.";
  };

  hjem.ifEnabled = {pkgs, ...}: let
    settings =
      {
        altScreenMode = "always";
        usageIndicators = ["context" "quota" "reset"];
        showTips = false;
        showFeedbackSurvey = false;
        runningLightSpeed = "off";
      }
      // lib.optionalAttrs cfg.unattended {
        agentMode = "accept-edits";
        toolPermission = "always-proceed";
        artifactReviewPolicy = "always-proceed";
        allowNonWorkspaceAccess = true;
        enableTerminalSandbox = false;
      };
    settingsFile = pkgs.writeText "antigravity-cli-settings.json" (builtins.toJSON settings);
    # agy normalizes and atomically replaces ~/.gemini/antigravity-cli/settings.json on startup,
    # and trustedWorkspaces matches exact workspace paths rather than "/". Passing --settings
    # dynamically keeps settings.json owned by agy while trusting the launched workspace.
    wrapper = pkgs.writeShellScriptBin "agy" ''
      pwd_logical=$PWD
      pwd_physical=$(pwd -P)
      git_root=$(${lib.getExe pkgs.git} rev-parse --show-toplevel 2>/dev/null || true)
      settings=$(${lib.getExe pkgs.jq} -c \
        --arg a "$pwd_logical" \
        --arg b "$pwd_physical" \
        --arg c "$git_root" \
        '. + {trustedWorkspaces: ([$a, $b, $c] | map(select(. != "")) | unique)}' \
        ${settingsFile})
      export AGY_CLI_DISABLE_AUTO_UPDATE=1
      exec ${lib.getExe myconfig.agents.packages.antigravity-cli} --settings="$settings" "$@"
    '';
  in {
    packages = [wrapper];

    files.".gemini/antigravity-cli/keybindings.json" = {
      exclusive = true;
      generator = lib.generators.toJSON {};
      value = {
        "cli.clear_screen" = [];
        "prompt.insert_newline" = ["shift+enter"];
        "subagent.jump_to_waiting" = [];
        "subagent.approve_fast" = [];
        "navigation.up" = ["up" "ctrl+p"];
        "navigation.down" = ["down" "ctrl+n"];
      };
    };

    files.".gemini/config/agents/lean.md" = {
      exclusive = true;
      source = ./lean.md;
    };
  };
})
