{
  delib,
  inputs,
  lib,
  mylib,
  ...
}:
delib.module ({myconfig, ...}: let
  mkPackage = pkgs:
    import ./package.nix {
      inherit pkgs lib mylib;
      bun2nix = inputs.bun2nix.packages.${pkgs.stdenv.hostPlatform.system}.default;
      pi = myconfig.agents.packages.pi;
      sdkTypes = myconfig.pi.sdkTypes;
    };
in {
  name = "ai-mop";
  meta.description = "Provide an isolated Pi workbench for trying INIAD AI MOP models and tool calls.";

  options = {
    enable = delib.boolOption false;
    providerSources = delib.readOnly (lib.mkOption {
      type = lib.types.path;
      default = lib.fileset.toSource {
        root = ./src;
        fileset = ./src/providers.ts;
      };
      defaultText = lib.literalExpression "./src/providers.ts";
      description = "Directory holding `providers.ts`, which defines AI MOP's routes as pi-ai providers for agents built on pi-ai, which supply the `@earendil-works/pi-ai` it imports.";
    });
  };

  constraints.ifEnabled = [
    {
      assertion = myconfig.secrets.enable;
      message = "ai-mop.enable = true requires secrets.enable = true to decrypt ai-mop-api-key";
    }
  ];

  myconfig.ifEnabled.secrets.required = ["ai-mop-api-key"];

  hjem.always = {config, ...}: let
    inherit (config.secrets) paths;
  in
    lib.mkIf (paths ? ai-mop-api-key) {
      environment.sessionVariables.AI_MOP_API_KEY_FILE = paths.ai-mop-api-key;
    };

  hjem.ifEnabled = {pkgs, ...}: {
    packages = [(mkPackage pkgs)];
  };

  bundles.always = {pkgs, ...}: {
    ai-mop = {
      package = mkPackage pkgs;
      publish = true;
    };
  };
})
