{
  delib,
  mylib,
  ...
}:
delib.module ({myconfig, ...}: {
  name = "services";
  meta.description = "Declare user services and run them under a dinit user instance that the platform's service manager starts.";

  hjem.always = {
    config,
    lib,
    pkgs,
    ...
  }: let
    inherit (lib) mkOption types;
    isDarwin = pkgs.stdenv.hostPlatform.isDarwin;
    active = isDarwin && config.userServices != {};
    oneLine = s: !(lib.hasInfix "\n" s) && !(lib.hasInfix "\r" s);
    absolute = types.addCheck types.str (s: lib.hasPrefix "/" s && oneLine s);
    argv = types.addCheck (types.listOf types.str) (xs: xs != [] && lib.hasPrefix "/" (builtins.head xs) && lib.all oneLine xs);
    nameList = types.listOf types.str;
    service = types.submodule {
      options = {
        type = mkOption {
          type = types.enum ["process" "scripted" "internal"];
          default = "process";
          description = "A process runs until it exits; a scripted service is started when its command has succeeded; an internal service runs nothing and groups its dependencies.";
        };
        command = mkOption {
          type = types.nullOr (types.uniq argv);
          default = null;
          description = "Argv with an absolute executable, required unless `type` is internal; no shell expansion or variable substitution.";
        };
        environment = mkOption {
          type = types.attrsOf (types.addCheck types.str oneLine);
          default = {};
          description = "Variables added to the environment dinit passes on; values are literal.";
        };
        workingDirectory = mkOption {
          type = types.nullOr absolute;
          default = null;
        };
        restart = mkOption {
          type = types.enum ["always" "on-failure" "never"];
          default = "on-failure";
          description = "When dinit starts the service again after it stops other than by request; on-failure applies only to processes and means never for other types.";
        };
        dependsOn = mkOption {
          type = nameList;
          default = [];
          description = "Services that must start before this one; stopping one stops this one.";
        };
        waitsFor = mkOption {
          type = nameList;
          default = [];
          description = "Services started with this one and waited for, whose failure does not prevent it.";
        };
        after = mkOption {
          type = nameList;
          default = [];
          description = "Services this one waits for when both are starting, without starting them.";
        };
        before = mkOption {
          type = nameList;
          default = [];
          description = "Services that wait for this one when both are starting, without starting it.";
        };
        memberOf = mkOption {
          type = nameList;
          default = [root];
          description = "Groups that wait for this service when they start; `[]` leaves it to manual start.";
        };
        logFile = mkOption {
          type = types.nullOr absolute;
          default = null;
          description = "File receiving the service's standard output and error.";
        };
        restartOnSwitch = mkOption {
          type = types.bool;
          default = false;
          description = "Rerun on every switch: restart when started, otherwise start when `login` reaches it.";
        };
      };
    };

    root = "login";
    declared = config.userServices;
    names = builtins.attrNames declared;
    namePattern = "[A-Za-z0-9][A-Za-z0-9._-]*";
    safeName = name: builtins.match namePattern name != null;
    safeVariable = name: builtins.match "[A-Za-z_][A-Za-z0-9_]*" name != null;
    quote = s: "\"" + lib.replaceStrings ["\\" "\"" "$"] ["\\\\" "\\\"" "$$"] s + "\"";
    restartValue = {
      always = "yes";
      on-failure = "on-failure";
      never = "no";
    };
    membersOf = group: lib.filter (name: lib.elem group declared.${name}.memberOf) names;
    waitsOf = lib.mapAttrs (name: entry: lib.unique (entry.waitsFor ++ membersOf name)) declared;
    closure = start: next:
      map (item: item.key) (builtins.genericClosure {
        startSet = map (key: {inherit key;}) start;
        operator = item: map (key: {inherit key;}) (next item.key);
      });
    automatic = lib.genAttrs (closure (membersOf root) (name: lib.filter (dependency: declared ? ${dependency}) (declared.${name}.dependsOn ++ waitsOf.${name}))) (_: true);
    dependentsOf = name: lib.remove name (closure [name] (dependency: lib.filter (other: lib.elem dependency declared.${other}.dependsOn) names));

    envFile = name: entry: pkgs.writeText "dinit-${name}.env" (lib.concatStrings (lib.mapAttrsToList (key: value: "${key}=${value}\n") entry.environment));
    text = name: entry:
      lib.concatMapStrings (line: line + "\n") (
        ["type = ${entry.type}"]
        ++ lib.optionals (entry.type != "internal" && entry.command != null) (
          [
            "command = ${lib.concatMapStringsSep " " quote entry.command}"
            "restart = ${restartValue.${entry.restart}}"
          ]
          ++ lib.optional (entry.environment != {}) "env-file = ${quote (toString (envFile name entry))}"
          ++ lib.optional (entry.workingDirectory != null) "working-dir = ${quote entry.workingDirectory}"
          ++ lib.optionals (entry.logFile != null) ["log-type = file" "logfile = ${quote entry.logFile}"]
        )
        ++ map (dependency: "depends-on = ${dependency}") entry.dependsOn
        ++ map (dependency: "waits-for = ${dependency}") waitsOf.${name}
        ++ map (other: "after = ${other}") entry.after
        ++ map (other: "before = ${other}") entry.before
      );
    descriptions =
      lib.mapAttrs (name: entry: pkgs.writeText "dinit-${name}" (text name entry)) declared
      // {${root} = pkgs.writeText "dinit-${root}" (lib.concatMapStrings (line: line + "\n") (["type = internal"] ++ map (name: "waits-for = ${name}") (membersOf root)));};
    directory = pkgs.linkFarm "dinit.d" (lib.mapAttrsToList (name: path: {inherit name path;}) descriptions);

    relations = ["dependsOn" "waitsFor" "after" "before" "memberOf"];
    precedes = a: b:
      lib.elem a (declared.${b}.dependsOn ++ waitsOf.${b} ++ declared.${b}.after)
      || lib.elem b declared.${a}.before;
    sorted = lib.toposort precedes (lib.filter safeName names);
    folded = map lib.toLower names;
    problems = let
      references = name: entry:
        lib.concatMap (field:
          map (other: "${name}.${field}: unknown service ${other}")
          (lib.filter (other: !(declared ? ${other} || (field == "memberOf" && other == root))) entry.${field}))
        relations;
      self = name: entry: lib.filter (field: lib.elem name entry.${field}) relations;
    in
      lib.concatLists (lib.mapAttrsToList (name: entry:
        lib.optional (!safeName name) "${name}: invalid service name"
        ++ lib.optional (entry.type == "internal" && entry.command != null) "${name}: an internal service has no command"
        ++ lib.optional (entry.type != "internal" && entry.command == null) "${name}: a ${entry.type} service needs a command"
        ++ map (key: "${name}.environment: invalid variable name ${key}") (lib.filter (key: !safeVariable key) (builtins.attrNames entry.environment))
        ++ map (field: "${name}.${field}: a service cannot name itself") (self name entry)
        ++ references name entry)
      declared)
      ++ lib.optional (declared ? ${root}) "${root} is the group dinit starts and cannot be declared"
      ++ lib.optional (builtins.length folded != builtins.length (lib.unique folded)) "service names must differ ignoring case"
      ++ lib.optional (sorted ? cycle) "dependency cycle through ${lib.concatStringsSep ", " sorted.cycle}"
      ++ lib.optional (!isDarwin && declared != {}) "starting dinit is implemented only on Darwin";

    manager = config.serviceManager;
    dinitctl = "${pkgs.dinit}/bin/dinitctl";
    servicesDirectory = "${config.xdg.config.directory}/dinit.d";
    bundle = myconfig.app-identity.mkAppBundle {
      executable = "${pkgs.dinit}/bin/dinit";
      name = "dinit";
      inherit (pkgs.dinit) version;
      identifier = "io.github.davmac314.dinit";
    };
    agent = {
      Label = manager.label;
      ProgramArguments = [
        "/bin/sh"
        "-c"
        ''/bin/wait4path /nix/store && exec "$@"''
        "sh"
        bundle.mainExecutable
        "--user"
        "--quiet"
        "--services-dir"
        servicesDirectory
        "--socket-path"
        manager.socket
        "--log-file"
        "${config.directory}/Library/Logs/dinit.log"
        root
      ];
      RunAtLoad = true;
      KeepAlive.SuccessfulExit = false;
      LimitLoadToSessionType = "Aqua";
      ProcessType = "Interactive";
    };
    lowered =
      map (name: let
        entry = declared.${name};
      in {
        inherit name;
        inherit (entry) type command restartOnSwitch;
        file = toString descriptions.${name};
        automatic = automatic ? ${name};
        dependents = dependentsOf name;
      })
      (sorted.result or names);
    manifest = pkgs.writeText "hjem-services.json" (builtins.toJSON {
      inherit (manager) label socket;
      inherit dinitctl;
      services = lib.optionals active (
        map (entry: removeAttrs entry ["command"]) lowered
        ++ [
          {
            name = root;
            type = "internal";
            file = toString descriptions.${root};
            restartOnSwitch = false;
            automatic = false;
            dependents = [];
          }
        ]
      );
    });
    stateDirectory = "${config.xdg.state.directory}/hjem/dinit";
    reconciler = let
      launchctl = pkgs.writeShellScript "launchctl" ''
        exec ${pkgs.nushell}/bin/nu --no-config-file ${./test/fake-launchctl.nu} "$@"
      '';
    in
      pkgs.stdenvNoCC.mkDerivation {
        pname = "hjem-services-reconcile";
        version = "0";
        src = lib.fileset.toSource {
          root = ./.;
          fileset = lib.fileset.unions [./reconcile.nu ./test];
        };
        doCheck = true;
        nativeCheckInputs = [pkgs.dinit pkgs.nushell];
        buildPhase = "true";
        checkPhase = ''
          runHook preCheck
          export HOME="$TMPDIR/home" SOCKET="$TMPDIR/s" DINITCTL=${pkgs.dinit}/bin/dinitctl
          export RECONCILE="$PWD/reconcile.nu" LAUNCHCTL=${launchctl}
          export FAKE_LAUNCHD="$TMPDIR/launchd" FAKE_AGENT="$TMPDIR/agent"
          mkdir -p "$HOME"
          status=0
          nu --no-config-file test/reconcile.nu || status=$?
          "$DINITCTL" --socket-path "$SOCKET" shutdown >/dev/null 2>&1 || true
          [ "$status" = 0 ]
          runHook postCheck
        '';
        installPhase = ''
          runHook preInstall
          cp reconcile.nu "$out"
          runHook postInstall
        '';
      };
    services =
      if !isDarwin
      then pkgs.writeShellScriptBin "apply" "exit 0"
      else
        pkgs.runCommandLocal "hjem-services" {} ''
          mkdir -p "$out/bin"
          cp ${manifest} "$out/services.json"
          ${lib.optionalString active ''
            ln -s ${directory} "$out/dinit.d"
            cp ${pkgs.writeText "agent.plist" (mylib.plist.toPlist agent)} "$out/agent.plist"
          ''}
          cat > "$out/bin/apply" <<'EOF'
          #!${pkgs.runtimeShell}
          set -e
          state=${lib.escapeShellArg stateDirectory}
          mkdir -p "$state"
          exec /usr/bin/lockf -k "$state/lock" ${pkgs.nushell}/bin/nu --no-config-file ${reconciler} "$(cd "$(${pkgs.coreutils}/bin/dirname "$0")/.." && pwd)" ${lib.escapeShellArg config.directory}
          EOF
          chmod +x "$out/bin/apply"
        '';
    restart = pkgs.writeShellScript "hjem-service-restart" ''
      set -u
      ${dinitctl} -p ${lib.escapeShellArg manager.socket} list >/dev/null 2>&1 || exit 75
      exec ${dinitctl} -p ${lib.escapeShellArg manager.socket} restart --no-wait --force --ignore-unstarted "$1"
    '';
  in {
    options = {
      userServices = mkOption {
        type = types.attrsOf service;
        default = {};
        description = "Hjem-owned user services run by dinit, by service name. macOS attributes their processes to dinit, so a permission one needs, such as Accessibility, is granted to dinit (`io.github.davmac314.dinit`).";
      };
      serviceManager = {
        label = mkOption {
          type = types.strMatching namePattern;
          default = "org.hjem.dinit";
          description = "Label of the LaunchAgent that starts dinit; it also names the agent's plist file.";
        };
        socket = mkOption {
          type = absolute;
          readOnly = true;
          description = "Control socket of the dinit instance.";
        };
        restart = mkOption {
          type = types.path;
          readOnly = true;
          description = "Command restarting the service it names when that service is started; it exits 0 when done or not started, and 75 when dinit is not running.";
        };
      };
    };
    config = lib.mkMerge [
      {
        serviceManager = {
          socket = "${config.directory}/.dinitctl";
          inherit restart;
        };
        applySteps.services.package = services.overrideAttrs (_: {
          passthru.services = lowered;
        });
        assertions =
          map (problem: {
            assertion = false;
            message = "Hjem user services: ${problem}";
          })
          problems;
      }
      (lib.mkIf active {
        packages = [
          bundle
          (pkgs.linkFarm "dinitctl" {"bin/dinitctl" = dinitctl;})
        ];
        xdg.config.files = lib.mapAttrs' (name: file: lib.nameValuePair "dinit.d/${name}" {source = file;}) descriptions;
      })
    ];
  };

  tests.fixture = ["app-identity"];
  tests.cases = {lib, ...}: let
    darwin = ["aarch64-darwin"];
    controls = ["\n" "\r"];
  in {
    no-services = {
      protects = "a home without services gets no dinit descriptions or packages";
      platforms = darwin;
      modules = {};
      expr = result: {
        descriptions = lib.filter (file: lib.hasInfix "/dinit.d/" file.target) result.manifest.files;
        packages = lib.filter (lib.hasInfix "dinit") result.packages;
      };
      expected = {
        descriptions = [];
        packages = [];
      };
    };
    linux-rejected = {
      protects = "services are rejected on Linux, where nothing starts dinit";
      host.system = "x86_64-linux";
      modules.fixture.hjem.always.userServices.x.command = ["/bin/true"];
      fails = "implemented only on Darwin";
    };
    linux-without-services = {
      protects = "evaluation without services succeeds on Linux, where services are rejected";
      host.system = "x86_64-linux";
      modules = {};
      expr = result: result.failedAssertions;
      expected = [];
    };
    invalid-declarations = {
      protects = "declarations with invalid names, reserved login group, missing/extra commands, unknown relations, cycles, or invalid environment variables are rejected with reasons";
      platforms = darwin;
      modules.fixture.hjem.always.userServices = {
        dep = {
          command = ["/bin/true"];
          dependsOn = ["missing"];
        };
        grp = {
          command = ["/bin/true"];
          memberOf = ["missing"];
        };
        intcmd = {
          type = "internal";
          command = ["/bin/true"];
        };
        cyc-a = {
          command = ["/bin/true"];
          dependsOn = ["cyc-b"];
        };
        cyc-b = {
          command = ["/bin/true"];
          after = ["cyc-a"];
        };
        login.type = "internal";
        nocmd.type = "scripted";
        "../x".command = ["/bin/true"];
        "x@y".command = ["/bin/true"];
        badenv = {
          command = ["/bin/true"];
          environment."!clear" = "";
        };
      };
      expr = result: let
        msgs = result.failedAssertions;
        has = needle: lib.any (lib.hasInfix needle) msgs;
      in
        lib.filter (needle: !has needle) [
          "dep.dependsOn: unknown service missing"
          "grp.memberOf: unknown service missing"
          "an internal service has no command"
          "dependency cycle"
          "login is the group dinit starts"
          "a scripted service needs a command"
          "../x: invalid service name"
          "x@y: invalid service name"
          "invalid variable name !clear"
        ];
      expected = [];
    };
    control-argument = {
      protects = "an argument containing a line break that would end its dinit description line is rejected";
      platforms = darwin;
      modules.fixture.hjem.always.userServices.x.command = ["/bin/true" "a${builtins.head controls}b"];
      expr = result: result.apply.steps.services.services;
      fails = true;
    };
  };
})
