{
  delib,
  inputs,
  lib,
  mylib,
  ...
}:
delib.module ({myconfig, ...}: let
  keys = {
    parallel = "parallel-api-key";
    brave = "brave-api-key";
    braveFree = "brave-free-api-key";
    exa = "exa-api-key";
  };
  backend = keyFile: {
    schemaVersion = 2;
    providers = [
      {
        id = "parallel-search";
        kind = "parallel-search";
        endpoint = "https://api.parallel.ai/v1/search";
        apiKeyFile = keyFile keys.parallel;
      }
      {
        id = "brave-llm-context";
        kind = "brave-llm-context";
        endpoint = "https://api.search.brave.com/res/v1/llm/context";
        apiKeyFile = keyFile keys.brave;
      }
      {
        id = "brave-web-search";
        kind = "brave-web-search";
        endpoint = "https://api.search.brave.com/res/v1/web/search";
        apiKeyFile = keyFile keys.braveFree;
      }
      {
        id = "exa-search";
        kind = "exa-search";
        endpoint = "https://api.exa.ai/search";
        apiKeyFile = keyFile keys.exa;
      }
      {
        id = "parallel-extract";
        kind = "parallel-extract";
        endpoint = "https://api.parallel.ai/v1beta/extract";
        apiKeyFile = keyFile keys.parallel;
      }
      {
        id = "exa-contents";
        kind = "exa-contents";
        endpoint = "https://api.exa.ai/contents";
        apiKeyFile = keyFile keys.exa;
      }
    ];
    routing = {
      generalFamilies = {
        parallel = 5;
        brave = 1;
      };
      braveProviders = {
        "brave-llm-context" = 2;
        "brave-web-search" = 1;
      };
    };
    deadlinesMs = {
      search = 30000;
      fetch = 60000;
    };
    retry = {
      maxRetries = 1;
      defaultWaitMs = 1000;
    };
  };
in {
  name = "mcp.web";
  meta.description = "Provide the web retrieval MCP server and its backend configuration.";

  options.enable = delib.boolOption false;

  constraints.ifEnabled = [
    {
      assertion = myconfig.secrets.enable;
      message = "mcp.web.enable = true requires secrets.enable = true to decrypt its provider keys";
    }
  ];

  myconfig.ifEnabled.secrets.required = builtins.attrValues keys;

  hjem.ifEnabled = {
    config,
    pkgs,
    ...
  }: let
    nodeModules = mylib.typescript.nodeModules {
      bun2nix = inputs.bun2nix.packages.${pkgs.stdenv.hostPlatform.system}.default;
      name = "web-retrieval";
      types = ./types;
    };
    checkedSrc = mylib.typescript.checkedSource {
      inherit pkgs nodeModules;
      name = "web-retrieval";
      src = ./src;
      checkCommand = ''
        node --experimental-strip-types --test src/retrieval.test.ts src/server.test.ts
      '';
    };
  in {
    mcp.servers.web = {
      command = lib.getExe pkgs.nodejs;
      args = ["--experimental-strip-types" "${checkedSrc}/server.ts"];
      env.WEB_RETRIEVAL_CONFIG = "${config.directory}/.config/web-retrieval/backend.json";
    };
    files.".config/web-retrieval/backend.json" = {
      exclusive = true;
      generator = lib.generators.toJSON {};
      value = backend (name: config.secrets.paths.${name});
    };
  };
})
