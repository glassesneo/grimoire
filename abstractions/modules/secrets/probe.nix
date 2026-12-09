{
  module = homeDirectory: {
    config,
    lib,
    pkgs,
    ...
  }: let
    cfg = config.security.nix-secrets;
  in {
    security.nix-secrets = {
      installPackage = false;
      checks.missingSecrets.enable = false;
      storage = lib.mkForce "${homeDirectory}/storage";
      identityPaths = lib.mkForce ["${homeDirectory}/key.txt"];
      baseDir = "${homeDirectory}/activated";
      generationsDir = "${homeDirectory}/generations";
      secrets.dummy = {};
    };
    serviceManager.label = "org.hjem.nix-secrets-probe";
    files = {
      "probe-manifest.json".source = cfg.manifest {};
      "probe-wiring.json".text = builtins.toJSON {
        command = cfg.activate.command false;
        script = config.secrets.activateScript.text;
        activateScript = toString config.secrets.activateScript;
        activateEntrypoint = "${config.xdg.config.directory}/nix-secrets/activate";
        cliPackage = toString cfg.package;
        activatePackage = toString cfg.activate.package;
        buildCommand = cfg.nixBuildCommand;
        stateDirectory = config.xdg.state.directory;
      };
      "secret-path".text = config.secrets.paths.dummy;
      "probe-activate".source = config.secrets.activateScript;
      "keygen".source = pkgs.writeShellScript "probe-keygen" ''
        exec ${cfg.package}/bin/nix-secrets keygen "$@"
      '';
      "age".source = "${pkgs.age}/bin/age";
    };
  };

  farm = pkgs: result: let
    wanted = [
      "probe-manifest.json"
      "probe-wiring.json"
      "secret-path"
      "probe-activate"
      "keygen"
      "age"
    ];
    selected =
      builtins.filter (file: builtins.elem (builtins.baseNameOf file.target) wanted)
      result.manifest.files;
  in
    pkgs.linkFarm "secrets-probe" (
      map (file: {
        name = builtins.baseNameOf file.target;
        path = file.source;
      })
      selected
      ++ [
        {
          name = "apply";
          path = result.apply;
        }
        {
          name = "services";
          path = result.apply.steps.services;
        }
      ]
    );
}
