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
  name = "claude-code";
  tests.fixture = ["agents" "exclusive" "mcp" "skills"];
  meta.description = "Provide and configure Claude Code.";

  options = with delib; {
    enable = boolOption true;
    unattended = boolOption false "Run every tool call without permission prompts or the Bash sandbox, and disable auto mode.";
    mcpServers = listOfOption lib.types.str [] "Names of registered MCP servers the Claude wrapper passes; an empty selection leaves the original package unchanged.";
  };

  hjem.always = {pkgs, ...}: {
    options.claude-code.settings = lib.mkOption {
      inherit (pkgs.formats.json {}) type;
      default = {};
      description = "Settings written to the user's Claude Code settings file.";
    };
  };

  hjem.ifEnabled = {
    config,
    pkgs,
    ...
  }: let
    resolved = config.mcp.selected.claude-code;
    mcpConfig = pkgs.writeText "claude-mcp.json" (builtins.toJSON {
      mcpServers = lib.mapAttrs (_: spec: {inherit (spec) command args env;}) resolved;
    });
    wrapper = pkgs.writeShellScriptBin "claude" ''
      exec ${lib.getExe myconfig.agents.packages.claude-code} --mcp-config=${mcpConfig} "$@"
    '';
    bsdSed = pkgs.linkFarm "agent-bsd-sed" {"bin/sed" = lib.getExe' pkgs.darwin.text_cmds "sed";};
    runtimePath = lib.makeBinPath ([pkgs.python3] ++ lib.optional pkgs.stdenv.hostPlatform.isDarwin bsdSed);
    # Claude Code sources $CLAUDE_ENV_FILE before each Bash tool command, after the shell profile,
    # so these tools precede any inherited PATH.
    runtimeTools = pkgs.writeShellScript "claude-code-runtime-tools" ''
      [ -n "''${CLAUDE_ENV_FILE:-}" ] || exit 0
      printf 'export PATH=%s:"$PATH"\n' ${lib.escapeShellArg runtimePath} >> "$CLAUDE_ENV_FILE"
    '';
  in {
    packages =
      if resolved == {}
      then [myconfig.agents.packages.claude-code]
      else [wrapper];
    mcp.selections.claude-code = cfg.mcpServers;
    skillDirs = [".claude/skills"];

    claude-code.settings =
      {
        "$schema" = "https://json.schemastore.org/claude-code-settings.json";
        model = "claude-opus-5-5";
        effortLevel = "high";
        autoMemoryEnabled = false;
        includeGitInstructions = false;
        attribution = {
          commit = "";
          pr = "";
        };
        tui = "fullscreen";
        disableClaudeAiConnectors = true;
        syncClaudeAiSkills = false;
        syncClaudeAiPlugins = false;
        disableWorkflows = true;
        enableArtifact = false;
        disableAgentView = true;
        disableRemoteControl = true;
        skillOverrides = {
          simplify = "user-invocable-only";
          debug = "user-invocable-only";
          rex = "user-invocable-only";
          batch = "off";
          claude-api = "off";
          claude-approvals = "off";
          code-review = "off";
          dataviz = "off";
          doctor = "off";
          eval-builder = "off";
          fewer-permission-prompts = "off";
          run = "off";
          run-skill-generator = "off";
          update-config = "off";
          verify = "off";
        };
        enabledPlugins = {
          "cc-plugin-buddy@builtin" = false;
          "cc-plugin-diff@builtin" = false;
          "cc-plugin-easel@builtin" = false;
          "cc-plugin-example-prompts@builtin" = false;
          "cc-plugin-keep-awake@builtin" = false;
          "cc-plugin-plugin-authoring@builtin" = false;
          "cc-plugin-promos@builtin" = false;
          "cc-plugin-telemetry@builtin" = false;
          "cc-plugin-tips@builtin" = false;
        };
        permissions.defaultMode =
          if cfg.unattended
          then "bypassPermissions"
          else "auto";
        sandbox = {
          enabled = !cfg.unattended;
          autoAllowBashIfSandboxed = true;
          # nix keeps its evaluation and fetcher caches here as SQLite databases, and treefmt, run
          # by `nix fmt` and commit hooks, keeps its cache beside them.
          filesystem.allowWrite = ["~/.cache/nix" "~/.cache/treefmt"];
          network = {
            # nix commands talk to the daemon instead of opening the store themselves.
            allowUnixSockets = ["/nix/var/nix/daemon-socket/socket"];
            allowLocalBinding = true;
          };
        };
        hooks.SessionStart = [
          {
            hooks = [
              {
                type = "command";
                command = "${runtimeTools}";
              }
            ];
          }
        ];
        env = {
          DISABLE_UPDATES = "1";
          DISABLE_INSTALLATION_CHECKS = "1";
          CLAUDE_CODE_EXPERIMENTAL_CODE_MODE = "1";
          CLAUDE_CODE_DISABLE_CRON = "1";
          CLAUDE_CODE_DISABLE_SHIP = "1";
          CLAUDE_CODE_ENABLE_CFC = "0";
          CLAUDE_CODE_DISABLE_EXPLORE_PLAN_AGENTS = "1";
          CLAUDE_CODE_DISABLE_AGENT_PROGRESS_SUMMARIES = "1";
          CLAUDE_CODE_DISABLE_FEEDBACK_SURVEY = "1";
          CLAUDE_CODE_DISABLE_OFFICIAL_MARKETPLACE_AUTOINSTALL = "1";
          CLAUDE_CODE_SUBAGENT_EFFORT = "medium";
        };
      }
      // lib.optionalAttrs cfg.unattended {
        disableAutoMode = "disable";
        # Otherwise the first bypassPermissions session waits for confirmation.
        skipDangerousModePermissionPrompt = true;
      };

    files.".claude/settings.json" = {
      exclusive = true;
      generator = lib.generators.toJSON {};
      value = config.claude-code.settings;
    };

    files.".claude/keybindings.json" = {
      exclusive = true;
      generator = lib.generators.toJSON {};
      value = {
        "$schema" = "https://www.schemastore.org/claude-code-keybindings.json";
        bindings = [
          {
            context = "Chat";
            bindings = {
              "ctrl+j" = null;
              "ctrl+l" = null;
            };
          }
        ];
      };
    };
  };
})
