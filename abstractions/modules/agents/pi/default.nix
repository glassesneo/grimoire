{
  delib,
  lib,
  mylib,
  ...
}:
delib.module ({
  cfg,
  myconfig,
  ...
}: let
  settings = {
    defaultProvider = "openai";
    defaultModel = "gpt-6.2-sol";
    defaultThinkingLevel = "medium";
    theme = "system";
    retry = {
      enabled = true;
      maxRetries = 3;
      baseDelayMs = 2000;
      provider = {
        maxRetries = 0;
        maxRetryDelayMs = 60000;
      };
    };
    compaction = {
      enabled = true;
      reserveTokens = 16384;
      keepRecentTokens = 20000;
    };
    defaultTools = ["+codemode"];
    codemode.mode = "only";
  };
  keybindings = {
    "tui.editor.deleteToLineEnd" = [];
    "tui.select.up" = ["up" "ctrl+p"];
    "tui.select.down" = ["down" "ctrl+n"];
    "tui.select.cancel" = ["escape" "ctrl+c"];
    "tui.editor.cursorUp" = ["up" "ctrl+p"];
    "tui.editor.cursorDown" = ["down" "ctrl+n"];
    "app.model.cycleForward" = [];
    "tui.input.newLine" = ["shift+enter"];
    "app.model.select" = [];
    "app.tree.filter.labeledOnly" = [];
  };
  build = pkgs: servers:
    import ./package.nix {
      inherit lib pkgs keybindings servers;
      pi = myconfig.agents.packages.pi;
      settings = settings // {inherit (cfg) extensions;};
    };
in {
  name = "pi";
  meta.description = "Configure Pi for Hjem and publish a standalone configured Pi.";

  options = with delib; {
    enable = boolOption true;
    extensions = mylib.accumulatingOption (listOfOption lib.types.str [] "Absolute paths of the extension entries Pi loads; the published bundle has only the modules' entries.");
    mcpServers = listOfOption lib.types.str [] "Names of registered MCP servers Pi starts through Hjem.";
    sdkTypes = readOnly (lib.mkOption {
      type = lib.types.path;
      default = ./types;
      defaultText = lib.literalExpression "./types";
      description = "Bun project whose SDK types match `agents.packages.pi`, for checking Pi features' TypeScript.";
    });
  };

  myconfig.always.bun.manifests.pi-types = {
    manifest = ./types/package.json;
    pins."@earendil-works/*" = myconfig.agents.packages.pi.version;
  };

  hjem.ifEnabled = {
    config,
    pkgs,
    ...
  }: let
    servers =
      lib.mapAttrs (_: spec: {
        inherit (spec) command args env;
        exposure = "direct";
      })
      config.mcp.selected.pi;
    files = (build pkgs servers).config;
  in {
    mcp.selections.pi = cfg.mcpServers;
    packages = [myconfig.agents.packages.pi];
    files = lib.genAttrs [".pi/agent/settings.json" ".pi/agent/keybindings.json" ".pi/agent/mcp.json"] (name: {
      exclusive = true;
      source = "${files}/${baseNameOf name}";
    });
  };

  bundles.ifEnabled = {pkgs, ...}: {
    pi = {
      inherit (build pkgs {}) package;
      publish = true;
    };
  };
})
