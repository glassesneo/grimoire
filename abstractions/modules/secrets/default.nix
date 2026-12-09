{
  delib,
  inputs,
  lib,
  mylib,
  ...
}: let
  cliManifest = import ./cli-manifest.nix;
  nixSecretsVersion = (builtins.fromTOML (builtins.readFile "${inputs.nix-secrets}/Cargo.toml")).workspace.package.version;
  normalizedName =
    lib.types.addCheck lib.types.nonEmptyStr (
      value:
        !(lib.hasPrefix "/" value)
        && "/" + value == toString (/. + "/${value}")
    )
    // {description = "normalized relative secret name";};
in
  delib.module ({cfg, ...}: {
    name = "secrets";
    tests.fixture = ["exclusive" "services" "ssh"];
    meta.description = "Manage encrypted user secrets with nix-secrets, derive per-host recipients, and activate secrets onto a verified RAM disk on Darwin.";

    options = with delib; {
      enable = boolOption true;
      names = listOfOption normalizedName [] "Secrets decrypted for the user on this host, beyond those modules request in `secrets.required`.";
      required = mylib.accumulatingOption (listOfOption normalizedName [] "Secrets that modules require decrypted on this host, whatever `secrets.names` selects.");
      hostRecipients = readOnly (attrsOfOption lib.types.nonEmptyStr {
        seiran = "age1jaf2jhvqsvdrwr5purlmea0uy0jauw000pllpz6ehe5eq5edg5dqc2dscd";
        kurogane = "age1r990kv2jq2vd4fxhf6znzmqqg6w2wfhllw9s9uzjun6tvcd43e3san06yu";
        seiran-vm1 = "age1fghhv0qqjj0z34cwru7xlepyechw8vsc2tz0zs4ug8ke3el34g3q5zmwwk";
      } "Age recipient of each host's user identity, by host name.");
      recoveryRecipient = readOnly (strOption "age1ncjs2xp9zfk9m8j3aht7c5g3ulq6d68qyupzj0wqudl92nfxrdtsgqlx7m" "Offline recovery age recipient included on every secret.");
      adminHosts = readOnly (listOfOption lib.types.nonEmptyStr ["seiran"] "Hosts whose age recipients are included on every secret so they can edit and rekey the whole store.");
    };

    constraints.always = let
      requested = lib.unique (cfg.names ++ cfg.required);
      unknownAdmins = builtins.filter (hostName: !(cfg.hostRecipients ? ${hostName})) cfg.adminHosts;
    in [
      {
        assertion = unknownAdmins == [];
        message = "secrets.adminHosts names unknown host recipient(s): ${lib.concatStringsSep ", " unknownAdmins}";
      }
      {
        assertion = cfg.enable || requested == [];
        message = "secrets.enable = true is required to decrypt: ${lib.concatStringsSep ", " requested}";
      }
    ];

    hjem.always = {
      config,
      pkgs,
      ...
    }: let
      isDarwin = pkgs.stdenv.hostPlatform.isDarwin;
      upCfg = config.security.nix-secrets;
      selected = lib.unique (cfg.names ++ cfg.required);
      stateDir = "${config.xdg.state.directory}/nix-secrets";
      activateEntrypoint = "${config.xdg.config.directory}/nix-secrets/activate";
      activate = pkgs.writeShellScript "secrets-activate" ''
        set -eu
        export HOME=${lib.escapeShellArg config.directory}
        export PATH=/usr/bin:/bin:/usr/sbin:/sbin
        mkdir -p ${lib.escapeShellArg stateDir}
        exec /usr/bin/lockf -k ${lib.escapeShellArg "${stateDir}/activate.lock"} ${upCfg.activate.command false}
      '';
      dinitctl = "${pkgs.dinit}/bin/dinitctl";
      socket = lib.escapeShellArg config.serviceManager.socket;
      applyActivate = pkgs.writeShellScript "hjem-secrets-apply" ''
        set -eu
        ${activate}
        if ${dinitctl} -p ${socket} list >/dev/null 2>&1 \
          && ! ${dinitctl} -p ${socket} --quiet is-started secrets-activate; then
          ${dinitctl} -p ${socket} start --no-wait secrets-activate
        fi
      '';
      enabledSecrets = lib.filterAttrs (_: secret: secret.enable) upCfg.secrets;
      enabledTemplates = lib.filterAttrs (_: template: template.enable) upCfg.templates;
      deployablePaths = map (entry: entry.path) (builtins.attrValues enabledSecrets ++ builtins.attrValues enabledTemplates);
      automatic = isDarwin && upCfg.enable && upCfg.activate.enable && deployablePaths != [];
    in {
      options.secrets = {
        paths = lib.mkOption {
          type = lib.types.attrsOf lib.types.str;
          readOnly = true;
          description = "Filesystem paths of the secrets decrypted on this host, by secret name.";
        };
        activationServices = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          readOnly = true;
          description = "Names of `userServices` that finish activating secrets at login before dependent services start.";
        };
        activateScript = lib.mkOption {
          type = lib.types.path;
          internal = true;
          readOnly = true;
          description = "Darwin activation command, serialized across all triggers that invoke it.";
        };
      };

      imports = [inputs.nix-secrets.hjemModules.default];
      disabledModules = ["${inputs.nix-secrets}/nix/hjem/activate/systemd.nix"];

      config = lib.mkMerge [
        {
          secrets = {
            paths =
              if upCfg.enable
              then lib.mapAttrs (_: secret: secret.path) enabledSecrets
              else {};
            activationServices = lib.optional automatic "secrets-activate";
            activateScript = activate;
          };
          security.nix-secrets = {
            storage = lib.mkDefault ./storage;
            identityPaths = lib.mkDefault ["${config.xdg.config.directory}/nix-secrets/identities.txt"];
            recipientAliases = cfg.hostRecipients // {recovery = cfg.recoveryRecipient;};
            defaultRecipients = ["recovery"] ++ cfg.adminHosts;
            nixBuildCommand = lib.mkDefault "${pkgs.nix}/bin/nix-build ${./cli-manifest.nix} --extra-experimental-features flakes --no-out-link --argstr versionNix ${lib.escapeShellArg nixSecretsVersion} --argstr versionCli {{versionCli}} --arg isFlake {{isFlake}} --argstr path {{path}} --argstr system ${lib.escapeShellArg pkgs.stdenv.hostPlatform.system} --argstr user ${lib.escapeShellArg config.user} --argstr homeDirectory ${lib.escapeShellArg config.directory} --argstr manifestArgs {{manifestArgs}}";
          };
        }
        (lib.mkIf isDarwin {
          security.nix-secrets = {
            defaultGroup = lib.mkDefault "staff";
            activate.package = lib.mkDefault (pkgs.callPackage "${inputs.nix-secrets}/packages/nix-secrets-activate.nix" {
              inherit (upCfg) extraPackages;
              unwrapped =
                (pkgs.callPackage "${inputs.nix-secrets}/packages/nix-secrets-activate-unwrapped.nix" {
                  debugBuild = upCfg.ciMode.enableDangerously && upCfg.ciMode.debugPackage;
                }).overrideAttrs (old: {
                  patches =
                    (old.patches or [])
                    ++ [
                      ./nix-secrets-darwin-anchor.patch
                      ./nix-secrets-darwin-ram.patch
                    ];
                });
            });
          };
        })
        (lib.mkIf cfg.enable {
          security.nix-secrets = {
            enable = lib.mkDefault true;
            secrets = lib.genAttrs selected (_: {});
          };
        })
        (lib.mkIf automatic {
          xdg.config.files."nix-secrets/activate" = {
            exclusive = true;
            source = activate;
          };
          userServices.secrets-activate = {
            type = "scripted";
            command = [activateEntrypoint];
            restart = "never";
            logFile = "${config.directory}/Library/Logs/secrets-activate.log";
          };
          applySteps.secrets = {
            package = pkgs.linkFarm "hjem-secrets" {"bin/apply" = applyActivate;};
            before = ["services"];
          };
          ssh.rc.secrets = {
            text = ''
              if [ ! -e ${lib.escapeShellArg (builtins.head deployablePaths)} ]; then
                mkdir -p ${lib.escapeShellArg stateDir}
                ${activate} </dev/null >>${lib.escapeShellArg "${stateDir}/activate.log"} 2>&1
              fi
            '';
          };
        })
      ];
    };

    tests.cases = {
      pkgs,
      home,
      ...
    }: let
      probe = import ./probe.nix;
      darwinCase = attrs:
        {
          platforms = ["aarch64-darwin"];
        }
        // attrs;
      jobs = result: result.apply.steps.services.services;
      activates = result: result.apply.steps ? secrets;
      hasSshHook = result: lib.any (file: lib.hasSuffix "/.ssh/rc" file.target) result.manifest.files;
      source = result: name: (lib.findFirst (file: lib.hasSuffix "/${name}" file.target) (throw "Missing fixture output ${name}") result.manifest.files).source;
      probed = settings: {
        hjem.always.imports = [(probe.module home) {security.nix-secrets = settings;}];
      };
    in
      {
        disabled-deploys-nothing = darwinCase {
          protects = "With secrets.enable = false and no secrets requested, no CLI package, activation service, switch step, SSH hook, or secret path is produced.";
          host.myconfig.ifEnabled.secrets.enable = false;
          expr = result: {
            jobs = jobs result;
            step = activates result;
            ssh = hasSshHook result;
            paths = result.options.secrets.paths.value;
            activationServices = result.options.secrets.activationServices.value;
            cli = lib.any (lib.hasInfix "nix-secrets") result.packages;
          };
          expected = {
            jobs = [];
            step = false;
            ssh = false;
            paths = {};
            activationServices = [];
            cli = false;
          };
        };
        disabled-rejects-requested-secrets = {
          protects = "Requesting secrets while secrets.enable = false fails the constraint naming the requested secrets.";
          host.myconfig.ifEnabled.secrets = {
            enable = false;
            names = ["openrouter-api-key"];
          };
          modules.consumer.myconfig.always.secrets.required = ["iniad-id"];
          fails = "secrets.enable = true is required to decrypt: openrouter-api-key, iniad-id";
        };
        empty-selection-registers-no-activation = darwinCase {
          protects = "When secrets.enable = true but no secret or template is selected, the CLI is installed while no activation service, switch step, or SSH hook is registered.";
          expr = result: {
            jobs = jobs result;
            step = activates result;
            ssh = hasSshHook result;
            paths = result.options.secrets.paths.value;
            activationServices = result.options.secrets.activationServices.value;
            cli = lib.any (lib.hasInfix "nix-secrets") result.packages;
          };
          expected = {
            jobs = [];
            step = false;
            ssh = false;
            paths = {};
            activationServices = [];
            cli = true;
          };
        };
        manual-activation-registers-no-job = darwinCase {
          protects = "With security.nix-secrets.activate.enable = false, secrets are activated only on demand, so no service, switch step, or SSH hook is registered.";
          modules.probe = probed {activate.enable = false;};
          expr = result: {
            jobs = jobs result;
            step = activates result;
            ssh = hasSshHook result;
            activationServices = result.options.secrets.activationServices.value;
          };
          expected = {
            jobs = [];
            step = false;
            ssh = false;
            activationServices = [];
          };
        };
        stable-dinit-and-ordered-switch-step = darwinCase {
          protects = "Selected secrets register a switch step ordered before services, an SSH login hook, and a login-time dinit service whose description points to a stable Hjem link so changing the secret set does not churn dinit or tear down dependent services.";
          host.myconfig.ifEnabled.secrets.names = ["openrouter-api-key"];
          expr = result: let
            job = builtins.head (jobs result);
          in {
            count = builtins.length (jobs result);
            inherit (job) name type automatic restartOnSwitch command;
            before = result.options.applySteps.value.secrets.before;
            step = activates result;
            ssh = hasSshHook result;
            activationServices = result.options.secrets.activationServices.value;
            pathMapped = result.options.secrets.paths.value ? openrouter-api-key;
          };
          expected = {
            count = 1;
            name = "secrets-activate";
            type = "scripted";
            automatic = true;
            restartOnSwitch = false;
            command = ["${home}/.config/nix-secrets/activate"];
            before = ["services"];
            step = true;
            ssh = true;
            activationServices = ["secrets-activate"];
            pathMapped = true;
          };
        };
        cli-recipients-and-new-secrets = darwinCase {
          protects = "When evaluated from its store-copied CLI entrypoint, stored secret discovery resolves against the flake root rather than the store root, and per-secret recipient resolution grants recovery and admin keys to all secrets while restricting other hosts to only the secrets they select or require.";
          modules.probe = {
            hjem.always = {config, ...}: let
              sCfg = config.myconfig.secrets;
            in {
              security.nix-secrets = {
                installPackage = false;
                checks.missingSecrets.enable = false;
                secrets = cliManifest.resolveSecrets {
                  inherit lib;
                  inherit (sCfg) hostRecipients adminHosts;
                  storedNames = ["dormant-secret" "seiran-only" "kurogane-only" "shared-secret"];
                  selectedByHost = {
                    seiran = ["seiran-only" "shared-secret"];
                    kurogane = ["kurogane-only" "shared-secret" "brand-new-secret"];
                    seiran-vm1 = ["shared-secret"];
                  };
                };
              };
            };
          };
          build = result: let
            empty = cliManifest.discoverStored {inherit lib;};
            discovered = cliManifest.discoverStored {
              inherit lib;
              flakeRoot = ./.;
              storageSubpath = "storage";
            };
            manifestDrv = result.options.security.nix-secrets.manifest.value {};
            recovery = result.options.myconfig.secrets.recoveryRecipient.value;
            hosts = result.options.myconfig.secrets.hostRecipients.value;
            expected = {
              brand-new-secret = [recovery hosts.seiran hosts.kurogane];
              dormant-secret = [recovery hosts.seiran];
              kurogane-only = [recovery hosts.seiran hosts.kurogane];
              seiran-only = [recovery hosts.seiran];
              shared-secret = [recovery hosts.seiran hosts.kurogane hosts.seiran-vm1];
            };
          in
            assert empty == [] && discovered != [] && discovered == cliManifest.listEncrypted lib ./storage;
              pkgs.runCommand "secrets-cli-recipients" {nativeBuildInputs = [pkgs.jq];} ''
                jq -e --argjson expected ${lib.escapeShellArg (builtins.toJSON expected)} \
                  '([.secrets[] | {(.name): (.recipients | sort)}] | add) == ($expected | map_values(sort))' ${manifestDrv}
                touch "$out"
              '';
        };
        package-execution = darwinCase {
          protects = "The patched nix-secrets-activate binary rejects a forged RAM-disk anchor without writing plaintext, the CLI package builds with keygen and the repository build command, and the live smoke script parses.";
          modules.probe = probed {
            activate.enable = true;
            defaultGroup = 20;
          };
          build = result: let
            wiringText = (source result "probe-wiring.json").text;
            wiring = builtins.fromJSON (builtins.unsafeDiscardStringContext wiringText);
            ctx = builtins.getContext wiringText;
            activatePkg = builtins.appendContext wiring.activatePackage ctx;
            cliPkg = builtins.appendContext wiring.cliPackage ctx;
            manifest = source result "probe-manifest.json";
            scripts = lib.fileset.toSource {
              root = ../../../scripts;
              fileset = lib.fileset.unions [../../../scripts/nix-secrets-smoke.nu ../../../scripts/run.nu];
            };
          in
            pkgs.runCommand "secrets-package-execution" {
              nativeBuildInputs = [pkgs.nushell];
            } ''
              test -x ${cliPkg}/bin/nix-secrets
              nu --no-config-file -c 'use std/assert; assert (nu-check --debug ${scripts}/nix-secrets-smoke.nu)'
              nu --no-config-file ${./test.nu} ${manifest} ${probe.farm pkgs result} ${activatePkg}/bin/nix-secrets-activate
              touch "$out"
            '';
        };
      }
      // lib.listToAttrs (lib.imap0 (index: badName:
        lib.nameValuePair "rejects-secret-name-${toString index}" {
          protects = "Secret names with empty segments, leading or trailing slashes, or dot traversal are rejected by the option type.";
          host.myconfig.ifEnabled.secrets.names = [badName];
          expr = result: result.options.myconfig.secrets.names.value;
          fails = true;
        }) ["" "/leading" "trailing/" "double//slash" "." "./dot" "../up" "nested/../up"]);
  })
