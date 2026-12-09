let
  listEncrypted = lib: dir:
    if builtins.pathExists dir
    then
      map (file: lib.removePrefix "${toString dir}/" (lib.removeSuffix ".enc" (toString file)))
      (lib.filter (file: lib.hasSuffix ".enc" (toString file)) (lib.filesystem.listFilesRecursive dir))
    else [];

  resolveSecrets = {
    lib,
    hostRecipients,
    adminHosts,
    selectedByHost,
    storedNames,
  }: let
    managedHosts = lib.sort lib.lessThan (
      builtins.filter (hostName: selectedByHost ? ${hostName}) (builtins.attrNames hostRecipients)
    );
    allSecretNames = lib.sort lib.lessThan (
      lib.unique (storedNames ++ lib.concatLists (map (hostName: selectedByHost.${hostName}) managedHosts))
    );
    recipientsOf = secretName:
      lib.unique (
        ["recovery"]
        ++ adminHosts
        ++ builtins.filter (hostName: builtins.elem secretName selectedByHost.${hostName}) managedHosts
      );
  in
    lib.genAttrs allSecretNames (secretName: {
      recipients = lib.mkForce (recipientsOf secretName);
    });

  isLocalCheckout = path:
    path
    != ""
    && builtins.substring 0 1 path == "/"
    && builtins.substring 0 (builtins.stringLength builtins.storeDir) path != builtins.storeDir;

  discoverStored = {
    lib,
    flakeRoot ? null,
    path ? "",
    storageSubpath ? "abstractions/modules/secrets/storage",
  }: let
    localStorageDir = "${path}/${storageSubpath}";
    hasLocalStorage = isLocalCheckout path && builtins.pathExists localStorageDir;
  in
    lib.unique (
      lib.optionals (flakeRoot != null) (listEncrypted lib (flakeRoot + "/${storageSubpath}"))
      ++ lib.optionals hasLocalStorage (listEncrypted lib (/. + localStorageDir))
    );

  build = {
    configuration,
    lib,
    pkgsFor,
    flakeRoot ? null,
    path ? "",
    system,
    user,
    homeDirectory,
    manifestArgs ? "{}",
    storageSubpath ? "abstractions/modules/secrets/storage",
    storedNames ? null,
  }: let
    localStorageDir = "${path}/${storageSubpath}";
    hasLocalStorage = isLocalCheckout path && builtins.pathExists localStorageDir;

    hosts = configuration.config.hosts;
    baseSecrets =
      (lib.evalModules {
        modules = [(configuration.genModule {moduleSystem = "myconfig";})];
        specialArgs.pkgs = pkgsFor system;
      }).config.myconfig.secrets;

    evalHostSecrets = hostName: let
      host = hosts.${hostName};
    in
      (lib.evalModules {
        modules = [
          (configuration.genModule {
            moduleSystem = "myconfig";
            host = hostName;
          })
        ];
        specialArgs.pkgs = pkgsFor host.system;
      }).config.myconfig.secrets;

    managedHosts = lib.sort lib.lessThan (
      builtins.filter (hostName: hosts ? ${hostName}) (builtins.attrNames baseSecrets.hostRecipients)
    );

    selectedByHost = lib.genAttrs managedHosts (hostName: let
      hostCfg = evalHostSecrets hostName;
    in
      if hostCfg.enable
      then lib.unique (hostCfg.names ++ hostCfg.required)
      else []);

    stored =
      if storedNames != null
      then storedNames
      else
        discoverStored {
          inherit lib flakeRoot path storageSubpath;
        };

    cliSecrets = resolveSecrets {
      inherit lib selectedByHost;
      inherit (baseSecrets) hostRecipients adminHosts;
      storedNames = stored;
    };

    cliConfiguration = configuration.extendModules {
      modules = [
        ({delib, ...}:
          delib.host {
            name = "__secrets_cli__";
            inherit system;
            user = {
              name = user;
              inherit homeDirectory;
            };
            myconfig.ifEnabled.secrets = {
              enable = true;
              names = [];
            };
            hjem.ifEnabled.security.nix-secrets = {
              checks.missingSecrets.enable = false;
              storagePath =
                if hasLocalStorage
                then localStorageDir
                else null;
              secrets = cliSecrets;
            };
          })
      ];
    };

    hjemEval = cliConfiguration.genSystem {
      moduleSystem = "hjem";
      host = "__secrets_cli__";
      extraArgs = {
        inherit system homeDirectory;
        username = user;
      };
    };
  in
    hjemEval.options.security.nix-secrets.manifest.value (builtins.fromJSON manifestArgs);

  majorMinor = v: let
    parts = builtins.splitVersion v;
  in [
    (builtins.elemAt parts 0)
    (builtins.elemAt parts 1)
  ];

  call = {
    versionCli ? null,
    versionNix ? null,
    isFlake,
    path,
    system,
    user,
    homeDirectory,
    manifestArgs,
  }:
    assert (builtins.isBool isFlake) || throw "`isFlake` must be a boolean";
    assert isFlake || throw "nix-secrets in grimoire requires `--flake` (`-F`), e.g. `nix-secrets -F . edit <name>`";
    assert (path != "") || throw "`path` is required";
    assert (
      versionCli != null && versionNix != null -> majorMinor versionCli == majorMinor versionNix
    )
    || throw ''
      Version mismatch between CLI and Nix module.
      Nix module is `${toString versionNix}`, but CLI is `${toString versionCli}`.
      Update CLI to the same minor version as the module.
    ''; let
      isFilesystemPath = builtins.substring 0 1 path == "/";
      flakeUri =
        if !isFilesystemPath
        then path
        else if builtins.pathExists "${path}/.git"
        then "git+file://${path}"
        else "path:${path}";
      flake = builtins.getFlake flakeUri;
      flakeRoot = /. + builtins.unsafeDiscardStringContext flake.outPath;
      inputs = import (flakeRoot + "/.tack") {};
      inherit (inputs.nixpkgs) lib;
      configuration = flake.lib.compose (lib.fileset.toList (
        lib.fileset.fileFilter (file: file.name == "default.nix") (flakeRoot + "/abstractions")
      ));
    in
      build {
        inherit configuration lib flakeRoot path system user homeDirectory manifestArgs;
        pkgsFor = targetSystem: inputs.nixpkgs.legacyPackages.${targetSystem};
      };
in {
  inherit build discoverStored listEncrypted resolveSecrets;
  __functor = _: call;
  __functionArgs = builtins.functionArgs call;
}
